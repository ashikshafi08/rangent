import XCTest
@testable import RangentBridge

final class BridgeDispatcherAppTests: XCTestCase {
    func testAppsFrontmostReturnsSuccessShapedJsonWithoutLease() throws {
        let appAdapter = SpyAppAdapter()
        appAdapter.frontmostResult = [
            "name": .string("Terminal"),
            "bundleId": .string("com.apple.Terminal"),
            "pid": .number(123)
        ]
        let dispatcher = BridgeDispatcher(appAdapter: appAdapter)
        let request = BridgeRequest(id: "req_frontmost", method: "apps.frontmost", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        let object = try encodedObject(from: response)
        XCTAssertEqual(object["id"] as? String, "req_frontmost")
        XCTAssertEqual(object["ok"] as? Bool, true)
        let result = object["result"] as? [String: Any]
        XCTAssertEqual(result?["name"] as? String, "Terminal" as String?)
        XCTAssertEqual(result?["bundleId"] as? String, "com.apple.Terminal" as String?)
        XCTAssertEqual(result?["pid"] as? Double, 123 as Double?)
        XCTAssertEqual(appAdapter.frontmostCallCount, 1)
    }

    func testAppsListRunningReturnsSuccessShapedJsonWithoutLease() throws {
        let appAdapter = SpyAppAdapter()
        appAdapter.listRunningResult = .array([
            .object([
                "name": .string("Terminal"),
                "bundleId": .string("com.apple.Terminal"),
                "pid": .number(123),
                "isActive": .bool(true)
            ])
        ])
        let dispatcher = BridgeDispatcher(appAdapter: appAdapter)
        let request = BridgeRequest(id: "req_running", method: "apps.listRunning", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        let object = try encodedObject(from: response)
        XCTAssertEqual(object["id"] as? String, "req_running")
        XCTAssertEqual(object["ok"] as? Bool, true)
        let result = object["result"] as? [[String: Any]]
        XCTAssertEqual(result?.first?["name"] as? String, "Terminal" as String?)
        XCTAssertEqual(result?.first?["bundleId"] as? String, "com.apple.Terminal" as String?)
        XCTAssertEqual(result?.first?["pid"] as? Double, 123 as Double?)
        XCTAssertEqual(result?.first?["isActive"] as? Bool, true as Bool?)
        XCTAssertEqual(appAdapter.listRunningCallCount, 1)
    }

    func testAppsOpenWithoutLeaseIsDeniedBeforeOpening() {
        let appAdapter = SpyAppAdapter()
        let dispatcher = BridgeDispatcher(appAdapter: appAdapter)
        let request = BridgeRequest(
            id: "req_open",
            method: "apps.open",
            leaseId: nil,
            params: ["bundleIdentifier": .string("com.example.App")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_open", error: BridgeError(
            code: "authority_denied",
            message: "mutation requires a lease",
            recoverable: true
        )))
        XCTAssertEqual(appAdapter.openedBundleIdentifiers, [])
    }

    func testAppsActivateWithoutLeaseIsDeniedBeforeActivating() {
        let appAdapter = SpyAppAdapter()
        let dispatcher = BridgeDispatcher(appAdapter: appAdapter)
        let request = BridgeRequest(
            id: "req_activate",
            method: "apps.activate",
            leaseId: nil,
            params: ["bundleIdentifier": .string("com.example.App")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_activate", error: BridgeError(
            code: "authority_denied",
            message: "mutation requires a lease",
            recoverable: true
        )))
        XCTAssertEqual(appAdapter.activatedBundleIdentifiers, [])
    }

