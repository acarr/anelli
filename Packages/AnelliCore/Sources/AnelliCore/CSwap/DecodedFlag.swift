import Foundation

@propertyWrapper
public struct FalseIfMissing: Decodable, Sendable, Equatable {
    public var wrappedValue: Bool

    public init(wrappedValue: Bool) {
        self.wrappedValue = wrappedValue
    }

    public init(from decoder: any Decoder) throws {
        wrappedValue = try decoder.singleValueContainer().decode(Bool.self)
    }
}

@propertyWrapper
public struct TrueIfMissing: Decodable, Sendable, Equatable {
    public var wrappedValue: Bool

    public init(wrappedValue: Bool) {
        self.wrappedValue = wrappedValue
    }

    public init(from decoder: any Decoder) throws {
        wrappedValue = try decoder.singleValueContainer().decode(Bool.self)
    }
}

extension KeyedDecodingContainer {
    public func decode(_ type: FalseIfMissing.Type, forKey key: Key) throws -> FalseIfMissing {
        try decodeIfPresent(type, forKey: key) ?? FalseIfMissing(wrappedValue: false)
    }

    public func decode(_ type: TrueIfMissing.Type, forKey key: Key) throws -> TrueIfMissing {
        try decodeIfPresent(type, forKey: key) ?? TrueIfMissing(wrappedValue: true)
    }
}
