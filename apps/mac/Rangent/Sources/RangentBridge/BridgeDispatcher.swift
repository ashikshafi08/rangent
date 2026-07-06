import Foundation

public enum BridgeDispatchError: Error, Equatable {
    case unknownMethod(String)
}

protocol AppAdapting: AnyObject, Sendable {
    func frontmost() -> [String: JSONValue]
    func listRunning() -> JSONValue
    func open(bundleIdentifier: String) -> Bool
    func activate(bundleIdentifier: String) -> Bool
}

public final class BridgeDispatcher: Sendable {
    /// mac.wait is bounded per call so it always returns before client response timeouts;
    /// the agent chains waits when it needs longer.
    static let maxWaitMilliseconds = 3_000.0

    private let appAdapter: any AppAdapting
    private let inputAdapter: any InputAdapting
    private let fileAdapter: any FileAdapting
    private let screenCapturer: any ScreenCapturing
    private let leaseResolver: @Sendable (String) -> Lease?
    private let waitSleeper: @Sendable (TimeInterval) -> Void

    public convenience init(
        leaseResolver: @escaping @Sendable (String) -> Lease? = makeEnvironmentDevLeaseResolver()
    ) {
        self.init(
            appAdapter: AppAdapter(),
            inputAdapter: InputAdapter(),
            fileAdapter: FileAdapter(),
            leaseResolver: leaseResolver
        )
    }

    init(
        appAdapter: any AppAdapting = AppAdapter(),
        inputAdapter: any InputAdapting = InputAdapter(),
        fileAdapter: any FileAdapting = FileAdapter(),
        screenCapturer: any ScreenCapturing = ScreenshotAdapter(),
        leaseResolver: @escaping @Sendable (String) -> Lease? = { _ in nil },
        waitSleeper: @escaping @Sendable (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) {
        self.appAdapter = appAdapter
        self.inputAdapter = inputAdapter
        self.fileAdapter = fileAdapter
        self.screenCapturer = screenCapturer
        self.leaseResolver = leaseResolver
        self.waitSleeper = waitSleeper
    }

    public func handle(_ request: BridgeRequest) -> BridgeResponse {
        switch request.method {
        case "bridge.health":
            return .success(id: request.id, result: .object([
                "status": .string("ok"),
                "version": .string("0.1.0")
            ]))
        case "permissions.status":
            let status = PermissionsAdapter().status()
            return .success(id: request.id, result: .object([
                "accessibilityTrusted": .bool(status.accessibilityTrusted),
                "screenRecordingGranted": .bool(status.screenRecordingGranted)
            ]))
        case "ax.inspect":
            return .success(id: request.id, result: AccessibilityAdapter().inspectFrontmost())
        case "screen.capture":
            return captureScreenResponse(id: request.id)
        case "apps.frontmost":
            return .success(id: request.id, result: .object(appAdapter.frontmost()))
        case "apps.listRunning":
            return .success(id: request.id, result: appAdapter.listRunning())
        case "windows.list":
            return .success(id: request.id, result: WindowAdapter().listWindows())
        case "mac.wait":
            guard let milliseconds = waitMilliseconds(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "ms is required and must be a number in 1...\(Int(Self.maxWaitMilliseconds))"
                )
            }

            waitSleeper(milliseconds / 1_000)
            return .success(id: request.id, result: .object([
                "waitedMs": .number(milliseconds)
            ]))
        case "mac.observe":
            let permissions = PermissionsAdapter().status()
            var observation: [String: JSONValue] = [
                "permissions": .object([
                    "accessibilityTrusted": .bool(permissions.accessibilityTrusted),
                    "screenRecordingGranted": .bool(permissions.screenRecordingGranted)
                ]),
                "frontmost": .object(appAdapter.frontmost()),
                "windows": WindowAdapter().listWindows(),
                "ax": AccessibilityAdapter().inspectFrontmost()
            ]
            if includeScreenshot(from: request) {
                observation["screen"] = screenObservationJSON()
            }
            return .success(id: request.id, result: .object(observation))
        case "apps.open":
            guard let bundleIdentifier = bundleIdentifier(from: request) else {
                return missingBundleIdentifierResponse(id: request.id)
            }

            let decision = AuthorityKernel().decide(
                method: "apps.open",
                lease: resolveLease(id: request.leaseId),
                targetBundleIdentifier: bundleIdentifier
            )
            guard decision.allowed else {
                return .failure(id: request.id, error: BridgeError(
                    code: "authority_denied",
                    message: decision.reason,
                    recoverable: true
                ))
            }

            let opened = appAdapter.open(bundleIdentifier: bundleIdentifier)
            return .success(id: request.id, result: .object(["opened": .bool(opened)]))
        case "apps.activate":
            guard let bundleIdentifier = bundleIdentifier(from: request) else {
                return missingBundleIdentifierResponse(id: request.id)
            }

            let decision = AuthorityKernel().decide(
                method: "apps.activate",
                lease: resolveLease(id: request.leaseId),
                targetBundleIdentifier: bundleIdentifier
            )
            guard decision.allowed else {
                return .failure(id: request.id, error: BridgeError(
                    code: "authority_denied",
                    message: decision.reason,
                    recoverable: true
                ))
            }

            let activated = appAdapter.activate(bundleIdentifier: bundleIdentifier)
            return .success(id: request.id, result: .object(["activated": .bool(activated)]))
        case "input.click":
            guard let point = clickPoint(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "x and y are required finite numbers"
                )
            }

            let targetBundleIdentifier = frontmostBundleIdentifier()
            let decision = AuthorityKernel().decide(
                method: "input.click",
                lease: resolveLease(id: request.leaseId),
                targetBundleIdentifier: targetBundleIdentifier
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }
            guard let targetBundleIdentifier else {
                return authorityDeniedResponse(id: request.id, reason: "app target is required")
            }

            let clicked = inputAdapter.click(x: point.x, y: point.y)
            return .success(id: request.id, result: .object([
                "clicked": .bool(clicked),
                "targetBundleIdentifier": .string(targetBundleIdentifier)
            ]))
        case "input.type":
            guard let text = text(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "text is required and must be 1...2000 characters"
                )
            }

