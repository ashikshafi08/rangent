import XCTest
@testable import RangentBridge

final class BridgeDispatcherObservationTests: XCTestCase {
    func testWindowsListReturnsArrayWithoutLease() throws {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_windows", method: "windows.list", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        let object = try encodedObject(from: response)
        XCTAssertEqual(object["id"] as? String, "req_windows")
        XCTAssertEqual(object["ok"] as? Bool, true)
        XCTAssertNotNil(object["result"] as? [Any])
    }

    func testMacWaitSleepsForRequestedMillisecondsWithoutLease() throws {
        let sleeper = SpySleeper()
        let dispatcher = BridgeDispatcher(waitSleeper: sleeper.sleep)
        let request = BridgeRequest(
            id: "req_wait",
            method: "mac.wait",
            leaseId: nil,
            params: ["ms": .number(250)]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.success(id: "req_wait", result: .object([
            "waitedMs": .number(250)
        ])))
        XCTAssertEqual(sleeper.sleptIntervals, [0.25])
    }

    func testMacWaitWithMissingMsFailsWithoutSleeping() {
        let sleeper = SpySleeper()
        let dispatcher = BridgeDispatcher(waitSleeper: sleeper.sleep)
        let request = BridgeRequest(id: "req_wait", method: "mac.wait", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_wait", error: BridgeError(
            code: "invalid_params",
            message: "ms is required and must be a number in 1...3000",
            recoverable: true
        )))
        XCTAssertEqual(sleeper.sleptIntervals, [])
    }

    func testMacWaitAboveBoundFailsWithoutSleeping() {
        let sleeper = SpySleeper()
        let dispatcher = BridgeDispatcher(waitSleeper: sleeper.sleep)
        let request = BridgeRequest(
            id: "req_wait",
            method: "mac.wait",
            leaseId: nil,
            params: ["ms": .number(60_000)]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_wait", error: BridgeError(
            code: "invalid_params",
            message: "ms is required and must be a number in 1...3000",
            recoverable: true
        )))
        XCTAssertEqual(sleeper.sleptIntervals, [])
    }

    func testMacObserveReturnsCompositeObservationWithoutLease() throws {
        let appAdapter = SpyAppAdapter()
        appAdapter.frontmostResult = [
            "name": .string("TextEdit"),
            "bundleId": .string("com.apple.TextEdit"),
            "pid": .number(42)
        ]
        let dispatcher = BridgeDispatcher(appAdapter: appAdapter)
        let request = BridgeRequest(id: "req_observe", method: "mac.observe", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        let object = try encodedObject(from: response)
        XCTAssertEqual(object["id"] as? String, "req_observe")
        XCTAssertEqual(object["ok"] as? Bool, true)
        let result = try XCTUnwrap(object["result"] as? [String: Any])
        XCTAssertNotNil(result["permissions"] as? [String: Any])
        XCTAssertNotNil(result["windows"] as? [Any])
        XCTAssertNotNil(result["ax"] as? [String: Any])
        let frontmost = try XCTUnwrap(result["frontmost"] as? [String: Any])
        XCTAssertEqual(frontmost["bundleId"] as? String, "com.apple.TextEdit")
        XCTAssertEqual(appAdapter.frontmostCallCount, 1)
    }
}

private final class SpySleeper: @unchecked Sendable {
    private(set) var sleptIntervals: [TimeInterval] = []

    func sleep(_ interval: TimeInterval) {
        sleptIntervals.append(interval)
    }
}

private final class SpyAppAdapter: AppAdapting, @unchecked Sendable {
    var frontmostResult: [String: JSONValue] = [:]
    private(set) var frontmostCallCount = 0

    func frontmost() -> [String: JSONValue] {
        frontmostCallCount += 1
        return frontmostResult
    }

    func listRunning() -> JSONValue {
        .array([])
    }

    func open(bundleIdentifier: String) -> Bool {
        false
    }

    func activate(bundleIdentifier: String) -> Bool {
        false
    }
}

private func encodedObject(from response: BridgeResponse) throws -> [String: Any] {
    let data = try JSONEncoder().encode(response)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}