    func testAppsOpenWithMissingBundleIdentifierFailsBeforeLeaseResolutionAndOpening() {
        let appAdapter = SpyAppAdapter()
        let leaseResolver = SpyLeaseResolver()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(id: "req_open", method: "apps.open", leaseId: "lease_open", params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_open", error: BridgeError(
            code: "invalid_params",
            message: "bundleIdentifier is required",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(appAdapter.openedBundleIdentifiers, [])
    }

    func testAppsOpenWithEmptyBundleIdentifierFailsBeforeLeaseResolutionAndOpening() {
        let appAdapter = SpyAppAdapter()
        let leaseResolver = SpyLeaseResolver()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_open",
            method: "apps.open",
            leaseId: "lease_open",
            params: ["bundleIdentifier": .string("")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_open", error: BridgeError(
            code: "invalid_params",
            message: "bundleIdentifier is required",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(appAdapter.openedBundleIdentifiers, [])
    }

    func testAppsActivateWithMissingBundleIdentifierFailsBeforeLeaseResolutionAndActivating() {
        let appAdapter = SpyAppAdapter()
        let leaseResolver = SpyLeaseResolver()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(id: "req_activate", method: "apps.activate", leaseId: "lease_activate", params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_activate", error: BridgeError(
            code: "invalid_params",
            message: "bundleIdentifier is required",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(appAdapter.activatedBundleIdentifiers, [])
    }

    func testAppsActivateWithEmptyBundleIdentifierFailsBeforeLeaseResolutionAndActivating() {
        let appAdapter = SpyAppAdapter()
        let leaseResolver = SpyLeaseResolver()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_activate",
            method: "apps.activate",
            leaseId: "lease_activate",
            params: ["bundleIdentifier": .string("")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_activate", error: BridgeError(
            code: "invalid_params",
            message: "bundleIdentifier is required",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(appAdapter.activatedBundleIdentifiers, [])
    }

    func testAppsOpenWithWrongAppLeaseIsDeniedBeforeOpening() {
        let appAdapter = SpyAppAdapter()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_open"
                    ? makeLease(allowedMethods: ["apps.open"], allowedApps: ["com.apple.TextEdit"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_open",
            method: "apps.open",
            leaseId: "lease_open",
            params: ["bundleIdentifier": .string("com.apple.Notes")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_open", error: BridgeError(
            code: "authority_denied",
            message: "app target is outside lease scope",
            recoverable: true
        )))
        XCTAssertEqual(appAdapter.openedBundleIdentifiers, [])
    }

    func testAppsActivateWithWrongAppLeaseIsDeniedBeforeActivating() {
        let appAdapter = SpyAppAdapter()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_activate"
                    ? makeLease(allowedMethods: ["apps.activate"], allowedApps: ["com.apple.TextEdit"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_activate",
            method: "apps.activate",
            leaseId: "lease_activate",
            params: ["bundleIdentifier": .string("com.apple.Notes")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_activate", error: BridgeError(
            code: "authority_denied",
            message: "app target is outside lease scope",
            recoverable: true
        )))
        XCTAssertEqual(appAdapter.activatedBundleIdentifiers, [])
    }

    func testAppsOpenWithEmptyAllowedAppsLeaseIsDeniedBeforeOpening() {
        let appAdapter = SpyAppAdapter()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_open"
                    ? makeLease(allowedMethods: ["apps.open"], allowedApps: [])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_open",
            method: "apps.open",
            leaseId: "lease_open",
            params: ["bundleIdentifier": .string("com.apple.TextEdit")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_open", error: BridgeError(
            code: "authority_denied",
            message: "app target is outside lease scope",
            recoverable: true
        )))
        XCTAssertEqual(appAdapter.openedBundleIdentifiers, [])
    }

    func testAppsActivateWithEmptyAllowedAppsLeaseIsDeniedBeforeActivating() {
        let appAdapter = SpyAppAdapter()
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_activate"
                    ? makeLease(allowedMethods: ["apps.activate"], allowedApps: [])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_activate",
            method: "apps.activate",
            leaseId: "lease_activate",
            params: ["bundleIdentifier": .string("com.apple.TextEdit")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_activate", error: BridgeError(
            code: "authority_denied",
            message: "app target is outside lease scope",
            recoverable: true
        )))
        XCTAssertEqual(appAdapter.activatedBundleIdentifiers, [])
    }

