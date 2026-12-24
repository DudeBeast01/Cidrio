import Foundation

/// Finds where a song really sits in Cider's queue.
public enum QueueIndex {
    /// The place of `id` closest to `hint` (a song can be queued twice), or
    /// `hint` itself when the id isn't known.
    static func find(_ id: String?, in ids: [String], near hint: Int) -> Int {
        guard let id, !id.isEmpty else { return hint }
        let places = ids.indices.filter { ids[$0] == id }
        return places.min { abs($0 - hint) < abs($1 - hint) } ?? hint
    }

    /// V1 answers with the list itself, sometimes wrapped in an object.
    static func v1IDs(_ data: Data) -> [String] {
        let object = try? JSONSerialization.jsonObject(with: data)
        var array = object as? [Any]
        if array == nil, let dict = object as? [String: Any] {
            array = ["queue", "items", "data"].lazy.compactMap { dict[$0] as? [Any] }.first
        }
        return (array ?? []).map { id(of: $0) }
    }

    /// V2 answers with `data.items[].track`.
    static func v2IDs(_ data: Data) -> [String] {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let rows = (root?["data"] as? [String: Any])?["items"] as? [[String: Any]] ?? []
        return rows.map { id(of: $0["track"]) }
    }

    private static func id(of entry: Any?) -> String {
        guard let entry = entry as? [String: Any] else { return "" }
        if let id = entry["id"] as? String { return id }
        return (entry["id"] as? NSNumber)?.stringValue ?? ""
    }
}
