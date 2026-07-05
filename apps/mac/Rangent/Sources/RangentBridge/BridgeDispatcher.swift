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
    private let appAdapter: any AppAdapting
    private let inputAdapter: any InputAdapting
    private let leaseResolver: @Sendable (String) -> Lease?

    public convenience init(leaseResolver: @escaping @Sendable (String) -> Lease? = { _ in nil }) {
        self.init(appAdapter: AppAdapter(), inputAdapter: InputAdapter(), leaseResolver: leaseResolver)
    }

    init(
        appAdapter: any AppAdapting = AppAdapter(),
        inputAdapter: any InputAdapting = InputAdapter(),
        leaseResolver: @escaping @Sendable (String) -> Lease? = { _ in nil }
    ) {
        self.appAdapter = appAdapter
        self.inputAdapter = inputAdapter
        self.leaseResolver = leaseResolver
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
            return .success(id: request.id, result: ScreenAdapter().captureStatus())
        case "apps.frontmost":
            return .success(id: request.id, result: .object(appAdapter.frontmost()))
        case "apps.listRunning":
            return .success(id: request.id, result: appAdapter.listRunning())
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

            let decision = AuthorityKernel().decide(
                method: "input.click",
                lease: resolveLease(id: request.leaseId)
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }

            let clicked = inputAdapter.click(x: point.x, y: point.y)
            return .success(id: request.id, result: .object(["clicked": .bool(clicked)]))
        case "input.type":
            guard let text = text(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "text is required and must be 1...2000 characters"
                )
            }

            let decision = AuthorityKernel().decide(
                method: "input.type",
                lease: resolveLease(id: request.leaseId)
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }

            let typed = inputAdapter.type(text: text)
            return .success(id: request.id, result: .object(["typed": .bool(typed)]))
        case "input.hotkey":
            guard let keys = hotkeyKeys(from: request) else {
                return invalidParamsResponse(
                    id: request.id,
                    message: "keys is required and must contain non-empty strings"
                )
            }

            let decision = AuthorityKernel().decide(
                method: "input.hotkey",
                lease: resolveLease(id: request.leaseId)
            )
            guard decision.allowed else {
                return authorityDeniedResponse(id: request.id, reason: decision.reason)
            }

            let pressed = inputAdapter.hotkey(keys: keys)
            return .success(id: request.id, result: .object(["pressed": .bool(pressed)]))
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
        guard case let .string(bundleIdentifier) = request.params["bundleIdentifier"],
              !bundleIdentifier.isEmpty
        else {
            return nil
        }

        return bundleIdentifier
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
}
