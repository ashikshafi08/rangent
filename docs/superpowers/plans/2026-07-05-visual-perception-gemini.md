# Visual Perception with Gemini Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the Rangent agent pixel-level perception: `screen.capture` produces real PNG evidence with scale metadata, a new `vision` tool asks Gemini grounded questions about screenshots, and the agent learns an AX-first / vision-on-recovery policy.

**Architecture:** The Swift bridge gains a `ScreenshotAdapter` (ScreenCaptureKit, injected behind a `ScreenCapturing` protocol like `FileAdapting`) that writes owner-only PNGs under `~/Library/Application Support/Rangent/evidence/screenshots/` and returns pixel + point dimensions and the scale factor. The Eve agent gains a `vision` tool that validates the image path resolves inside the screenshots evidence directory (`evidence/screenshots/`, not all of `evidence/` — run logs must never be uploadable) and carries real PNG magic bytes, sends the PNG to Gemini through the Vercel AI Gateway (`ai` package, already installed, `AI_GATEWAY_API_KEY` already wired), and returns grounded JSON — labels, normalized boxes, and converted screen-point boxes. Vision stays perception only: it never decides actions.

**Tech Stack:** Swift 6 / ScreenCaptureKit (`SCScreenshotManager.captureImage`, macOS 14+), ImageIO PNG writing, `ai@7` `generateObject` + `zod` via Vercel AI Gateway (`google/gemini-3.5-flash`), vitest, XCTest.

**Key facts the implementer must not rediscover:**

- The Swift package is `swift-tools-version: 6.0`, platform macOS 14+ (`apps/mac/Rangent/Package.swift`). Strict concurrency is on: cross-task mutable state needs an `@unchecked Sendable` box (precedent: `SpySleeper` in `BridgeDispatcherObservationTests.swift`).
- `BridgeDispatcher` handlers are synchronous and run per-connection on `DispatchQueue.global(qos: .userInitiated)` — a bounded ~3s blocking wait is safe. The TypeScript `BridgeClient` response timeout is 5000ms, so every capture must finish in well under 5s.
- Gemini bounding boxes are `[ymin, xmin, ymax, xmax]`, integers normalized 0–1000, relative to the uploaded image. Screen points = image pixels ÷ scaleFactor.
- `scaleFactor` is derived as `capturedPixelWidth / displayPointWidth` (no AppKit `NSScreen` calls needed — avoids main-thread concerns).
- `ai@^7.0.15` and `zod@^3.24.0` are already dependencies of `packages/eve-agent`. Plain model strings like `"google/gemini-3.5-flash"` route through the AI Gateway automatically when `AI_GATEWAY_API_KEY` is set (same credential Eve already uses). No new packages.
- Missing Screen Recording TCC: `CGPreflightScreenCaptureAccess()` returns false; ScreenCaptureKit throws `SCStreamErrorDomain` code -3801. Return a recoverable `permission_missing` bridge error.
- All TS imports use `.js` suffixes (NodeNext ESM). Tool files in `packages/eve-agent/agent/tools/<name>.ts` register as tool `<name>` via default-exported `defineTool`.
- Run Swift tests with `swift test` from `apps/mac/Rangent`. Run TS tests with `corepack pnpm --filter @rangent/eve-agent test` from the repo root. Typecheck with `corepack pnpm -r typecheck`.

---

## File Structure

| File | Action | Responsibility |
|------|--------|----------------|
| `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenshotAdapter.swift` | Create | ScreenCaptureKit capture, PNG write with 0700 dir / 0600 file, evidence struct |
| `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenAdapter.swift` | Delete | Obsolete `captureStatus()` — replaced by `ScreenshotAdapter`; permission booleans live in `PermissionsAdapter` |
| `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift` | Modify | Inject `ScreenCapturing`, rewrite `screen.capture` case, add `includeScreenshot` to `mac.observe` (Task 4) |
| `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeDispatcherScreenTests.swift` | Create | Spy-based dispatcher tests + live gated adapter test |
| `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift` | Modify | Delete the stale `screen.capture` status-shape test |
| `packages/eve-agent/src/vision-client.ts` | Create | Path validation, Gemini call, box→pixel→point grounding |
| `packages/eve-agent/agent/tools/vision.ts` | Create | `vision` Eve tool (thin wrapper over vision-client) |
| `packages/eve-agent/tests/vision-client.test.ts` | Create | Unit tests: path validation, grounding math, message shape (mocked `ai`) |
| `packages/eve-agent/evals/visual-perception-smoke.eval.ts` | Create | Live gated eval: capture → vision → grounded evidence |
| `packages/eve-agent/tests/visual-perception-smoke.eval.test.ts` | Create | Unit tests for the eval definition |
| `packages/eve-agent/agent/tools/mac.ts` | Modify | Tool description: new `screen.capture` result shape |
| `packages/eve-agent/agent/instructions.md` | Modify | Visual perception section (AX-first policy) |
| `packages/eve-agent/src/task-runner-prompt.ts` | Modify | One vision-policy line |
| `packages/eve-agent/tests/task-runner-prompt.test.ts` | Modify | Assert the new line |
| `packages/eve-agent/evals/mac-primitives-smoke.eval.ts` | Modify | Prompt wording for new `screen.capture` behavior |

---

### Task 1: `feat(mac): capture screenshots as secure evidence`

