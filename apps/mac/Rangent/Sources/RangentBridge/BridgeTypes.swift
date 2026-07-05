import Foundation

public struct BridgeRequest: Codable, Equatable {
    public let id: String
    public let method: String
    public let leaseId: String?
    public let params: [String: JSONValue]
}

public struct BridgeError: Codable, Equatable {
    public let code: String
    public let message: String
    public let recoverable: Bool
}

public enum BridgeResponse: Codable, Equatable {
    case success(id: String, result: JSONValue)
    case failure(id: String, error: BridgeError)

    private enum CodingKeys: String, CodingKey {
        case id
        case ok
        case result
        case error
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .success(id, result):
            try container.encode(id, forKey: .id)
            try container.encode(true, forKey: .ok)
            try container.encode(result, forKey: .result)
        case let .failure(id, error):
            try container.encode(id, forKey: .id)
            try container.encode(false, forKey: .ok)
            try container.encode(error, forKey: .error)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let ok = try container.decode(Bool.self, forKey: .ok)
        if ok {
            self = .success(id: id, result: try container.decode(JSONValue.self, forKey: .result))
        } else {
            self = .failure(id: id, error: try container.decode(BridgeError.self, forKey: .error))
        }
    }
}

public enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            self = .array(try container.decode([JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value):
            try container.encode(value)
        case let .number(value):
            try container.encode(value)
        case let .bool(value):
            try container.encode(value)
        case let .object(value):
            try container.encode(value)
        case let .array(value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }
}
