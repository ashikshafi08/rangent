import CoreGraphics
import Foundation

public final class ScreenAdapter {
    public init() {}

    public func captureStatus() -> JSONValue {
        .object([
            "screenRecordingGranted": .bool(CGPreflightScreenCaptureAccess()),
            "mainDisplayId": .number(Double(CGMainDisplayID()))
        ])
    }
}
