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

    func testEncodesPlainJsonResponse() throws {
        let response = BridgeResponse.success(id: "req_1", result: .object(["status": .string("ok")]))
        let data = try JSONEncoder().encode(response)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(object["id"] as? String, "req_1")
        XCTAssertEqual(object["ok"] as? Bool, true)
        XCTAssertEqual((object["result"] as? [String: Any])?["status"] as? String, "ok")
    }
}
