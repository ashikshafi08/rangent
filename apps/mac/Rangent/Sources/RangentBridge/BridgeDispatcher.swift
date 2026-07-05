import Foundation

public enum BridgeDispatchError: Error, Equatable {
    case unknownMethod(String)
}

public final class BridgeDispatcher: Sendable {
    public init() {}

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
        default:
            return .failure(id: request.id, error: BridgeError(
                code: "unknown_method",
                message: "Unknown bridge method: \(request.method)",
                recoverable: false
            ))
        }
    }
}
