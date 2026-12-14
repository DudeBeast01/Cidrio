import Foundation

// Cider and the Apple Music API are not strict about types (an id can be a
// string or a number, a flag can be 0/1 or true/false). These helpers let the
// models decode what they can and skip what they can't, instead of failing a
// whole response because one field has an unexpected shape.

extension KeyedDecodingContainer {
    func lenient<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        try? decodeIfPresent(type, forKey: key)
    }

    func lenientString(_ key: Key) -> String? {
        if let s = try? decodeIfPresent(String.self, forKey: key) { return s }
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return String(i) }
        return nil
    }

    func lenientInt(_ key: Key) -> Int? {
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return i }
        if let d = try? decodeIfPresent(Double.self, forKey: key), let i = Int(finite: d) { return i }
        if let s = try? decodeIfPresent(String.self, forKey: key) { return Int(s) }
        return nil
    }

    func lenientDouble(_ key: Key) -> Double? {
        if let d = try? decodeIfPresent(Double.self, forKey: key) { return d }
        if let s = try? decodeIfPresent(String.self, forKey: key) { return Double(s) }
        return nil
    }

    func lenientBool(_ key: Key) -> Bool? {
        if let b = try? decodeIfPresent(Bool.self, forKey: key) { return b }
        if let i = try? decodeIfPresent(Int.self, forKey: key) { return i != 0 }
        if let s = try? decodeIfPresent(String.self, forKey: key) {
            switch s.lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        }
        return nil
    }
}

/// Decodes `T` if possible and yields nil otherwise, so one bad element doesn't
/// sink the array it lives in.
struct Lossy<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

enum JSONValue {
    /// Pulls a number out of anything JSONSerialization may hand back.
    static func double(_ any: Any?) -> Double? {
        switch any {
        case let d as Double: return d
        case let i as Int: return Double(i)
        case let n as NSNumber: return n.doubleValue
        case let s as String: return Double(s)
        default: return nil
        }
    }

    static func int(_ any: Any?) -> Int? {
        guard let d = double(any) else { return nil }
        return Int(finite: d)
    }

    /// First number found in a JSON document: either the document itself, or
    /// the first of `keys` present at the top level, or any numeric value
    /// other than a status code.
    static func firstNumber(in data: Data, preferredKeys: [String]) -> Double? {
        guard let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return nil
        }
        if let n = double(object), !(object is String) { return n }
        guard let dict = object as? [String: Any] else { return nil }
        for key in preferredKeys {
            if let n = double(dict[key]) { return n }
        }
        for (key, value) in dict where key != "status" {
            if let n = double(value) { return n }
        }
        return nil
    }
}

extension Int {
    /// Nil for NaN, infinity and numbers too large for an `Int`, where `Int(_:)` would trap.
    init?(finite value: Double) {
        guard value.isFinite, abs(value) < 9.0e18 else { return nil }
        self = Int(value)
    }
}
