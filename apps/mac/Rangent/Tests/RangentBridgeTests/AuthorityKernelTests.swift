import XCTest
@testable import RangentBridge

final class AuthorityKernelTests: XCTestCase {
    func testDecodesTypeScriptLeaseFixture() throws {
        let data = """
        {
          "id": "lease_1",
          "mode": "normal",
          "subject": "TextEdit demo",
          "intent": "write a demo note",
          "allowedMethods": ["apps.open", "input.type"],
          "allowedApps": ["com.apple.TextEdit"],
          "allowedPathRoots": [],
          "createdFromTranscript": "Open TextEdit and write a demo note.",
          "expiresAt": "2026-07-05T15:00:00.000Z",
          "revoked": false
        }
        """.data(using: .utf8)!

        let lease = try JSONDecoder().decode(Lease.self, from: data)

        XCTAssertEqual(lease.id, "lease_1")
        XCTAssertEqual(lease.mode, .normal)
        XCTAssertEqual(lease.subject, "TextEdit demo")
        XCTAssertEqual(lease.intent, "write a demo note")
        XCTAssertEqual(lease.allowedMethods, ["apps.open", "input.type"])
        XCTAssertEqual(lease.allowedApps, ["com.apple.TextEdit"])
        XCTAssertEqual(lease.allowedPathRoots, [])
        XCTAssertEqual(lease.createdFromTranscript, "Open TextEdit and write a demo note.")
        XCTAssertEqual(lease.expiresAt, Date(timeIntervalSince1970: 1_783_263_600))
        XCTAssertFalse(lease.revoked)
    }

    func testDecodesTypeScriptLeaseFixtureWithDefaultedFieldsOmitted() throws {
        let data = """
        {
          "id": "lease_1",
          "mode": "normal",
          "subject": "TextEdit demo",
          "intent": "write a demo note",
          "allowedMethods": ["apps.open", "input.type"],
          "createdFromTranscript": "Open TextEdit and write a demo note.",
          "expiresAt": "2026-07-05T15:00:00.000Z"
        }
        """.data(using: .utf8)!

        let lease = try JSONDecoder().decode(Lease.self, from: data)

        XCTAssertEqual(lease.allowedApps, [])
        XCTAssertEqual(lease.allowedPathRoots, [])
        XCTAssertFalse(lease.revoked)
    }