            let targetBundleIdentifier = frontmostBundleIdentifier()
            let decision = AuthorityKernel().decide(
                method: "input.type",
                lease: resolveLease(id: request.leaseId),
                targetBundleIdentifier: targetBundleIdentifier
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }
            guard let targetBundleIdentifier else {
                return authorityDeniedResponse(id: request.id, reason: "app target is required")
            }

            let typed = inputAdapter.type(text: text)
            return .success(id: request.id, result: .object([
                "typed": .bool(typed),
                "targetBundleIdentifier": .string(targetBundleIdentifier)
            ]))
        case "input.hotkey":
            guard let keys = hotkeyKeys(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "keys is required and must contain non-empty strings"
                )
            }

            let targetBundleIdentifier = frontmostBundleIdentifier()
            let decision = AuthorityKernel().decide(
                method: "input.hotkey",
                lease: resolveLease(id: request.leaseId),
                targetBundleIdentifier: targetBundleIdentifier
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }
            guard let targetBundleIdentifier else {
                return authorityDeniedResponse(id: request.id, reason: "app target is required")
            }

            let pressed = inputAdapter.hotkey(keys: keys)
            return .success(id: request.id, result: .object([
                "pressed": .bool(pressed),
                "targetBundleIdentifier": .string(targetBundleIdentifier)
            ]))
        case "files.write":
            guard let path = filePath(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "path is required and must be a non-empty string"
                )
            }
            guard let text = fileText(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "text is required and must be a string"
                )
            }

            let decision = AuthorityKernel().decide(
                method: "files.write",
                lease: resolveLease(id: request.leaseId),
                targetPath: path
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }

            do {
                let written = try fileAdapter.writeText(path: path, text: text)
                return .success(id: request.id, result: .object([
                    "written": .bool(written),
                    "path": .string(path)
                ]))
            } catch {
                return fileErrorResponse(id: request.id)
            }
        case "files.read":
            guard let path = filePath(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "path is required and must be a non-empty string"
                )
            }

            let decision = AuthorityKernel().decide(
                method: "files.read",
                lease: resolveLease(id: request.leaseId),
                targetPath: path
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }

            do {
                let text = try fileAdapter.readText(path: path)
                return .success(id: request.id, result: .object([
                    "text": .string(text),
                    "path": .string(path)
                ]))
            } catch {
                return fileErrorResponse(id: request.id)
            }
        case "verify.fileExists":
            guard let path = filePath(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "path is required and must be a non-empty string"
                )
            }

            let decision = AuthorityKernel().decide(
                method: "verify.fileExists",
                lease: resolveLease(id: request.leaseId),
                targetPath: path
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }

            return .success(id: request.id, result: .object([
                "exists": .bool(fileAdapter.exists(path: path)),
                "path": .string(path)
            ]))
        default:
            return .failure(id: request.id, error: BridgeError(
                code: "unknown_method",
                message: "Unknown bridge method: \(request.method)",
                recoverable: false
            ))
        }
    }

    private func resolveLease(id: String?) -> Lease? {
        guard let id else {
            return nil
        }

        return leaseResolver(id)
    }

    private func bundleIdentifier(from request: BridgeRequest) -> String? {
        for key in ["bundleIdentifier", "bundleId"] {
            if case let .string(bundleIdentifier) = request.params[key],
               !bundleIdentifier.isEmpty {
                return bundleIdentifier
            }
        }

        return nil
    }

    private func frontmostBundleIdentifier() -> String? {
        guard case let .string(bundleIdentifier) = appAdapter.frontmost()["bundleId"],
              !bundleIdentifier.isEmpty
        else {
            return nil
        }

        return bundleIdentifier
    }

    private func waitMilliseconds(from request: BridgeRequest) -> Double? {
        guard case let .number(milliseconds) = request.params["ms"],
              milliseconds.isFinite,
              milliseconds >= 1,
              milliseconds <= Self.maxWaitMilliseconds
        else {
            return nil
        }

        return milliseconds
    }

    private func includeScreenshot(from request: BridgeRequest) -> Bool {
        guard case let .bool(include) = request.params["includeScreenshot"] else {
            return false
        }

        return include
    }

    private func clickPoint(from request: BridgeRequest) -> (x: Double, y: Double)? {
        guard case let .number(x) = request.params["x"],
              case let .number(y) = request.params["y"],
              x.isFinite,
              y.isFinite
        else {
            return nil
        }

        return (x, y)
    }

    private func text(from request: BridgeRequest) -> String? {
        guard case let .string(text) = request.params["text"],
              !text.isEmpty,
              text.count <= 2_000
        else {
            return nil
        }

        return text
    }

    private func hotkeyKeys(from request: BridgeRequest) -> [String]? {
        guard case let .array(values) = request.params["keys"], !values.isEmpty else {
            return nil
        }

        var keys: [String] = []
        keys.reserveCapacity(values.count)
        for value in values {
            guard case let .string(key) = value, !key.isEmpty else {
                return nil
            }
            keys.append(key)
        }

        return keys
    }

    private func filePath(from request: BridgeRequest) -> String? {
        guard case let .string(path) = request.params["path"], !path.isEmpty else {
            return nil
        }

        return (path as NSString).expandingTildeInPath
    }

    private func fileText(from request: BridgeRequest) -> String? {
        for key in ["text", "content"] {
            if case let .string(text) = request.params[key] {
                return text
            }
        }

        return nil
    }

    private func captureScreenResponse(id: String) -> BridgeResponse {
        do {
            let shot = try screenCapturer.captureMainDisplay()
            return .success(id: id, result: screenshotEvidenceJSON(shot))
        } catch ScreenshotError.permissionMissing {
            return .failure(id: id, error: BridgeError(
                code: "permission_missing",
                message: "Screen Recording permission is not granted",
                recoverable: true
            ))
        } catch {
            return .failure(id: id, error: BridgeError(
                code: "screen_capture_failed",
                message: "Screen capture failed",
                recoverable: true
            ))
        }
    }

    private func screenObservationJSON() -> JSONValue {
        do {
            return screenshotEvidenceJSON(try screenCapturer.captureMainDisplay())
        } catch ScreenshotError.permissionMissing {
            return .object(["error": .string("permission_missing")])
        } catch {
            return .object(["error": .string("screen_capture_failed")])
        }
    }

    private func screenshotEvidenceJSON(_ shot: ScreenshotEvidence) -> JSONValue {
        .object([
            "imagePath": .string(shot.imagePath),
            "pixelWidth": .number(Double(shot.pixelWidth)),
            "pixelHeight": .number(Double(shot.pixelHeight)),
            "pointWidth": .number(Double(shot.pointWidth)),
            "pointHeight": .number(Double(shot.pointHeight)),
            "scaleFactor": .number(shot.scaleFactor),
            "displayId": .number(Double(shot.displayId)),
            "capturedAt": .string(shot.capturedAt)
        ])
    }

    private func missingBundleIdentifierResponse(id: String) -> BridgeResponse {
        .failure(id: id, error: BridgeError(
            code: "invalid_params",
            message: "bundleIdentifier is required",
            recoverable: true
        ))
    }

    private func invalidParamsResponse(id: String, message: String) -> BridgeResponse {
        .failure(id: id, error: BridgeError(
            code: "invalid_params",
            message: message,
            recoverable: true
        ))
    }

    private func authorityDeniedResponse(id: String, reason: String) -> BridgeResponse {
        .failure(id: id, error: BridgeError(
            code: "authority_denied",
            message: reason,
            recoverable: true
        ))
    }

    private func fileErrorResponse(id: String) -> BridgeResponse {
        .failure(id: id, error: BridgeError(
            code: "file_error",
            message: "File operation failed",
            recoverable: true
        ))
    }
}
