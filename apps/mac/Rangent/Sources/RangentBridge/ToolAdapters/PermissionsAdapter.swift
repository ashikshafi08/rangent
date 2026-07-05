import ApplicationServices
import CoreGraphics
import Foundation

public struct PermissionStatus: Codable, Equatable {
    public let accessibilityTrusted: Bool
    public let screenRecordingGranted: Bool
}

public final class PermissionsAdapter {
    public init() {}

    public func status() -> PermissionStatus {
        PermissionStatus(
            accessibilityTrusted: AXIsProcessTrusted(),
            screenRecordingGranted: CGPreflightScreenCaptureAccess()
        )
    }
}
