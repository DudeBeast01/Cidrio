import Foundation

/// Saved copies of Apple Music API answers, in memory and on disk, so a page
/// opened before (even in an earlier session) can show at once while a fresh
/// copy loads behind it.
public final class ResponseCache: @unchecked Sendable {
    public struct Entry: Sendable {
        public var data: Data
        public var date: Date
    }

    /// The app's shared cache, in the system Caches folder.
    public static let shared = ResponseCache(directory:
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("CidrioAPI", isDirectory: true))

    private let directory: URL?
    private let lock = NSLock()
    private var memory: [String: Entry] = [:]
    private let writer = DispatchQueue(label: "cidrio.response-cache", qos: .utility)

    public init(directory: URL?) {
        self.directory = directory
        if let directory {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }

    public func entry(for key: String) -> Entry? {
        lock.lock()
        let hit = memory[key]
        lock.unlock()
        if let hit { return hit }
        guard let url = fileURL(for: key), let data = try? Data(contentsOf: url) else { return nil }
        var date = Date.distantPast
        if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
           let modified = attributes[.modificationDate] as? Date {
            date = modified
        }
        let entry = Entry(data: data, date: date)
        lock.lock()
        memory[key] = entry
        lock.unlock()
        return entry
    }

    public func store(_ data: Data, for key: String) {
        lock.lock()
        memory[key] = Entry(data: data, date: Date())
        lock.unlock()
        guard let url = fileURL(for: key) else { return }
        writer.async { try? data.write(to: url, options: .atomic) }
    }

    /// Forgets everything saved.
    public func clear() {
        lock.lock()
        memory.removeAll()
        lock.unlock()
        guard let directory else { return }
        writer.async {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for file in files { try? FileManager.default.removeItem(at: file) }
        }
    }

    private func fileURL(for key: String) -> URL? {
        guard let directory else { return nil }
        // FNV-1a, so the name is stable between launches.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return directory.appendingPathComponent(String(hash, radix: 16) + "-\(key.utf8.count)")
    }
}
