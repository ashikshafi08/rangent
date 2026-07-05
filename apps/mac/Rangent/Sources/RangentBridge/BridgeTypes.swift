import Foundation

public struct BridgeRequest: Codable, Equatable {
    public let id: String
    public let method: String
    public let leaseId: String?
    public let params: [String: JSONValue]

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case method
        case leaseId
        case params
    }

    public init(id: String, method: String, leaseId: String?, params: [String: JSONValue]) {
        self.id = id
        self.method = method
        self.leaseId = leaseId
        self.params = params
    }

    public init(from decoder: Decoder) throws {
        try rejectUnexpectedKeys(in: decoder, allowedKeys: CodingKeys.allowedKeys)
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.id = try decodeNonEmptyString(from: container, forKey: .id)
        self.method = try decodeNonEmptyString(from: container, forKey: .method)
        self.leaseId = container.contains(.leaseId)
            ? try decodeNonEmptyString(from: container, forKey: .leaseId)
            : nil
        self.params = try container.decode([String: JSONValue].self, forKey: .params)
    }
}

public struct BridgeError: Codable, Equatable {
    public let code: String
    public let message: String
    public let recoverable: Bool

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case code
        case message
        case recoverable
    }

    public init(code: String, message: String, recoverable: Bool) {
        self.code = code
        self.message = message
        self.recoverable = recoverable
    }

    public init(from decoder: Decoder) throws {
        try rejectUnexpectedKeys(in: decoder, allowedKeys: CodingKeys.allowedKeys)
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.code = try decodeNonEmptyString(from: container, forKey: .code)
        self.message = try decodeNonEmptyString(from: container, forKey: .message)
        self.recoverable = try container.decode(Bool.self, forKey: .recoverable)
    }
}

public enum BridgeResponse: Codable, Equatable {
    case success(id: String, result: JSONValue)
    case failure(id: String, error: BridgeError)

    private enum CodingKeys: String, CodingKey, CaseIterable {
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
        let id = try decodeNonEmptyString(from: container, forKey: .id)
        let ok = try container.decode(Bool.self, forKey: .ok)
        if ok {
            try rejectUnexpectedKeys(in: decoder, allowedKeys: ["id", "ok", "result"])
            self = .success(id: id, result: try container.decode(JSONValue.self, forKey: .result))
        } else {
            try rejectUnexpectedKeys(in: decoder, allowedKeys: ["id", "ok", "error"])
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

private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }
}

private extension CaseIterable where Self: CodingKey {
    static var allowedKeys: Set<String> {
        Set(allCases.map(\.stringValue))
    }
}

private func rejectUnexpectedKeys(in decoder: Decoder, allowedKeys: Set<String>) throws {
    let container = try decoder.container(keyedBy: DynamicCodingKey.self)

    for key in container.allKeys where !allowedKeys.contains(key.stringValue) {
        throw DecodingError.dataCorruptedError(
            forKey: key,
            in: container,
            debugDescription: "Unexpected bridge field: \(key.stringValue)"
        )
    }
}

private func decodeNonEmptyString<Key: CodingKey>(
    from container: KeyedDecodingContainer<Key>,
    forKey key: Key
) throws -> String {
    let value = try container.decode(String.self, forKey: key)
    if value.isEmpty {
        throw DecodingError.dataCorruptedError(
            forKey: key,
            in: container,
            debugDescription: "\(key.stringValue) must be a non-empty string"
        )
    }
    return value
}
