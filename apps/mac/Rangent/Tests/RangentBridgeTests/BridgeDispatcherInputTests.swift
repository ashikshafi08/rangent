import XCTest
@testable import RangentBridge

final class BridgeDispatcherInputTests: XCTestCase {
    func testInputClickWithInvalidCoordinatesFailsBeforeLeaseResolutionAndClicking() {
        let inputAdapter = SpyInputAdapter()
        let leaseResolver = SpyInputLeaseResolver()
        let dispatcher = BridgeDispatcher(
            inputAdapter: inputAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_click",
            method: "input.click",
            leaseId: "lease_input",
            params: [
                "x": .number(.infinity),
                "y": .number(24)
            ]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_click", error: BridgeError(
            code: "invalid_params",
            message: "x and y are required finite numbers",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(inputAdapter.clicks, [])
    }

    func testInputTypeWithInvalidTextFailsBeforeLeaseResolutionAndTyping() {
        let inputAdapter = SpyInputAdapter()
        let leaseResolver = SpyInputLeaseResolver()
        let dispatcher = BridgeDispatcher(
            inputAdapter: inputAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_type",
            method: "input.type",
            leaseId: "lease_input",
            params: ["text": .string("")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_type", error: BridgeError(
            code: "invalid_params",
            message: "text is required and must be 1...2000 characters",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(inputAdapter.typedTexts, [])
    }

    func testInputHotkeyWithInvalidKeysFailsBeforeLeaseResolutionAndPressing() {
        let inputAdapter = SpyInputAdapter()
        let leaseResolver = SpyInputLeaseResolver()
        let dispatcher = BridgeDispatcher(
            inputAdapter: inputAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_hotkey",
            method: "input.hotkey",
            leaseId: "lease_input",
            params: ["keys": .array([.string("command"), .string("")])]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_hotkey", error: BridgeError(
            code: "invalid_params",
            message: "keys is required and must contain non-empty strings",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(inputAdapter.hotkeys, [])
    }

    func testInputMutationsWithoutLeaseAreDeniedBeforeAdapterCalls() {
        let inputAdapter = SpyInputAdapter()
        let dispatcher = BridgeDispatcher(inputAdapter: inputAdapter)

        let responses = inputRequests(leaseId: nil).map { dispatcher.handle($0) }

        XCTAssertEqual(responses, [
            BridgeResponse.failure(id: "req_click", error: BridgeError(
                code: "authority_denied",
                message: "mutation requires a lease",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_type", error: BridgeError(
                code: "authority_denied",
                message: "mutation requires a lease",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_hotkey", error: BridgeError(
                code: "authority_denied",
                message: "mutation requires a lease",
                recoverable: true
            ))
        ])
        XCTAssertEqual(inputAdapter.clicks, [])
        XCTAssertEqual(inputAdapter.typedTexts, [])
        XCTAssertEqual(inputAdapter.hotkeys, [])
    }

    func testInputMutationsWithOutOfScopeLeaseAreDeniedBeforeAdapterCalls() {
        let inputAdapter = SpyInputAdapter()
        let dispatcher = BridgeDispatcher(
            inputAdapter: inputAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_input"
                    ? makeInputLease(allowedMethods: ["apps.open"])
                    : nil
            }
        )

        let responses = inputRequests(leaseId: "lease_input").map { dispatcher.handle($0) }

        XCTAssertEqual(responses, [
            BridgeResponse.failure(id: "req_click", error: BridgeError(
                code: "authority_denied",
                message: "method is outside lease scope",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_type", error: BridgeError(
                code: "authority_denied",
                message: "method is outside lease scope",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_hotkey", error: BridgeError(
                code: "authority_denied",
                message: "method is outside lease scope",
                recoverable: true
            ))
        ])
        XCTAssertEqual(inputAdapter.clicks, [])
        XCTAssertEqual(inputAdapter.typedTexts, [])
        XCTAssertEqual(inputAdapter.hotkeys, [])
    }

    func testInputClickWithMatchingLeaseCallsAdapterAndReturnsJsonCompatibleResponse() throws {
        let inputAdapter = SpyInputAdapter()
        let dispatcher = BridgeDispatcher(
            inputAdapter: inputAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_input"
                    ? makeInputLease(allowedMethods: ["input.click"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_click",
            method: "input.click",
            leaseId: "lease_input",
            params: [
                "x": .number(12.5),
                "y": .number(24)
            ]
        )

        let response = dispatcher.handle(request)

        let object = try encodedInputObject(from: response)
        XCTAssertEqual(object["id"] as? String, "req_click")
        XCTAssertEqual(object["ok"] as? Bool, true)
        XCTAssertEqual((object["result"] as? [String: Any])?["clicked"] as? Bool, true)
        XCTAssertEqual(inputAdapter.clicks, [InputClick(x: 12.5, y: 24)])
    }

    func testInputTypeWithMatchingLeaseCallsAdapterAndReturnsJsonCompatibleResponse() throws {
        let inputAdapter = SpyInputAdapter()
        let dispatcher = BridgeDispatcher(
            inputAdapter: inputAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_input"
                    ? makeInputLease(allowedMethods: ["input.type"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_type",
            method: "input.type",
            leaseId: "lease_input",
            params: ["text": .string("hello")]
        )

        let response = dispatcher.handle(request)

        let object = try encodedInputObject(from: response)
        XCTAssertEqual(object["id"] as? String, "req_type")
        XCTAssertEqual(object["ok"] as? Bool, true)
        XCTAssertEqual((object["result"] as? [String: Any])?["typed"] as? Bool, true)
        XCTAssertEqual(inputAdapter.typedTexts, ["hello"])
    }

    func testInputHotkeyWithMatchingLeaseCallsAdapterAndReturnsJsonCompatibleResponse() throws {
        let inputAdapter = SpyInputAdapter()
        let dispatcher = BridgeDispatcher(
            inputAdapter: inputAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_input"
                    ? makeInputLease(allowedMethods: ["input.hotkey"])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_hotkey",
            method: "input.hotkey",
            leaseId: "lease_input",
            params: ["keys": .array([.string("command"), .string("space")])]
        )

        let response = dispatcher.handle(request)

        let object = try encodedInputObject(from: response)
        XCTAssertEqual(object["id"] as? String, "req_hotkey")
        XCTAssertEqual(object["ok"] as? Bool, true)
        XCTAssertEqual((object["result"] as? [String: Any])?["pressed"] as? Bool, true)
        XCTAssertEqual(inputAdapter.hotkeys, [["command", "space"]])
    }

    private func inputRequests(leaseId: String?) -> [BridgeRequest] {
        [
            BridgeRequest(
                id: "req_click",
                method: "input.click",
                leaseId: leaseId,
                params: [
                    "x": .number(12.5),
                    "y": .number(24)
                ]
            ),
            BridgeRequest(
                id: "req_type",
                method: "input.type",
                leaseId: leaseId,
                params: ["text": .string("hello")]
            ),
            BridgeRequest(
                id: "req_hotkey",
                method: "input.hotkey",
                leaseId: leaseId,
                params: ["keys": .array([.string("command"), .string("space")])]
            )
        ]
    }
}

private struct InputClick: Equatable {
    let x: Double
    let y: Double
}

private final class SpyInputAdapter: InputAdapting, @unchecked Sendable {
    private(set) var clicks: [InputClick] = []
    private(set) var typedTexts: [String] = []
    private(set) var hotkeys: [[String]] = []

    func click(x: Double, y: Double) -> Bool {
        clicks.append(InputClick(x: x, y: y))
        return true
    }

    func type(text: String) -> Bool {
        typedTexts.append(text)
        return true
    }

    func hotkey(keys: [String]) -> Bool {
        hotkeys.append(keys)
        return true
    }
}

private final class SpyInputLeaseResolver: @unchecked Sendable {
    private(set) var requestedIds: [String] = []

    func resolve(_ id: String) -> Lease? {
        requestedIds.append(id)
        return makeInputLease(allowedMethods: ["input.click", "input.type", "input.hotkey"])
    }
}

private func encodedInputObject(from response: BridgeResponse) throws -> [String: Any] {
    let data = try JSONEncoder().encode(response)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func makeInputLease(allowedMethods: Set<String>) -> Lease {
    Lease(
        id: "lease_input",
        mode: .normal,
        subject: "Input dispatch test",
        intent: "exercise input dispatcher behavior",
        allowedMethods: allowedMethods,
        allowedApps: [],
        allowedPathRoots: [],
        createdFromTranscript: "Test requested input dispatcher behavior.",
        expiresAt: Date(timeIntervalSince1970: 4_102_444_800),
        revoked: false
    )
}