    func testAppsOpenWithScopedLeaseReturnsAdapterResult() {
        let appAdapter = SpyAppAdapter()
        appAdapter.openResults["com.example.App"] = true
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_open"
                    ? makeLease(allowedMethods: ["apps.open"], allowedApps: ["com.example.App"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_open",
            method: "apps.open",
            leaseId: "lease_open",
            params: ["bundleIdentifier": .string("com.example.App")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.success(id: "req_open", result: .object(["opened": .bool(true)])))
        XCTAssertEqual(appAdapter.openedBundleIdentifiers, ["com.example.App"])
    }

    func testAppsOpenAcceptsBundleIdAliasWithScopedLease() {
        let appAdapter = SpyAppAdapter()
        appAdapter.openResults["com.example.App"] = true
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_open"
                    ? makeLease(allowedMethods: ["apps.open"], allowedApps: ["com.example.App"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_open",
            method: "apps.open",
            leaseId: "lease_open",
            params: ["bundleId": .string("com.example.App")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.success(id: "req_open", result: .object(["opened": .bool(true)])))
        XCTAssertEqual(appAdapter.openedBundleIdentifiers, ["com.example.App"])
    }

    func testAppsActivateWithScopedLeaseReturnsAdapterResult() {
        let appAdapter = SpyAppAdapter()
        appAdapter.activateResults["com.example.App"] = true
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_activate"
                    ? makeLease(allowedMethods: ["apps.activate"], allowedApps: ["com.example.App"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_activate",
            method: "apps.activate",
            leaseId: "lease_activate",
            params: ["bundleIdentifier": .string("com.example.App")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.success(id: "req_activate", result: .object(["activated": .bool(true)])))
        XCTAssertEqual(appAdapter.activatedBundleIdentifiers, ["com.example.App"])
    }

    func testAppsActivateAcceptsBundleIdAliasWithScopedLease() {
        let appAdapter = SpyAppAdapter()
        appAdapter.activateResults["com.example.App"] = true
        let dispatcher = BridgeDispatcher(
            appAdapter: appAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_activate"
                    ? makeLease(allowedMethods: ["apps.activate"], allowedApps: ["com.example.App"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_activate",
            method: "apps.activate",
            leaseId: "lease_activate",
            params: ["bundleId": .string("com.example.App")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.success(id: "req_activate", result: .object(["activated": .bool(true)])))
        XCTAssertEqual(appAdapter.activatedBundleIdentifiers, ["com.example.App"])
    }
}

private final class SpyAppAdapter: AppAdapting, @unchecked Sendable {
    var frontmostResult: [String: JSONValue] = [:]
    var listRunningResult: JSONValue = .array([])
    var openResults: [String: Bool] = [:]
    var activateResults: [String: Bool] = [:]
    private(set) var frontmostCallCount = 0
    private(set) var listRunningCallCount = 0
    private(set) var openedBundleIdentifiers: [String] = []
    private(set) var activatedBundleIdentifiers: [String] = []

    func frontmost() -> [String: JSONValue] {
        frontmostCallCount += 1
        return frontmostResult
    }

    func listRunning() -> JSONValue {
        listRunningCallCount += 1
        return listRunningResult
    }

    func open(bundleIdentifier: String) -> Bool {
        openedBundleIdentifiers.append(bundleIdentifier)
        return openResults[bundleIdentifier] ?? false
    }

    func activate(bundleIdentifier: String) -> Bool {
        activatedBundleIdentifiers.append(bundleIdentifier)
        return activateResults[bundleIdentifier] ?? false
    }
}

private final class SpyLeaseResolver: @unchecked Sendable {
    private(set) var requestedIds: [String] = []
    var leases: [String: Lease] = [:]

    func resolve(_ id: String) -> Lease? {
        requestedIds.append(id)
        return leases[id]
    }
}

private func encodedObject(from response: BridgeResponse) throws -> [String: Any] {
    let data = try JSONEncoder().encode(response)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func makeLease(allowedMethods: Set<String>, allowedApps: Set<String>) -> Lease {
    Lease(
        id: "lease_1",
        mode: .normal,
        subject: "App dispatch test",
        intent: "exercise app dispatcher behavior",
        allowedMethods: allowedMethods,
        allowedApps: allowedApps,
        allowedPathRoots: [],
        createdFromTranscript: "Test requested app dispatcher behavior.",
        expiresAt: Date(timeIntervalSince1970: 4_102_444_800),
        revoked: false
    )
}