    func testEncodesLeaseExpiryAsIso8601String() throws {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 1_783_263_600)
        )

        let data = try JSONEncoder().encode(lease)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(object["createdFromTranscript"] as? String, "Open TextEdit and write a demo note.")
        XCTAssertEqual(object["expiresAt"] as? String, "2026-07-05T15:00:00.000Z")
    }

    func testAllowsObservationMethodsWithoutLease() {
        let kernel = AuthorityKernel()

        for method in observationMethods {
            let decision = kernel.decide(method: method, lease: nil)

            XCTAssertTrue(decision.allowed, method)
            XCTAssertEqual(decision.reason, "observation methods are allowed", method)
        }
    }

    func testInputMutationMethodsRequireLeaseTargetAndAllowedApp() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in inputMutationMethods {
            let noLease = kernel.decide(
                method: method,
                lease: nil,
                targetBundleIdentifier: "com.apple.TextEdit",
                now: now
            )

            XCTAssertFalse(noLease.allowed, method)
            XCTAssertEqual(noLease.reason, "mutation requires a lease", method)

            let lease = makeLease(
                mode: .normal,
                allowedMethods: [method],
                allowedApps: ["com.apple.TextEdit"],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let missingTarget = kernel.decide(method: method, lease: lease, now: now)

            XCTAssertFalse(missingTarget.allowed, method)
            XCTAssertEqual(missingTarget.reason, "app target is required", method)

            let emptyTarget = kernel.decide(
                method: method,
                lease: lease,
                targetBundleIdentifier: "",
                now: now
            )

            XCTAssertFalse(emptyTarget.allowed, method)
            XCTAssertEqual(emptyTarget.reason, "app target is required", method)

            let outsideScope = kernel.decide(
                method: method,
                lease: lease,
                targetBundleIdentifier: "com.apple.Notes",
                now: now
            )

            XCTAssertFalse(outsideScope.allowed, method)
            XCTAssertEqual(outsideScope.reason, "app target is outside lease scope", method)

            let allowance = kernel.decide(
                method: method,
                lease: lease,
                targetBundleIdentifier: "com.apple.TextEdit",
                now: now
            )

            XCTAssertTrue(allowance.allowed, method)
            XCTAssertEqual(allowance.reason, "method is inside lease scope", method)
        }
    }

    func testFileMethodsRequireLeaseTargetPathAndAllowedPathRoot() throws {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("rangent-demo", isDirectory: true)
        let outsideRoot = tempDirectory.appendingPathComponent("other-demo", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideRoot, withIntermediateDirectories: true)

        for method in fileMethods {
            let noLease = kernel.decide(
                method: method,
                lease: nil,
                targetPath: allowedRoot.appendingPathComponent("note.txt").path,
                now: now
            )

            XCTAssertFalse(noLease.allowed, method)
            XCTAssertEqual(noLease.reason, "mutation requires a lease", method)

            let lease = makeLease(
                allowedMethods: [method],
                allowedPathRoots: [allowedRoot.path],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let missingTarget = kernel.decide(method: method, lease: lease, now: now)

            XCTAssertFalse(missingTarget.allowed, method)
            XCTAssertEqual(missingTarget.reason, "file target is required", method)

            let outsideScope = kernel.decide(
                method: method,
                lease: lease,
                targetPath: outsideRoot.appendingPathComponent("note.txt").path,
                now: now
            )

            XCTAssertFalse(outsideScope.allowed, method)
            XCTAssertEqual(outsideScope.reason, "file target is outside lease scope", method)

            let insideScope = kernel.decide(
                method: method,
                lease: lease,
                targetPath: allowedRoot.appendingPathComponent("note.txt").path,
                now: now
            )

            XCTAssertTrue(insideScope.allowed, method)
            XCTAssertEqual(insideScope.reason, "method is inside lease scope", method)
        }
    }

    func testFileMethodsDenyEmptyAllowedPathRoots() {
        let lease = makeLease(
            allowedMethods: ["files.write"],
            allowedPathRoots: [],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.write",
            lease: lease,
            targetPath: "/tmp/rangent-demo/note.txt",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "file target is outside lease scope")
    }

    func testFilePathScopeRequiresPathComponentBoundary() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("rangent-demo", isDirectory: true)
        let siblingRoot = tempDirectory.appendingPathComponent("rangent-demo-evil", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: siblingRoot, withIntermediateDirectories: true)

        let lease = makeLease(
            allowedMethods: ["files.read"],
            allowedPathRoots: [allowedRoot.path],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.read",
            lease: lease,
            targetPath: siblingRoot.appendingPathComponent("file.txt").path,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "file target is outside lease scope")
    }

    func testFilePathScopeAllowsRootItselfAndStandardizedChildPaths() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("rangent-demo", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)

        let lease = makeLease(
            allowedMethods: ["verify.fileExists"],
            allowedPathRoots: ["\(allowedRoot.path)/."],
            expiresAt: Date(timeIntervalSince1970: 200)
        )
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        let rootItself = kernel.decide(
            method: "verify.fileExists",
            lease: lease,
            targetPath: allowedRoot.path,
            now: now
        )
        let childPath = kernel.decide(
            method: "verify.fileExists",
            lease: lease,
            targetPath: "\(allowedRoot.path)/nested/../file.txt",
            now: now
        )

        XCTAssertTrue(rootItself.allowed)
        XCTAssertTrue(childPath.allowed)
    }

    func testRootPathScopeAllowsAnyAbsoluteFileTarget() {
        let lease = makeLease(
            allowedMethods: ["files.write"],
            allowedPathRoots: ["/"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.write",
            lease: lease,
            targetPath: "/Users/ash/Desktop/rangent-test.txt",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertTrue(decision.allowed)
        XCTAssertEqual(decision.reason, "method is inside lease scope")
    }

    func testFileMethodsDenyExistingSymlinkEscapeUnderAllowedRoot() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("allowed", isDirectory: true)
        let outsideRoot = tempDirectory.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideRoot, withIntermediateDirectories: true)
        try "secret".write(
            to: outsideRoot.appendingPathComponent("secret.txt"),
            atomically: true,
            encoding: .utf8
        )
        try FileManager.default.createSymbolicLink(
            at: allowedRoot.appendingPathComponent("link", isDirectory: true),
            withDestinationURL: outsideRoot
        )

        let lease = makeLease(
            allowedMethods: Set(fileMethods),
            allowedPathRoots: [allowedRoot.path],
            expiresAt: Date(timeIntervalSince1970: 200)
        )
        let now = Date(timeIntervalSince1970: 100)

        for method in fileMethods {
            let decision = AuthorityKernel().decide(
                method: method,
                lease: lease,
                targetPath: allowedRoot.appendingPathComponent("link/secret.txt").path,
                now: now
            )

            XCTAssertFalse(decision.allowed, method)
            XCTAssertEqual(decision.reason, "file target is outside lease scope", method)
        }
    }

    func testFilePathScopeDeniesSymlinkEscapeBeforeDotDotStandardization() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("allowed", isDirectory: true)
        let outsideRoot = tempDirectory.appendingPathComponent("outside", isDirectory: true)
        let symlinkTarget = outsideRoot.appendingPathComponent("child", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: symlinkTarget, withIntermediateDirectories: true)
        try "secret".write(
            to: outsideRoot.appendingPathComponent("secret.txt"),
            atomically: true,
            encoding: .utf8
        )
        try FileManager.default.createSymbolicLink(
            at: allowedRoot.appendingPathComponent("link", isDirectory: true),
            withDestinationURL: symlinkTarget
        )
        let lease = makeLease(
            allowedMethods: ["files.write"],
            allowedPathRoots: [allowedRoot.path],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.write",
            lease: lease,
            targetPath: "\(allowedRoot.path)/link/../secret.txt",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "file target is outside lease scope")
    }

    func testFilePathScopeAllowsNewFileUnderExistingAllowedRoot() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("allowed", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        let lease = makeLease(
            allowedMethods: ["files.write"],
            allowedPathRoots: [allowedRoot.path],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.write",
            lease: lease,
            targetPath: allowedRoot.appendingPathComponent("new-directory/new-file.txt").path,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertTrue(decision.allowed)
        XCTAssertEqual(decision.reason, "method is inside lease scope")
    }

    func testFilePathScopeDeniesRelativeTargetPath() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("allowed", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        let lease = makeLease(
            allowedMethods: ["files.write"],
            allowedPathRoots: [allowedRoot.path],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.write",
            lease: lease,
            targetPath: "new-file.txt",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "file target is outside lease scope")
    }

    func testFilePathScopeDeniesNonexistentAllowedRoot() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let missingRoot = tempDirectory.appendingPathComponent("missing", isDirectory: true)
        let lease = makeLease(
            allowedMethods: ["files.write"],
            allowedPathRoots: [missingRoot.path],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.write",
            lease: lease,
            targetPath: missingRoot.appendingPathComponent("new-file.txt").path,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "file target is outside lease scope")
    }

    func testAppMutationMethodsRequireLeaseAndAllowedTargetApp() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in appMutationMethods {
            let denial = kernel.decide(
                method: method,
                lease: nil,
                targetBundleIdentifier: "com.apple.TextEdit",
                now: now
            )

            XCTAssertFalse(denial.allowed, method)
            XCTAssertEqual(denial.reason, "mutation requires a lease", method)

            let lease = makeLease(
                allowedMethods: [method],
                allowedApps: ["com.apple.TextEdit"],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let allowance = kernel.decide(
                method: method,
                lease: lease,
                targetBundleIdentifier: "com.apple.TextEdit",
                now: now
            )

            XCTAssertTrue(allowance.allowed, method)
            XCTAssertEqual(allowance.reason, "method is inside lease scope", method)
        }
    }

    func testDeniesAppMutationWhenTargetAppIsMissing() {
        let lease = makeLease(
            allowedMethods: ["apps.open"],
            allowedApps: ["com.apple.TextEdit"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "apps.open",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "app target is required")
    }

    func testDeniesAppMutationWhenTargetAppIsOutsideLeaseScope() {
        let lease = makeLease(
            allowedMethods: ["apps.open"],
            allowedApps: ["com.apple.TextEdit"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "apps.open",
            lease: lease,
            targetBundleIdentifier: "com.apple.Notes",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "app target is outside lease scope")
    }

    func testDeniesAppMutationWhenAllowedAppsIsEmpty() {
        let lease = makeLease(
            allowedMethods: ["apps.open"],
            allowedApps: [],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "apps.open",
            lease: lease,
            targetBundleIdentifier: "com.apple.TextEdit",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "app target is outside lease scope")
    }

    func testWildcardAllowedAppsAllowsAnyNonEmptyTargetApp() {
        let lease = makeLease(
            allowedMethods: ["apps.open"],
            allowedApps: ["*"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        for bundleIdentifier in ["com.apple.finder", "company.thebrowser.dia"] {
            let decision = AuthorityKernel().decide(
                method: "apps.open",
                lease: lease,
                targetBundleIdentifier: bundleIdentifier,
                now: Date(timeIntervalSince1970: 100)
            )

            XCTAssertTrue(decision.allowed, bundleIdentifier)
            XCTAssertEqual(decision.reason, "method is inside lease scope", bundleIdentifier)
        }
    }

    func testWildcardAllowedAppsStillRequiresTargetApp() {
        let lease = makeLease(
            allowedMethods: ["apps.open"],
            allowedApps: ["*"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "apps.open",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "app target is required")
    }

    func testSudoMethodsRequireSudoLease() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in sudoMethods {
            let normalLease = makeLease(
                mode: .normal,
                allowedMethods: [method],
                expiresAt: Date(timeIntervalSince1970: 200)
            )

            let denial = kernel.decide(method: method, lease: normalLease, now: now)

            XCTAssertFalse(denial.allowed, method)
            XCTAssertEqual(denial.reason, "method requires sudo lease", method)

            let sudoLease = makeLease(
                mode: .sudo,
                allowedMethods: [method],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let allowance = kernel.decide(method: method, lease: sudoLease, now: now)

            XCTAssertTrue(allowance.allowed, method)
            XCTAssertEqual(allowance.reason, "method is inside lease scope", method)
        }
    }

    func testDeniesRevokedLease() {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 200),
            revoked: true
        )

        let decision = AuthorityKernel().decide(
            method: "input.type",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "lease is revoked")
    }

    func testDeniesExpiredLease() {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 100)
        )

        let decision = AuthorityKernel().decide(
            method: "input.type",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "lease is expired")
    }

    func testDeniesMethodOutsideLeaseScope() {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "input.click",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "method is outside lease scope")
    }

    func testDeniesSudoMethodWithoutSudoLease() {
        let lease = makeLease(
            mode: .normal,
            allowedMethods: ["files.delete"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.delete",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "method requires sudo lease")
    }

    private func makeLease(
        mode: LeaseMode = .normal,
        allowedMethods: Set<String>,
        allowedApps: Set<String> = ["com.apple.TextEdit"],
        allowedPathRoots: Set<String> = [],
        expiresAt: Date,
        revoked: Bool = false
    ) -> Lease {
        Lease(
            id: "lease_1",
            mode: mode,
            subject: "TextEdit demo",
            intent: "type a demo note",
            allowedMethods: allowedMethods,
            allowedApps: allowedApps,
            allowedPathRoots: allowedPathRoots,
            createdFromTranscript: "Open TextEdit and write a demo note.",
            expiresAt: expiresAt,
            revoked: revoked
        )
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RangentAuthorityKernelTests-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    private var observationMethods: [String] {
        [
            "bridge.health",
            "permissions.status",
            "apps.frontmost",
            "apps.listRunning",
            "windows.list",
            "screen.capture",
            "ax.inspect",
            "mac.wait",
            "mac.observe"
        ]
    }

    private var inputMutationMethods: [String] {
        [
            "input.click",
            "input.type",
            "input.hotkey"
        ]
    }

    private var fileMethods: [String] {
        [
            "files.read",
            "files.write",
            "files.list",
            "files.search",
            "verify.fileExists"
        ]
    }

    private var appMutationMethods: [String] {
        [
            "apps.open",
            "apps.activate"
        ]
    }

    private var sudoMethods: [String] {
        [
            "system.permissions.change",
            "files.delete",
            "apps.install"
        ]
    }
}
