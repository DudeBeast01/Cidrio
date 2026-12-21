import Foundation

/// A short memory of recent problems, shown on the Diagnostics page.
public final class DiagnosticLog: @unchecked Sendable {
    public struct Entry: Identifiable, Sendable {
        public let id = UUID()
        public let date: Date
        public let text: String
    }

    public static let shared = DiagnosticLog()

    private let lock = NSLock()
    private var items: [Entry] = []
    private let limit = 100

    public init() {}

    public func add(_ text: String) {
        lock.lock()
        items.append(Entry(date: Date(), text: text))
        if items.count > limit { items.removeFirst(items.count - limit) }
        lock.unlock()
    }

    /// Newest first.
    public var entries: [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return items.reversed()
    }

    public func clear() {
        lock.lock()
        items.removeAll()
        lock.unlock()
    }
}
