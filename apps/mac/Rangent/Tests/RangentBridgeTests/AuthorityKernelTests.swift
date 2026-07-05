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

    func testNormalMutationMethodsRequireLeaseAndAllowScopedNormalLease() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in normalMutationMethods {
            let denial = kernel.decide(method: method, lease: nil, now: now)

            XCTAssertFalse(denial.allowed, method)
            XCTAssertEqual(denial.reason, "mutation requires a lease", method)

            let lease = makeLease(
                mode: .normal,
                allowedMethods: [method],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let allowance = kernel.decide(method: method, lease: lease, now: now)

            XCTAssertTrue(allowance.allowed, method)
            XCTAssertEqual(allowance.reason, "method is inside lease scope", method)
        }
    }

    func testFileMethodsRequireLeaseTargetPathAndAllowedPathRoot() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in fileMethods {
            let noLease = kernel.decide(
                method: method,
                lease: nil,
                targetPath: "/tmp/rangent-demo/note.txt",
                now: now
            )

            XCTAssertFalse(noLease.allowed, method)
            XCTAssertEqual(noLease.reason, "mutation requires a lease", method)

            let lease = makeLease(
                allowedMethods: [method],
                allowedPathRoots: ["/tmp/rangent-demo"],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let missingTarget = kernel.decide(method: method, lease: lease, now: now)

            XCTAssertFalse(missingTarget.allowed, method)
            XCTAssertEqual(missingTarget.reason, "file target is required", method)

            let outsideScope = kernel.decide(
                method: method,
                lease: lease,
                targetPath: "/tmp/other-demo/note.txt",
                now: now
            )

            XCTAssertFalse(outsideScope.allowed, method)
            XCTAssertEqual(outsideScope.reason, "file target is outside lease scope", method)

            let insideScope = kernel.decide(
                method: method,
                lease: lease,
                targetPath: "/tmp/rangent-demo/note.txt",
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

    func testFilePathScopeRequiresPathComponentBoundary() {
        let lease = makeLease(
            allowedMethods: ["files.read"],
            allowedPathRoots: ["/tmp/rangent-demo"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.read",
            lease: lease,
            targetPath: "/tmp/rangent-demo-evil/file.txt",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "file target is outside lease scope")
    }

    func testFilePathScopeAllowsRootItselfAndStandardizedChildPaths() {
        let lease = makeLease(
            allowedMethods: ["verify.fileExists"],
            allowedPathRoots: ["/tmp/rangent-demo/."],
            expiresAt: Date(timeIntervalSince1970: 200)
        )
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        let rootItself = kernel.decide(
            method: "verify.fileExists",
            lease: lease,
            targetPath: "/tmp/rangent-demo",
            now: now
        )
        let childPath = kernel.decide(
            method: "verify.fileExists",
            lease: lease,
            targetPath: "/tmp/rangent-demo/nested/../file.txt",
            now: now
        )

        XCTAssertTrue(rootItself.allowed)
        XCTAssertTrue(childPath.allowed)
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

    private var observationMethods: [String] {
        [
            "bridge.health",
            "permissions.status",
            "apps.frontmost",
            "apps.listRunning",
            "windows.list",
            "screen.capture",
            "ax.inspect"
        ]
    }

    private var normalMutationMethods: [String] {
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