Replace `screen.capture`'s permission-status result with a real ScreenCaptureKit capture that writes an owner-only PNG and returns `{ imagePath, pixelWidth, pixelHeight, pointWidth, pointHeight, scaleFactor, displayId, capturedAt }`.

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenshotAdapter.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift` (init at ~lines 20–48, `screen.capture` case at ~line 66)
- Modify: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift` (delete `testScreenCaptureDispatchReturnsStatusObservationWithoutLease`, ~lines 115–134)
- Test: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeDispatcherScreenTests.swift`

- [ ] **Step 1: Write the failing dispatcher tests**

Create `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeDispatcherScreenTests.swift`:

```swift
import CoreGraphics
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
        let attributes = try FileManager.default.attributesOfItem(atPath: shot.imagePath)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.int16Value, 0o600)
        let dayDirectory = (shot.imagePath as NSString).deletingLastPathComponent
        let directoryAttributes = try FileManager.default.attributesOfItem(atPath: dayDirectory)
        XCTAssertEqual((directoryAttributes[.posixPermissions] as? NSNumber)?.int16Value, 0o700)
    }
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run from `apps/mac/Rangent`: `swift test 2>&1 | tail -5`
Expected: compile FAILURE — `ScreenshotEvidence`, `ScreenshotError`, `ScreenCapturing`, and the `screenCapturer:` init parameter do not exist yet.

- [ ] **Step 3: Create the ScreenshotAdapter**

Create `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenshotAdapter.swift`:

```swift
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
}

protocol ScreenCapturing: AnyObject, Sendable {
    func captureMainDisplay() throws -> ScreenshotEvidence
}

/// Captures the main display through ScreenCaptureKit and writes owner-only PNG
/// evidence the agent (and vision tools) can reference by path.
public final class ScreenshotAdapter: ScreenCapturing, Sendable {
    /// Bounded so screen.capture always answers before the client's 5s response timeout.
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

    /// Mirrors the TypeScript evidence-log convention:
    /// ~/Library/Application Support/Rangent/evidence/screenshots/YYYY-MM-DD/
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

    // MARK: - ScreenCaptureKit

    private struct DisplayCapture {
        let image: CGImage
        let pointWidth: Int
        let pointHeight: Int
        let displayId: UInt32
    }

    /// Semaphore-guarded handoff between the capture Task and the synchronous
    /// dispatcher thread; the wait/signal pair provides the happens-before edge.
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

                let pointPixelScale = CGFloat(filter.pointPixelScale)
                let configuration = SCStreamConfiguration()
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
                box.result = .failure(error)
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
            throw ScreenshotError.captureFailed(String(describing: error))
        }
    }

    // MARK: - PNG evidence

    private func writeOwnerOnlyPNG(_ image: CGImage, capturedAt: Date) throws -> URL {
        let directory = evidenceRoot.appendingPathComponent(Self.dayString(from: capturedAt))
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: Int16(0o700))]
        )
        // createDirectory only applies attributes to directories it creates;
        // re-assert owner-only permissions on directories that already existed.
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

    // MARK: - Formatting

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
```

Note on `configuration.width/height`: `SCContentFilter.contentRect` and `pointPixelScale` (both macOS 14+) give the exact pixel output size without touching AppKit. If `filter.pointPixelScale` is unavailable at compile time under the local SDK, fall back to `configuration.width = display.width * 2; configuration.height = display.height * 2` with `captureResolution = .best` — `.best` makes ScreenCaptureKit pick native resolution and the evidence reports actual `image.width` regardless.

- [ ] **Step 4: Wire the dispatcher**

In `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`, add the injected capturer. Replace the stored properties and both inits (current ~lines 19–48):

```swift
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
```

Replace the `screen.capture` case (currently `return .success(id: request.id, result: ScreenAdapter().captureStatus())`):

```swift
        case "screen.capture":
            return captureScreenResponse(id: request.id)
```

Add these helpers near the other private helpers at the bottom of the class:

```swift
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
```

Delete `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenAdapter.swift` — its only method `captureStatus()` is now dead (`permissions.status` and `mac.observe` use `PermissionsAdapter`, which owns `CGPreflightScreenCaptureAccess`). Verify with a grep for `ScreenAdapter` before deleting; the only reference is the `screen.capture` case being replaced.

- [ ] **Step 5: Delete the stale shape test**

In `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift`, delete the whole `testScreenCaptureDispatchReturnsStatusObservationWithoutLease` method (~lines 115–134; it asserts the old `screenRecordingGranted`/`mainDisplayId` result shape and would perform a real capture now). Coverage moves to `BridgeDispatcherScreenTests`.

- [ ] **Step 6: Run Swift tests**

Run from `apps/mac/Rangent`: `swift test 2>&1 | tail -5`
Expected: PASS. The live test skips unless the test runner has Screen Recording permission.

- [ ] **Step 7: Commit**

```bash
git rm apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenAdapter.swift
git add apps/mac/Rangent
git commit -m "feat(mac): capture screenshots as secure evidence"
```

(`git rm` also works when the file was already deleted from the working tree in Step 4; it stages the removal.)

---

### Task 2: `feat(eve): add grounded Gemini screenshot inspection`

A `vision` Eve tool: `{ imagePath, question, pixelWidth?, pixelHeight?, scaleFactor? }` → Gemini via AI Gateway → `{ answer, elements: [{ label, box, confidence, pixelBox?, screenPointBox? }] }`. Before any bytes leave the machine, the path must (a) end in `.png`, (b) resolve — symlinks included — inside `~/Library/Application Support/Rangent/evidence/screenshots/` (never the broader `evidence/` root, which holds run logs), and (c) start with the PNG magic bytes.

