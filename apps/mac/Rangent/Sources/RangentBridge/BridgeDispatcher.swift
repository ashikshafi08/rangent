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
    private let leaseResolver: @Sendable (String) -> Lease?

    public convenience init(leaseResolver: @escaping @Sendable (String) -> Lease? = { _ in nil }) {
        self.init(appAdapter: AppAdapter(), leaseResolver: leaseResolver)
    }

    init(appAdapter: any AppAdapting, leaseResolver: @escaping @Sendable (String) -> Lease? = { _ in nil }) {
        self.appAdapter = appAdapter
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

    private func missingBundleIdentifierResponse(id: String) -> BridgeResponse {
        .failure(id: id, error: BridgeError(
            code: "invalid_params",
            message: "bundleIdentifier is required",
            recoverable: true
        ))
    }
}
