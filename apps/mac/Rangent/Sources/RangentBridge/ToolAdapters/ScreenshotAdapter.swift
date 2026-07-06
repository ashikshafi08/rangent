import CoreGraphics
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

public struct ScreenshotEvidence: Equatable, Sendable {
    public let imagePath: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let pointWidth: Int
    public let pointHeight: Int
    public let scaleFactor: Double
    public let displayId: UInt32
    public let capturedAt: String

    public init(
        imagePath: String,
        pixelWidth: Int,
        pixelHeight: Int,
        pointWidth: Int,
        pointHeight: Int,
        scaleFactor: Double,
        displayId: UInt32,
        capturedAt: String
    ) {
        self.imagePath = imagePath
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.pointWidth = pointWidth
        self.pointHeight = pointHeight
        self.scaleFactor = scaleFactor
        self.displayId = displayId
        self.capturedAt = capturedAt
    }
}

public enum ScreenshotError: Error, Equatable {
    case permissionMissing
    case mainDisplayNotFound
    case captureTimedOut
    case captureFailed(String)
    case writeFailed(String)

    static func fromCaptureError(_ error: Error) -> ScreenshotError {
        if let screenshotError = error as? ScreenshotError {
            return screenshotError
        }

        let nsError = error as NSError
        if nsError.domain == SCStreamErrorDomain,
           nsError.code == SCStreamError.Code.userDeclined.rawValue {
            return .permissionMissing
        }

        return .captureFailed(String(describing: error))
    }
}

protocol ScreenCapturing: AnyObject, Sendable {
    func captureMainDisplay() throws -> ScreenshotEvidence
}

public final class ScreenshotAdapter: ScreenCapturing, Sendable {
    static let captureTimeout: TimeInterval = 3

    private let evidenceRoot: URL
    private let now: @Sendable () -> Date

    public convenience init() {
        self.init(evidenceRoot: Self.defaultEvidenceRoot())
    }

    init(
        evidenceRoot: URL,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.evidenceRoot = evidenceRoot
        self.now = now
    }

    public static func defaultEvidenceRoot() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("Rangent")
            .appendingPathComponent("evidence")
            .appendingPathComponent("screenshots")
    }

    public func captureMainDisplay() throws -> ScreenshotEvidence {
        guard CGPreflightScreenCaptureAccess() else {
            throw ScreenshotError.permissionMissing
        }

        let capturedAt = now()
        let capture = try captureMainDisplayImageSync()
        let url = try writeOwnerOnlyPNG(capture.image, capturedAt: capturedAt)
        let pixelWidth = capture.image.width
        let pixelHeight = capture.image.height
        let scaleFactor = capture.pointWidth > 0
            ? Double(pixelWidth) / Double(capture.pointWidth)
            : 1

        return ScreenshotEvidence(
            imagePath: url.path,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            pointWidth: capture.pointWidth,
            pointHeight: capture.pointHeight,
            scaleFactor: scaleFactor,
            displayId: capture.displayId,
            capturedAt: Self.iso8601String(from: capturedAt)
        )
    }

    private struct DisplayCapture {
        let image: CGImage
        let pointWidth: Int
        let pointHeight: Int
        let displayId: UInt32
    }

    private final class CaptureResultBox: @unchecked Sendable {
        var result: Result<DisplayCapture, Error>?
    }

    private func captureMainDisplayImageSync() throws -> DisplayCapture {
        let semaphore = DispatchSemaphore(value: 0)
        let box = CaptureResultBox()

        Task.detached(priority: .userInitiated) {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(
                    false,
                    onScreenWindowsOnly: true
                )
                let mainDisplayId = CGMainDisplayID()
                guard let display = content.displays.first(where: { $0.displayID == mainDisplayId }) else {
                    throw ScreenshotError.mainDisplayNotFound
                }

                let filter = SCContentFilter(
                    display: display,
                    excludingApplications: [],
                    exceptingWindows: []
                )
                let configuration = SCStreamConfiguration()
                let pointPixelScale = CGFloat(filter.pointPixelScale)
                configuration.captureResolution = .best
                configuration.width = Int(filter.contentRect.width * pointPixelScale)
                configuration.height = Int(filter.contentRect.height * pointPixelScale)
                configuration.pixelFormat = kCVPixelFormatType_32BGRA
                configuration.capturesAudio = false
                configuration.showsCursor = false

                let image = try await SCScreenshotManager.captureImage(
                    contentFilter: filter,
                    configuration: configuration
                )
                box.result = .success(DisplayCapture(
                    image: image,
                    pointWidth: display.width,
                    pointHeight: display.height,
                    displayId: display.displayID
                ))
            } catch {
                box.result = .failure(ScreenshotError.fromCaptureError(error))
            }

            semaphore.signal()
        }

        guard semaphore.wait(timeout: .now() + Self.captureTimeout) == .success else {
            throw ScreenshotError.captureTimedOut
        }
        guard let outcome = box.result else {
            throw ScreenshotError.captureFailed("capture produced no result")
        }

        switch outcome {
        case let .success(capture):
            return capture
        case let .failure(error as ScreenshotError):
            throw error
        case let .failure(error):
            throw ScreenshotError.fromCaptureError(error)
        }
    }

    private func writeOwnerOnlyPNG(_ image: CGImage, capturedAt: Date) throws -> URL {
        let directory = evidenceRoot.appendingPathComponent(Self.dayString(from: capturedAt))
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: Int16(0o700))]
        )
        for directoryURL in [evidenceRoot, directory] {
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o700))],
                ofItemAtPath: directoryURL.path
            )
        }

        let url = directory.appendingPathComponent("shot_\(UUID().uuidString).png")
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw ScreenshotError.writeFailed("could not create PNG destination")
        }

        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ScreenshotError.writeFailed("could not finalize PNG")
        }
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o600))],
            ofItemAtPath: url.path
        )
        return url
    }

    private static func dayString(from date: Date) -> String {
        String(iso8601String(from: date).prefix(10))
    }

    private static func iso8601String(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }
}
