import CoreGraphics
import Foundation
import ScreenCaptureKit
import XCTest
@testable import RangentBridge

final class BridgeDispatcherScreenTests: XCTestCase {
    func testScreenCaptureReturnsScreenshotEvidenceWithoutLease() throws {
        let capturer = SpyScreenCapturer()
        capturer.result = .success(ScreenshotEvidence(
            imagePath: "/tmp/evidence/shot_1.png",
            pixelWidth: 5120,
            pixelHeight: 2880,
            pointWidth: 2560,
            pointHeight: 1440,
            scaleFactor: 2,
            displayId: 1,
            capturedAt: "2026-07-05T23:00:00.000Z"
        ))
        let dispatcher = BridgeDispatcher(screenCapturer: capturer)
        let request = BridgeRequest(id: "req_capture", method: "screen.capture", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.success(id: "req_capture", result: .object([
            "imagePath": .string("/tmp/evidence/shot_1.png"),
            "pixelWidth": .number(5120),
            "pixelHeight": .number(2880),
            "pointWidth": .number(2560),
            "pointHeight": .number(1440),
            "scaleFactor": .number(2),
            "displayId": .number(1),
            "capturedAt": .string("2026-07-05T23:00:00.000Z")
        ])))
        XCTAssertEqual(capturer.captureCallCount, 1)
    }

    func testScreenCaptureWithoutPermissionFailsRecoverably() {
        let capturer = SpyScreenCapturer()
        capturer.result = .failure(ScreenshotError.permissionMissing)
        let dispatcher = BridgeDispatcher(screenCapturer: capturer)
        let request = BridgeRequest(id: "req_capture", method: "screen.capture", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_capture", error: BridgeError(
            code: "permission_missing",
            message: "Screen Recording permission is not granted",
            recoverable: true
        )))
    }

    func testScreenCaptureFailureFailsRecoverably() {
        let capturer = SpyScreenCapturer()
        capturer.result = .failure(ScreenshotError.captureFailed("display asleep"))
        let dispatcher = BridgeDispatcher(screenCapturer: capturer)
        let request = BridgeRequest(id: "req_capture", method: "screen.capture", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_capture", error: BridgeError(
            code: "screen_capture_failed",
            message: "Screen capture failed",
            recoverable: true
        )))
    }

    func testScreenCaptureMapsScreenCaptureKitPermissionError() {
        let error = NSError(
            domain: SCStreamErrorDomain,
            code: SCStreamError.Code.userDeclined.rawValue
        )

        XCTAssertEqual(ScreenshotError.fromCaptureError(error), .permissionMissing)
    }

    func testMacObserveIncludesScreenshotWhenRequested() throws {
        let capturer = SpyScreenCapturer()
        capturer.result = .success(ScreenshotEvidence(
            imagePath: "/tmp/evidence/shot_2.png",
            pixelWidth: 5120,
            pixelHeight: 2880,
            pointWidth: 2560,
            pointHeight: 1440,
            scaleFactor: 2,
            displayId: 1,
            capturedAt: "2026-07-05T23:00:00.000Z"
        ))
        let dispatcher = BridgeDispatcher(screenCapturer: capturer)
        let request = BridgeRequest(
            id: "req_observe",
            method: "mac.observe",
            leaseId: nil,
            params: ["includeScreenshot": .bool(true)]
        )

        let response = dispatcher.handle(request)

        let object = try encodedObject(from: response)
        let result = try XCTUnwrap(object["result"] as? [String: Any])
        let screen = try XCTUnwrap(result["screen"] as? [String: Any])
        XCTAssertEqual(screen["imagePath"] as? String, "/tmp/evidence/shot_2.png")
        XCTAssertEqual(screen["scaleFactor"] as? Double, 2)
        XCTAssertEqual(capturer.captureCallCount, 1)
    }

    func testMacObserveOmitsScreenshotByDefault() throws {
        let capturer = SpyScreenCapturer()
        let dispatcher = BridgeDispatcher(screenCapturer: capturer)
        let request = BridgeRequest(id: "req_observe", method: "mac.observe", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        let object = try encodedObject(from: response)
        let result = try XCTUnwrap(object["result"] as? [String: Any])
        XCTAssertNil(result["screen"])
        XCTAssertEqual(capturer.captureCallCount, 0)
    }

    func testMacObserveDegradesGracefullyWhenScreenshotFails() throws {
        let capturer = SpyScreenCapturer()
        capturer.result = .failure(ScreenshotError.permissionMissing)
        let dispatcher = BridgeDispatcher(screenCapturer: capturer)
        let request = BridgeRequest(
            id: "req_observe",
            method: "mac.observe",
            leaseId: nil,
            params: ["includeScreenshot": .bool(true)]
        )

        let response = dispatcher.handle(request)

        let object = try encodedObject(from: response)
        let result = try XCTUnwrap(object["result"] as? [String: Any])
        let screen = try XCTUnwrap(result["screen"] as? [String: Any])
        XCTAssertEqual(screen["error"] as? String, "permission_missing")
        XCTAssertNotNil(result["frontmost"])
    }

    func testLiveCaptureWritesOwnerOnlyPngWhenPermissionGranted() throws {
        try XCTSkipUnless(
            CGPreflightScreenCaptureAccess(),
            "Screen Recording is not granted in this test environment"
        )

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("rangent-screenshot-tests-\(UUID().uuidString)")
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
        }

        let adapter = ScreenshotAdapter(evidenceRoot: root)
        let shot = try adapter.captureMainDisplay()

        XCTAssertTrue(shot.imagePath.hasPrefix(root.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: shot.imagePath))
        XCTAssertGreaterThan(shot.pixelWidth, 0)
        XCTAssertGreaterThan(shot.pointWidth, 0)
        XCTAssertGreaterThanOrEqual(shot.scaleFactor, 1)
        XCTAssertEqual(
            shot.scaleFactor,
            Double(shot.pixelWidth) / Double(shot.pointWidth),
            accuracy: 0.001
        )
        let imageData = try Data(contentsOf: URL(fileURLWithPath: shot.imagePath))
        XCTAssertEqual(Data(imageData.prefix(Self.pngMagic.count)), Self.pngMagic)
        let attributes = try FileManager.default.attributesOfItem(atPath: shot.imagePath)
        XCTAssertEqual((attributes[FileAttributeKey.posixPermissions] as? NSNumber)?.int16Value, 0o600)
        let dayDirectory = (shot.imagePath as NSString).deletingLastPathComponent
        let directoryAttributes = try FileManager.default.attributesOfItem(atPath: dayDirectory)
        XCTAssertEqual((directoryAttributes[FileAttributeKey.posixPermissions] as? NSNumber)?.int16Value, 0o700)
    }

    private static let pngMagic = Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
}

private func encodedObject(from response: BridgeResponse) throws -> [String: Any] {
    let data = try JSONEncoder().encode(response)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private final class SpyScreenCapturer: ScreenCapturing, @unchecked Sendable {
    var result: Result<ScreenshotEvidence, Error> =
        .failure(ScreenshotError.captureFailed("unconfigured spy"))
    private(set) var captureCallCount = 0

    func captureMainDisplay() throws -> ScreenshotEvidence {
        captureCallCount += 1
        return try result.get()
    }
}
