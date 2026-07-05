import XCTest
@testable import RangentBridge

final class EnvironmentDevLeaseResolverTests: XCTestCase {
    func testMissingEnvironmentReturnsNilForEveryId() {
        let resolver = makeEnvironmentDevLeaseResolver(environment: [:])

        XCTAssertNil(resolver("dev-smoke"))
        XCTAssertNil(resolver("anything"))
    }

    func testWrongIdReturnsNil() {
        let resolver = makeEnvironmentDevLeaseResolver(environment: [
            "RANGENT_DEV_LEASE_ID": "dev-smoke",
            "RANGENT_DEV_LEASE_ALLOWED_METHODS": "apps.open"
        ])

        XCTAssertNil(resolver("other-lease"))
    }

    func testMatchingIdReturnsNormalLeaseWithScopesAndExpiry() {
        let now = Date(timeIntervalSince1970: 1_783_263_600)
        let resolver = makeEnvironmentDevLeaseResolver(environment: [
            "RANGENT_DEV_LEASE_ID": "dev-smoke",
            "RANGENT_DEV_LEASE_ALLOWED_METHODS": "apps.open, input.type, verify.fileExists",
            "RANGENT_DEV_LEASE_ALLOWED_APPS": "com.apple.TextEdit, com.apple.Terminal",
            "RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS": "/tmp/rangent-demo:/var/tmp/rangent-demo",
            "RANGENT_DEV_LEASE_TTL_SECONDS": "120"
        ], now: { now })

        let lease = resolver("dev-smoke")

        XCTAssertEqual(lease?.id, "dev-smoke")
        XCTAssertEqual(lease?.mode, .normal)
        XCTAssertEqual(lease?.allowedMethods, ["apps.open", "input.type", "verify.fileExists"])
        XCTAssertEqual(lease?.allowedApps, ["com.apple.TextEdit", "com.apple.Terminal"])
        XCTAssertEqual(lease?.allowedPathRoots, ["/tmp/rangent-demo", "/var/tmp/rangent-demo"])
        XCTAssertEqual(lease?.expiresAt, Date(timeInterval: 120, since: now))
        XCTAssertEqual(lease?.revoked, false)
        XCTAssertTrue(lease?.subject.contains("environment dev lease") == true)
        XCTAssertTrue(lease?.intent.contains("environment dev lease") == true)
        XCTAssertTrue(lease?.createdFromTranscript.contains("environment dev lease") == true)
    }

    func testTildePathRootIsExpanded() {
        let resolver = makeEnvironmentDevLeaseResolver(environment: [
            "RANGENT_DEV_LEASE_ID": "dev-smoke",
            "RANGENT_DEV_LEASE_ALLOWED_METHODS": "verify.fileExists",
            "RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS": "~/RangentDemo"
        ])

        let lease = resolver("dev-smoke")

        XCTAssertEqual(lease?.allowedPathRoots, ["\(NSHomeDirectory())/RangentDemo"])
    }

    func testWildcardAppScopeIsParsedAsAllAppsScope() {
        let resolver = makeEnvironmentDevLeaseResolver(environment: [
            "RANGENT_DEV_LEASE_ID": "dev-smoke",
            "RANGENT_DEV_LEASE_ALLOWED_METHODS": "apps.open,input.type",
            "RANGENT_DEV_LEASE_ALLOWED_APPS": " * "
        ])

        let lease = resolver("dev-smoke")

        XCTAssertEqual(lease?.allowedApps, ["*"])
    }

    func testInvalidZeroAndNegativeTtlFallBackToDefault() {
        let now = Date(timeIntervalSince1970: 1_783_263_600)

        for ttl in ["not-a-number", "0", "-30"] {
            let resolver = makeEnvironmentDevLeaseResolver(environment: [
                "RANGENT_DEV_LEASE_ID": "dev-smoke",
                "RANGENT_DEV_LEASE_ALLOWED_METHODS": "apps.open",
                "RANGENT_DEV_LEASE_TTL_SECONDS": ttl
            ], now: { now })

            XCTAssertEqual(
                resolver("dev-smoke")?.expiresAt,
                Date(timeInterval: 3_600, since: now),
                ttl
            )
        }
    }

    func testRepeatedResolutionKeepsFixedExpiryAndAuthorityDeniesAfterExpiry() throws {
        let start = Date(timeIntervalSince1970: 1_783_263_600)
        let clock = AdvancingClock(now: start)
        let resolver = makeEnvironmentDevLeaseResolver(environment: [
            "RANGENT_DEV_LEASE_ID": "dev-smoke",
            "RANGENT_DEV_LEASE_ALLOWED_METHODS": "verify.fileExists",
            "RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS": "/tmp/rangent-demo",
            "RANGENT_DEV_LEASE_TTL_SECONDS": "30"
        ], now: clock.current)

        let firstLease = try XCTUnwrap(resolver("dev-smoke"))
        clock.now = Date(timeInterval: 120, since: start)
        let secondLease = try XCTUnwrap(resolver("dev-smoke"))

        XCTAssertEqual(firstLease.expiresAt, Date(timeInterval: 30, since: start))
        XCTAssertEqual(secondLease.expiresAt, firstLease.expiresAt)

        let decision = AuthorityKernel().decide(
            method: "verify.fileExists",
            lease: secondLease,
            targetPath: "/tmp/rangent-demo/file.txt",
            now: clock.current()
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "lease is expired")
    }
}

private final class AdvancingClock: @unchecked Sendable {
    var now: Date

    init(now: Date) {
        self.now = now
    }

    func current() -> Date {
        now
    }
}