**Files:**
- Create: `packages/eve-agent/src/vision-client.ts`
- Create: `packages/eve-agent/agent/tools/vision.ts`
- Test: `packages/eve-agent/tests/vision-client.test.ts`

- [ ] **Step 1: Write the failing unit tests**

Create `packages/eve-agent/tests/vision-client.test.ts`:

```typescript
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";

const generateObjectMock = vi.hoisted(() => vi.fn());
vi.mock("ai", () => ({ generateObject: generateObjectMock }));

import {
  DEFAULT_VISION_MODEL,
  assertScreenshotPathReadable,
  groundElement,
  inspectScreenshot
} from "../src/vision-client.js";

const PNG_MAGIC = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

function pngFixtureBytes(suffix = "fixture") {
  return Buffer.concat([PNG_MAGIC, Buffer.from(suffix)]);
}

function makeScreenshotsRoot() {
  return fs.mkdtempSync(path.join(os.tmpdir(), "rangent-screenshots-"));
}

describe("assertScreenshotPathReadable", () => {
  it("accepts a real PNG that lives inside the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    fs.writeFileSync(imagePath, pngFixtureBytes());

    expect(() => assertScreenshotPathReadable(imagePath, root)).not.toThrow();
  });

  it("rejects paths outside the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const outside = path.join(os.tmpdir(), `rangent-outside-${Date.now()}.png`);
    fs.writeFileSync(outside, pngFixtureBytes());

    expect(() => assertScreenshotPathReadable(outside, root)).toThrow(
      /outside the Rangent screenshots directory/
    );
  });

  it("rejects symlinks that escape the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const outside = path.join(os.tmpdir(), `rangent-secret-${Date.now()}.png`);
    fs.writeFileSync(outside, pngFixtureBytes());
    const link = path.join(root, "shot_link.png");
    fs.symlinkSync(outside, link);

    expect(() => assertScreenshotPathReadable(link, root)).toThrow(
      /outside the Rangent screenshots directory/
    );
  });

  it("rejects non-png extensions even inside the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const logPath = path.join(root, "run_1.jsonl");
    fs.writeFileSync(logPath, pngFixtureBytes());

    expect(() => assertScreenshotPathReadable(logPath, root)).toThrow(
      /only \.png screenshot evidence/
    );
  });

  it("rejects files with a .png name but non-PNG contents", () => {
    const root = makeScreenshotsRoot();
    const fakePath = path.join(root, "shot_fake.png");
    fs.writeFileSync(fakePath, "not a png at all");

    expect(() => assertScreenshotPathReadable(fakePath, root)).toThrow(
      /not a PNG image/
    );
  });

  it("rejects missing files", () => {
    const root = makeScreenshotsRoot();

    expect(() =>
      assertScreenshotPathReadable(path.join(root, "missing.png"), root)
    ).toThrow();
  });
});

describe("groundElement", () => {
  it("converts a normalized Gemini box to image pixels and screen points", () => {
    const grounded = groundElement(
      { label: "Save button", box: [100, 250, 200, 500], confidence: 0.9 },
      { pixelWidth: 5120, pixelHeight: 2880, scaleFactor: 2 }
    );

    // box is [ymin, xmin, ymax, xmax] normalized 0-1000
    expect(grounded.pixelBox).toEqual({ x: 1280, y: 288, width: 1280, height: 288 });
    expect(grounded.screenPointBox).toEqual({ x: 640, y: 144, width: 640, height: 144 });
    expect(grounded.screenPointCenter).toEqual({ x: 960, y: 216 });
  });
});

describe("inspectScreenshot", () => {
  afterEach(() => {
    generateObjectMock.mockReset();
    delete process.env.RANGENT_VISION_MODEL;
  });

  it("sends the PNG bytes and question to the configured Gemini model", async () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    const pngBytes = pngFixtureBytes();
    fs.writeFileSync(imagePath, pngBytes);
    generateObjectMock.mockResolvedValue({
      object: { answer: "TextEdit is frontmost", elements: [] }
    });

    const result = await inspectScreenshot(
      { imagePath, question: "What app is visible?" },
      root
    );

    expect(result.answer).toBe("TextEdit is frontmost");
    const call = generateObjectMock.mock.calls[0][0];
    expect(call.model).toBe(DEFAULT_VISION_MODEL);
    const content = call.messages[0].content;
    expect(content[0]).toEqual({ type: "text", text: "What app is visible?" });
    expect(content[1].type).toBe("image");
    expect(content[1].mediaType).toBe("image/png");
    expect(Buffer.from(content[1].image).equals(pngBytes)).toBe(true);
  });

  it("grounds elements to screen points when capture metadata is provided", async () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    fs.writeFileSync(imagePath, pngFixtureBytes());
    generateObjectMock.mockResolvedValue({
      object: {
        answer: "found it",
        elements: [{ label: "Save button", box: [100, 250, 200, 500], confidence: 0.9 }]
      }
    });

    const result = await inspectScreenshot(
      {
        imagePath,
        question: "Where is the Save button?",
        pixelWidth: 5120,
        pixelHeight: 2880,
        scaleFactor: 2
      },
      root
    );

    expect(result.elements[0].screenPointCenter).toEqual({ x: 960, y: 216 });
  });

  it("refuses to upload files from outside the screenshots root", async () => {
    const root = makeScreenshotsRoot();
    const outside = path.join(os.tmpdir(), `rangent-outside-${Date.now()}.png`);
    fs.writeFileSync(outside, pngFixtureBytes());

    await expect(
      inspectScreenshot({ imagePath: outside, question: "?" }, root)
    ).rejects.toThrow(/outside the Rangent screenshots directory/);
    expect(generateObjectMock).not.toHaveBeenCalled();
  });

  it("honors RANGENT_VISION_MODEL", async () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    fs.writeFileSync(imagePath, pngFixtureBytes());
    process.env.RANGENT_VISION_MODEL = "google/gemini-3.1-flash-lite";
    generateObjectMock.mockResolvedValue({ object: { answer: "ok", elements: [] } });

    await inspectScreenshot({ imagePath, question: "?" }, root);

    expect(generateObjectMock.mock.calls[0][0].model).toBe("google/gemini-3.1-flash-lite");
  });
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run from repo root: `corepack pnpm --filter @rangent/eve-agent exec vitest run tests/vision-client.test.ts`
Expected: FAIL — cannot resolve `../src/vision-client.js`.

- [ ] **Step 3: Implement the vision client**

Create `packages/eve-agent/src/vision-client.ts`:

```typescript
import fs from "node:fs";
import { readFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { generateObject } from "ai";
import { z } from "zod";

export const DEFAULT_VISION_MODEL = "google/gemini-3.5-flash";
const VISION_TIMEOUT_MS = 30_000;
const PNG_MAGIC = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

// Gemini grounding convention: [ymin, xmin, ymax, xmax], integers normalized 0-1000,
// relative to the uploaded image. Keep constraints simple: Gemini's structured-output
// endpoint can reject complex schema constraint combinations with 400 errors.
const NormalizedCoordinate = z.number().int().min(0).max(1000);

const VisionElementSchema = z.object({
  label: z.string(),
  box: z.tuple([
    NormalizedCoordinate,
    NormalizedCoordinate,
    NormalizedCoordinate,
    NormalizedCoordinate
  ]),
  confidence: z.number().min(0).max(1)
});

const VisionInspectionSchema = z.object({
  answer: z.string(),
  elements: z.array(VisionElementSchema)
});

export type VisionElement = z.infer<typeof VisionElementSchema>;

export interface PixelBox {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface GroundedVisionElement extends VisionElement {
  pixelBox?: PixelBox;
  screenPointBox?: PixelBox;
  screenPointCenter?: { x: number; y: number };
}

export interface VisionInspection {
  answer: string;
  elements: GroundedVisionElement[];
  model: string;
  imagePath: string;
}

export interface InspectScreenshotInput {
  imagePath: string;
  question: string;
  pixelWidth?: number;
  pixelHeight?: number;
  scaleFactor?: number;
}

const VISION_SYSTEM_PROMPT = [
  "You analyze macOS UI screenshots. You only describe what is visible; you never decide actions.",
  "Answer the question directly, then list the UI elements that support your answer.",
  "Return bounding boxes as [ymin, xmin, ymax, xmax] with integer values normalized 0-1000.",
  "Confidence must be a number between 0 and 1.",
  "Never return masks. Limit to 25 elements.",
  "If an element appears multiple times, give each occurrence a unique label."
].join(" ");

export function screenshotsRootDirectory() {
  return path.join(
    os.homedir(),
    "Library",
    "Application Support",
    "Rangent",
    "evidence",
    "screenshots"
  );
}

// The vision tool uploads file bytes to an external API, so this check is a hard
// boundary: only bridge-produced screenshots may leave the machine. Scoped to
// evidence/screenshots/ (never the broader evidence/ root, which holds run logs),
// .png extension required, symlinks resolved, and PNG magic bytes verified.
export function assertScreenshotPathReadable(
  imagePath: string,
  screenshotsRoot = screenshotsRootDirectory()
) {
  if (path.extname(imagePath).toLowerCase() !== ".png") {
    throw new Error(
      `Refusing to inspect ${imagePath}: only .png screenshot evidence may be uploaded`
    );
  }

  const resolvedRoot = fs.realpathSync(screenshotsRoot);
  const resolvedImage = fs.realpathSync(imagePath);
  const rootPrefix = resolvedRoot.endsWith(path.sep)
    ? resolvedRoot
    : `${resolvedRoot}${path.sep}`;

  if (!resolvedImage.startsWith(rootPrefix)) {
    throw new Error(
      `Refusing to inspect ${imagePath}: it resolves outside the Rangent screenshots directory`
    );
  }

  assertPngMagicBytes(resolvedImage, imagePath);
}

function assertPngMagicBytes(resolvedImage: string, imagePath: string) {
  const header = Buffer.alloc(PNG_MAGIC.length);
  const fd = fs.openSync(resolvedImage, "r");
  try {
    const bytesRead = fs.readSync(fd, header, 0, PNG_MAGIC.length, 0);
    if (bytesRead !== PNG_MAGIC.length || !header.equals(PNG_MAGIC)) {
      throw new Error(
        `Refusing to inspect ${imagePath}: file is not a PNG image`
      );
    }
  } finally {
    fs.closeSync(fd);
  }
}

export function groundElement(
  element: VisionElement,
  capture: { pixelWidth: number; pixelHeight: number; scaleFactor: number }
): GroundedVisionElement {
  const [yMin, xMin, yMax, xMax] = element.box;
  const pixelBox = {
    x: Math.round((xMin / 1000) * capture.pixelWidth),
    y: Math.round((yMin / 1000) * capture.pixelHeight),
    width: Math.round(((xMax - xMin) / 1000) * capture.pixelWidth),
    height: Math.round(((yMax - yMin) / 1000) * capture.pixelHeight)
  };
  const screenPointBox = {
    x: Math.round(pixelBox.x / capture.scaleFactor),
    y: Math.round(pixelBox.y / capture.scaleFactor),
    width: Math.round(pixelBox.width / capture.scaleFactor),
    height: Math.round(pixelBox.height / capture.scaleFactor)
  };

  return {
    ...element,
    pixelBox,
    screenPointBox,
    screenPointCenter: {
      x: screenPointBox.x + Math.round(screenPointBox.width / 2),
      y: screenPointBox.y + Math.round(screenPointBox.height / 2)
    }
  };
}

export async function inspectScreenshot(
  input: InspectScreenshotInput,
  screenshotsRoot = screenshotsRootDirectory()
): Promise<VisionInspection> {
  assertScreenshotPathReadable(input.imagePath, screenshotsRoot);
  const imageBytes = await readFile(input.imagePath);
  const model = resolveVisionModel();

  const { object } = await generateObject({
    model,
    schema: VisionInspectionSchema,
    abortSignal: AbortSignal.timeout(VISION_TIMEOUT_MS),
    system: VISION_SYSTEM_PROMPT,
    messages: [
      {
        role: "user",
        content: [
          { type: "text", text: input.question },
          { type: "image", image: imageBytes, mediaType: "image/png" }
        ]
      }
    ]
  });

  const canGround =
    input.pixelWidth !== undefined &&
    input.pixelWidth > 0 &&
    input.pixelHeight !== undefined &&
    input.pixelHeight > 0 &&
    input.scaleFactor !== undefined &&
    input.scaleFactor > 0;

  return {
    answer: object.answer,
    elements: canGround
      ? object.elements.map((element) =>
          groundElement(element, {
            pixelWidth: input.pixelWidth as number,
            pixelHeight: input.pixelHeight as number,
            scaleFactor: input.scaleFactor as number
          })
        )
      : object.elements,
    model,
    imagePath: input.imagePath
  };
}

function resolveVisionModel() {
  const override = process.env.RANGENT_VISION_MODEL;
  return override === undefined || override.length === 0
    ? DEFAULT_VISION_MODEL
    : override;
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `corepack pnpm --filter @rangent/eve-agent exec vitest run tests/vision-client.test.ts`
Expected: PASS (all 11 tests).

- [ ] **Step 5: Create the Eve tool**

Create `packages/eve-agent/agent/tools/vision.ts`:

```typescript
import { defineTool } from "eve/tools";
import { z } from "zod";
import { inspectScreenshot } from "../../src/vision-client.js";

const visionInputSchema = {
  type: "object",
  properties: {
    imagePath: { type: "string", minLength: 1 },
    question: { type: "string", minLength: 1 },
    pixelWidth: { type: "number", exclusiveMinimum: 0 },
    pixelHeight: { type: "number", exclusiveMinimum: 0 },
    scaleFactor: { type: "number", exclusiveMinimum: 0 }
  },
  required: ["imagePath", "question"],
  additionalProperties: false
} as const;

const VisionToolInputSchema = z.object({
  imagePath: z.string().min(1),
  question: z.string().min(1),
  pixelWidth: z.number().positive().optional(),
  pixelHeight: z.number().positive().optional(),
  scaleFactor: z.number().positive().optional()
});

export default defineTool({
  description:
    "Ask Gemini a grounded question about a screenshot produced by mac screen.capture. " +
    "Pass the imagePath plus pixelWidth, pixelHeight, and scaleFactor from the screen.capture result " +
    "so detected elements come back with screenPointCenter coordinates you can click with input.click. " +
    "Vision is perception only: it reports what is visible with bounding boxes and confidence; " +
    "you decide what to do with it. Use it when the accessibility tree is empty, ambiguous, " +
    "or an AX-guided action had no visible effect.",
  inputSchema: visionInputSchema,
  async execute(input) {
    return inspectScreenshot(VisionToolInputSchema.parse(input));
  }
});
```

- [ ] **Step 6: Run the full package tests + typecheck**

Run: `corepack pnpm --filter @rangent/eve-agent test && corepack pnpm -r typecheck`
Expected: PASS (existing 55 tests + the 11 new ones), typecheck clean.

- [ ] **Step 7: Commit**

```bash
git add packages/eve-agent/src/vision-client.ts packages/eve-agent/agent/tools/vision.ts packages/eve-agent/tests/vision-client.test.ts
git commit -m "feat(eve): add grounded Gemini screenshot inspection"
```

---

### Task 3: `feat(evals): add visual perception smoke`

Live-gated eval: the agent opens TextEdit, captures the screen, asks the vision tool what is visible, and reports grounded evidence. Follows the exact `mac-primitives-smoke` pattern (opt-in via `RANGENT_RUN_LIVE_SMOKE_EVAL=1`).

**Files:**
- Create: `packages/eve-agent/evals/visual-perception-smoke.eval.ts`
- Test: `packages/eve-agent/tests/visual-perception-smoke.eval.test.ts`

- [ ] **Step 1: Write the failing eval-definition tests**

Create `packages/eve-agent/tests/visual-perception-smoke.eval.test.ts`:

```typescript
import { afterEach, describe, expect, it, vi } from "vitest";
import visualPerceptionSmokeEvalDefinition, {
  VISUAL_PERCEPTION_SMOKE_PROMPT
} from "../evals/visual-perception-smoke.eval.js";

describe("visualPerceptionSmokeEval", () => {
  const originalLiveEvalOptIn = process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;

  afterEach(() => {
    if (originalLiveEvalOptIn === undefined) {
      delete process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;
    } else {
      process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = originalLiveEvalOptIn;
    }
  });

  it("asks for capture before vision and passes capture metadata through", () => {
    expect(VISUAL_PERCEPTION_SMOKE_PROMPT.indexOf("screen.capture")).toBeLessThan(
      VISUAL_PERCEPTION_SMOKE_PROMPT.indexOf("vision")
    );
    expect(VISUAL_PERCEPTION_SMOKE_PROMPT).toContain("pixelWidth");
    expect(VISUAL_PERCEPTION_SMOKE_PROMPT).toContain("scaleFactor");
  });

  it("default-exports an Eve eval test function", () => {
    expect(visualPerceptionSmokeEvalDefinition.test).toEqual(expect.any(Function));
  });

  it("skips before sending unless the live smoke eval is explicitly enabled", async () => {
    delete process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;
    const skipError = new Error("skip");
    const t = {
      send: vi.fn(),
      skip: vi.fn(() => {
        throw skipError;
      })
    };

    await expect(
      visualPerceptionSmokeEvalDefinition.test(t as never)
    ).rejects.toThrow(skipError);

    expect(t.skip).toHaveBeenCalledWith(
      expect.stringContaining("RANGENT_RUN_LIVE_SMOKE_EVAL=1")
    );
    expect(t.send).not.toHaveBeenCalled();
  });

  it("asserts a clean run with capture and vision evidence when enabled", async () => {
    process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = "1";
    const t = {
      send: vi.fn(async () => undefined),
      skip: vi.fn(),
      succeeded: vi.fn(),
      noFailedActions: vi.fn(),
      calledTool: vi.fn()
    };

    await visualPerceptionSmokeEvalDefinition.test(t as never);

    expect(t.skip).not.toHaveBeenCalled();
    expect(t.send).toHaveBeenCalledWith(VISUAL_PERCEPTION_SMOKE_PROMPT);
    expect(t.succeeded).toHaveBeenCalledOnce();
    expect(t.noFailedActions).toHaveBeenCalledOnce();
    expect(t.calledTool).toHaveBeenCalledWith("mac", {
      input: { method: "screen.capture" }
    });
    expect(t.calledTool).toHaveBeenCalledWith("vision");
  });
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `corepack pnpm --filter @rangent/eve-agent exec vitest run tests/visual-perception-smoke.eval.test.ts`
Expected: FAIL — cannot resolve `../evals/visual-perception-smoke.eval.js`.

- [ ] **Step 3: Implement the eval**

Create `packages/eve-agent/evals/visual-perception-smoke.eval.ts`:

```typescript
import { defineEval } from "eve/evals";

export const VISUAL_PERCEPTION_SMOKE_PROMPT =
  "Using only the mac tool and the vision tool with the default lease, run a visual perception smoke test. " +
  "Open TextEdit with apps.open using bundleIdentifier com.apple.TextEdit and verify it is frontmost with mac.observe. " +
  "Capture the screen with screen.capture. " +
  "Then call the vision tool with the returned imagePath, pixelWidth, pixelHeight, and scaleFactor and the question " +
  "'Which app is frontmost and where is its close (red traffic light) button?'. " +
  "Report the vision answer, the detected element labels, and their screenPointCenter coordinates as bridge evidence. " +
  "Do not click anything based on the vision result.";

export const visualPerceptionSmokeEval = {
  name: "visual-perception-smoke",
  prompt: VISUAL_PERCEPTION_SMOKE_PROMPT
};

export default defineEval({
  description:
    "Opt-in live smoke for pixel perception: capture real screenshot evidence and ground it with Gemini.",
  async test(t) {
    if (process.env.RANGENT_RUN_LIVE_SMOKE_EVAL !== "1") {
      t.skip(
        "Set RANGENT_RUN_LIVE_SMOKE_EVAL=1 to run the live visual perception smoke eval."
      );
    }

    await t.send(VISUAL_PERCEPTION_SMOKE_PROMPT);
    t.succeeded();
    t.noFailedActions();
    t.calledTool("mac", { input: { method: "screen.capture" } });
    t.calledTool("vision");
  }
});
```

Note: this eval requires a cleanly working capture environment — Screen Recording must already be granted (the `rangent` CLI preflight and doctor script both check this) and `AI_GATEWAY_API_KEY` must be set. If `screen.capture` fails, `vision` cannot validly run, so a failed capture fails the eval. The recoverable `permission_missing` path is covered by the bridge unit tests in Task 1, not here.

- [ ] **Step 4: Run tests to verify they pass**

Run: `corepack pnpm --filter @rangent/eve-agent test`
Expected: PASS (all files).

- [ ] **Step 5: Commit**

```bash
git add packages/eve-agent/evals/visual-perception-smoke.eval.ts packages/eve-agent/tests/visual-perception-smoke.eval.test.ts
git commit -m "feat(evals): add visual perception smoke"
```

- [ ] **Step 6 (manual, when a live session is available): run the live eval**

```bash
RANGENT_RUN_LIVE_SMOKE_EVAL=1 corepack pnpm --filter @rangent/eve-agent exec eve eval visual-perception-smoke
```

Requires: packaged Rangent app running with Screen Recording + Accessibility granted, `AI_GATEWAY_API_KEY` in `.env`, unlocked GUI session. Record the outcome in `docs/verification/` like the earlier v0 smoke doc.

---

### Task 4: `feat(mac): optionally include screenshots in mac.observe`

`mac.observe { includeScreenshot: true }` adds a `screen` field with the same evidence object, so one call yields AX + windows + pixels. Capture failure degrades to `screen: { error }` instead of failing the whole observation.

**Files:**
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift` (the `mac.observe` case)
- Test: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeDispatcherScreenTests.swift` (append)

- [ ] **Step 1: Write the failing tests**

Append to `BridgeDispatcherScreenTests.swift` (inside the test class):

```swift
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
```

This file needs the same `encodedObject` helper the other dispatcher test files use. Add at the bottom of `BridgeDispatcherScreenTests.swift` (file scope, `private`):

```swift
private func encodedObject(from response: BridgeResponse) throws -> [String: Any] {
    let data = try JSONEncoder().encode(response)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}
```

(It is `private` in each existing test file, so redefining it here does not collide.)

- [ ] **Step 2: Run tests to verify they fail**

Run from `apps/mac/Rangent`: `swift test --filter BridgeDispatcherScreenTests 2>&1 | tail -5`
Expected: the two new observe tests FAIL (no `screen` field; `screen` nil assertions on failure case).

- [ ] **Step 3: Implement**

In `BridgeDispatcher.swift`, replace the `mac.observe` case:

```swift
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
```

Add the two helpers near the other private helpers:

```swift
    private func includeScreenshot(from request: BridgeRequest) -> Bool {
        guard case let .bool(include) = request.params["includeScreenshot"] else {
            return false
        }

        return include
    }

    /// Observation must degrade, not fail: a broken capture becomes data the agent
    /// can reason about instead of aborting the whole observation.
    private func screenObservationJSON() -> JSONValue {
        do {
            return screenshotEvidenceJSON(try screenCapturer.captureMainDisplay())
        } catch ScreenshotError.permissionMissing {
            return .object(["error": .string("permission_missing")])
        } catch {
            return .object(["error": .string("screen_capture_failed")])
        }
    }
```

- [ ] **Step 4: Run the full Swift suite**

Run from `apps/mac/Rangent`: `swift test 2>&1 | tail -5`
Expected: PASS (the pre-existing `testMacObserveReturnsCompositeObservationWithoutLease` in `BridgeDispatcherObservationTests.swift` still passes — it sends no params, so no capture happens and no `screen` key appears).

- [ ] **Step 5: Commit**

```bash
git add apps/mac/Rangent
git commit -m "feat(mac): optionally include screenshots in mac.observe"
```

---

### Task 5: `feat(eve): teach AX-first, vision-on-recovery policy`

Teach the agent when pixels are worth their cost: AX is free, instant, exact; vision costs a network call and returns estimates. AX first always; escalate on empty/shallow AX trees, inherently visual questions, or failed AX-guided actions.

**Files:**
- Modify: `packages/eve-agent/agent/instructions.md`
- Modify: `packages/eve-agent/agent/tools/mac.ts` (description string)
- Modify: `packages/eve-agent/src/task-runner-prompt.ts`
- Modify: `packages/eve-agent/evals/mac-primitives-smoke.eval.ts` (prompt wording)
- Test: `packages/eve-agent/tests/task-runner-prompt.test.ts`

- [ ] **Step 1: Write the failing prompt test**

In `packages/eve-agent/tests/task-runner-prompt.test.ts`, add to the existing assertions in the `wraps a one-shot user task...` test:

```typescript
    expect(prompt).toContain("vision");
    expect(prompt).toContain("accessibility tree");
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `corepack pnpm --filter @rangent/eve-agent exec vitest run tests/task-runner-prompt.test.ts`
Expected: FAIL — prompt does not contain "vision".

- [ ] **Step 3: Update the task-runner prompt**

In `packages/eve-agent/src/task-runner-prompt.ts`, insert one line after the `"Use mac.observe to find real click targets..."` line:

```typescript
    "AX first: prefer accessibility element frames for targets. When the accessibility tree is empty or ambiguous, or an AX-guided action had no visible effect, capture with screen.capture and ask the vision tool a pointed question, passing pixelWidth, pixelHeight, and scaleFactor so answers come back as clickable screenPointCenter coordinates.",
```

- [ ] **Step 4: Update the agent instructions**

In `packages/eve-agent/agent/instructions.md`, insert this section between "## Recovery playbook" and "## Rules":

```markdown
## Visual perception

You have two ways to see: the accessibility tree (via `mac.observe` / `ax.inspect`) and
pixels (via `screen.capture` + the `vision` tool). They have different costs:

- **AX is free, instant, and exact.** Element frames are real click targets. Always try AX first.
- **Vision costs a network call (~1-3s) and returns estimates.** Use it when it earns its cost:
  - The AX tree is empty or shallow for the frontmost app (common in Electron apps like
    Notion or Spotify) — the app is visible but AX cannot see inside it.
  - The task is inherently visual ("what does this chart show", "which image is selected").
  - An AX-guided click or type produced no visible effect twice — capture and ask vision
    what actually happened as a recovery route.

How to use vision correctly:

1. `screen.capture` returns `{ imagePath, pixelWidth, pixelHeight, pointWidth, pointHeight, scaleFactor, displayId, capturedAt }`.
2. Call `vision` with the `imagePath` **and** `pixelWidth`, `pixelHeight`, `scaleFactor` from
   that same capture. Ask one pointed question ("Where is the Save button?"), not "describe
   everything".
3. Detected elements come back with `screenPointCenter` — those are already in screen points
   and safe to pass to `input.click` directly. Never do the pixel-to-point math yourself.
4. The screen changes; a screenshot is stale the moment you act. Re-capture before asking
   follow-up questions.

Vision is perception, not decision-making. It reports what is visible with confidence
scores; you weigh that evidence, cross-check it against AX and window data when possible,
and you decide what to do.
```

Also update the parameter-names rule in "## Rules" from:

```markdown
- Use the bridge's exact parameter names: `bundleIdentifier`, `text`, `path`, `x`, `y`,
  `keys`, `ms`.
```

to:

```markdown
- Use the bridge's exact parameter names: `bundleIdentifier`, `text`, `path`, `x`, `y`,
  `keys`, `ms`, `includeScreenshot`; and the vision tool's `imagePath`, `question`,
  `pixelWidth`, `pixelHeight`, `scaleFactor`.
```

- [ ] **Step 5: Update the mac tool description**

In `packages/eve-agent/agent/tools/mac.ts`, replace the description's perception sentence so `screen.capture` reflects reality. The full new description string:

```typescript
  description:
    "Call one generic Rangent Mac bridge primitive with JSON params. Observe before mutation and verify after mutation. " +
    "Perception: mac.observe {} returns permissions + frontmost app + on-screen windows + the frontmost window's accessibility element tree (roles, titles, values, and frame {x,y,width,height} click targets) in one call; pass { includeScreenshot: true } to also get screenshot evidence; ax.inspect {} returns just the accessibility view; windows.list {} returns on-screen windows; screen.capture {} writes a PNG and returns { imagePath, pixelWidth, pixelHeight, pointWidth, pointHeight, scaleFactor, displayId, capturedAt } for use with the vision tool. " +
    "Recovery: mac.wait { ms } (1-3000) pauses so slow UI can settle; chain waits for longer. " +
    "Actions: apps.open/apps.activate { bundleIdentifier }, input.click { x, y } (use element frame centers from mac.observe or vision screenPointCenter), input.type { text }, input.hotkey { keys }, files.read/verify.fileExists { path }, files.write { path, text }. " +
    "Failed calls are recoverable signals: re-observe, adjust, and retry rather than giving up.",
```

- [ ] **Step 6: Update the primitives smoke prompt**

In `packages/eve-agent/evals/mac-primitives-smoke.eval.ts`, the prompt says "Call permissions.status, apps.frontmost, apps.listRunning, screen.capture, and ax.inspect." — `screen.capture` now performs a real capture, which is fine, but the report expectation should acknowledge it. Replace that first sentence's `screen.capture` clause:

```typescript
export const MAC_PRIMITIVES_SMOKE_PROMPT =
  "Using only the mac tool and the default lease, run a generic Mac primitive smoke test. Call permissions.status, apps.frontmost, apps.listRunning, screen.capture (report the returned imagePath), and ax.inspect. Then open TextEdit with apps.open using bundleIdentifier com.apple.TextEdit, activate it with apps.activate, press command+a with input.hotkey using keys ['command','a'], click at x 320 y 320 with input.click, type 'Rangent primitive coverage' with input.type, write 'Rangent primitive coverage' to ~/RangentDemo/primitive-smoke.txt with files.write, read the same path with files.read, and verify it exists with verify.fileExists. Stop after reporting the bridge evidence.";
```

- [ ] **Step 7: Run all TS tests + typecheck**

Run: `corepack pnpm -r test && corepack pnpm -r typecheck`
Expected: PASS everywhere. If `tests/scripts.test.ts` or eval tests assert prompt substrings that changed, fix the assertion to match the new wording (the only intentional prompt changes are the ones above).

- [ ] **Step 8: Commit**

```bash
git add packages/eve-agent
git commit -m "feat(eve): teach AX-first, vision-on-recovery policy"
```

---

## Deferred (explicitly out of scope for this plan)

- **Retention sweep** for `evidence/screenshots/` (delete older than N days) — small follow-up chore, kept out per review to keep Task 1 tight.
- **Planner model comparison** (GPT vs Gemini as planner) — run after vision exists, as a separate eval effort; vision module and planner are different jobs and this plan assumes both stay.
- **Downscaling before upload** — Gemini 3.x pricing is resolution-tier based, so full-resolution upload is acceptable for v0; revisit if latency or cost measurements say otherwise.

## Verification (after all tasks)

1. `swift test` from `apps/mac/Rangent` — expect ~100 tests, 0 failures.
2. `corepack pnpm -r test && corepack pnpm -r typecheck` from repo root — 0 failures.
3. Live (needs packaged app with Screen Recording granted, `.env` credentials, unlocked session):
   `RANGENT_RUN_LIVE_SMOKE_EVAL=1 corepack pnpm --filter @rangent/eve-agent exec eve eval visual-perception-smoke`
4. Record the live result in `docs/verification/2026-07-05-visual-perception-smoke.md` (successes and failures both, matching the v0 smoke doc's honesty).
