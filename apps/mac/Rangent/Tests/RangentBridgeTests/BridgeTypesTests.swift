import XCTest
@testable import RangentBridge

final class BridgeTypesTests: XCTestCase {
    func testDecodesBridgeRequest() throws {
        let data = """
        {"id":"req_1","method":"apps.frontmost","params":{}}
        """.data(using: .utf8)!

        let request = try JSONDecoder().decode(BridgeRequest.self, from: data)

        XCTAssertEqual(request.id, "req_1")
        XCTAssertEqual(request.method, "apps.frontmost")
    }

    func testRejectsInvalidBridgeRequestWireShapes() {
        assertRequestDecodeThrows(#"{"id":"","method":"apps.frontmost","params":{}}"#)
        assertRequestDecodeThrows(#"{"id":"req_1","method":"","params":{}}"#)
        assertRequestDecodeThrows(#"{"id":"req_1","method":"apps.frontmost","leaseId":"","params":{}}"#)
        assertRequestDecodeThrows(#"{"id":"req_1","method":"apps.frontmost"}"#)
        assertRequestDecodeThrows(#"{"id":"req_1","method":"apps.frontmost","params":[]}"#)
        assertRequestDecodeThrows(#"{"id":"req_1","method":"apps.frontmost","params":{},"extra":true}"#)
    }

    func testEncodesPlainJsonResponse() throws {
        let response = BridgeResponse.success(id: "req_1", result: .object(["status": .string("ok")]))
        let data = try JSONEncoder().encode(response)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(object["id"] as? String, "req_1")
        XCTAssertEqual(object["ok"] as? Bool, true)
        XCTAssertEqual((object["result"] as? [String: Any])?["status"] as? String, "ok")
    }

    func testRejectsInvalidBridgeResponseWireShapes() {
        assertResponseDecodeThrows(#"{"id":"","ok":true,"result":{}}"#)
        assertResponseDecodeThrows(#"{"id":"req_1","ok":true,"result":{},"extra":true}"#)
        assertResponseDecodeThrows(#"{"id":"req_1","ok":true,"result":{},"error":{"code":"x","message":"x","recoverable":false}}"#)
        assertResponseDecodeThrows(#"{"id":"req_1","ok":false,"error":{"code":"","message":"x","recoverable":false}}"#)
        assertResponseDecodeThrows(#"{"id":"req_1","ok":false,"error":{"code":"x","message":"","recoverable":false}}"#)
        assertResponseDecodeThrows(#"{"id":"req_1","ok":false,"error":{"code":"x","message":"x","recoverable":false,"extra":true}}"#)
        assertResponseDecodeThrows(#"{"id":"req_1","ok":false,"error":{"code":"x","message":"x","recoverable":false},"result":{}}"#)
    }

    private func assertRequestDecodeThrows(_ json: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(
            try JSONDecoder().decode(BridgeRequest.self, from: json.data(using: .utf8)!),
            file: file,
            line: line
        )
    }

    private func assertResponseDecodeThrows(_ json: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(
            try JSONDecoder().decode(BridgeResponse.self, from: json.data(using: .utf8)!),
            file: file,
            line: line
        )
    }
}

final class BridgeDispatcherTests: XCTestCase {
    func testHealthDispatch() {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_1", method: "bridge.health", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, .success(id: "req_1", result: .object([
            "status": .string("ok"),
            "version": .string("0.1.0")
        ])))
    }

    func testPermissionsStatusDispatchReturnsBooleanFieldsWithoutLease() {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_permissions", method: "permissions.status", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        guard case let .success(id, .object(result)) = response else {
            XCTFail("Expected permissions.status to succeed")
            return
        }

        XCTAssertEqual(id, "req_permissions")
        if case .bool? = result["accessibilityTrusted"] {
        } else {
            XCTFail("Expected accessibilityTrusted boolean")
        }
        if case .bool? = result["screenRecordingGranted"] {
        } else {
            XCTFail("Expected screenRecordingGranted boolean")
        }
    }

    func testAccessibilityInspectDispatchReturnsJsonCompatibleObservationWithoutLease() {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_ax", method: "ax.inspect", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        guard case let .success(id, .object(result)) = response else {
            XCTFail("Expected ax.inspect to succeed")
            return
        }

        XCTAssertEqual(id, "req_ax")
        if case .bool? = result["trusted"] {
        } else {
            XCTFail("Expected trusted boolean")
        }
    }

    func testScreenCaptureDispatchReturnsStatusObservationWithoutLease() {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_screen", method: "screen.capture", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        guard case let .success(id, .object(result)) = response else {
            XCTFail("Expected screen.capture to succeed")
            return
        }

        XCTAssertEqual(id, "req_screen")
        if case .bool? = result["screenRecordingGranted"] {
        } else {
            XCTFail("Expected screenRecordingGranted boolean")
        }
        if case .number? = result["mainDisplayId"] {
        } else {
            XCTFail("Expected mainDisplayId number")
        }
    }

    func testUnknownMethod() {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_2", method: "demo.nope", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, .failure(id: "req_2", error: BridgeError(
            code: "unknown_method",
            message: "Unknown bridge method: demo.nope",
            recoverable: false
        )))
    }
}
