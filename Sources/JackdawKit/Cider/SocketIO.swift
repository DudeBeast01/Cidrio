import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// A small Socket.IO client, just enough to listen to Cider's live playback
// events. It speaks the WebSocket transport directly:
//
//   server -> 0{"sid":…,"pingInterval":25000,"pingTimeout":20000}   (Engine.IO open)
//   client -> 40                                                    (connect to "/")
//   server -> 40{"sid":…}                                           (connected)
//   server -> 42["API:Playback",{…}]                                (event)
//   server -> 2   client -> 3                                       (ping / pong)
//
// Engine.IO v3 servers differ only in that the *client* sends the pings.

public enum SocketIOPacket: Equatable, Sendable {
    case open(sid: String?, pingInterval: Double?, pingTimeout: Double?)
    case close
    case ping
    case pong
    case noop
    case connected(sid: String?)
    case disconnected
    case event(name: String, args: [Data])
    case ack
    case connectError(String)
    case binary
    case unknown
}

public enum SocketIOCodec {
    public static let pingFrame = "2"
    public static let pongFrame = "3"

    /// Decodes one WebSocket text frame.
    public static func decode(_ text: String) -> SocketIOPacket {
        guard let first = text.first else { return .unknown }
        let body = String(text.dropFirst())
        switch first {
        case "0": return decodeOpen(body)
        case "1": return .close
        case "2": return .ping
        case "3": return .pong
        case "4": return decodeMessage(body)
        case "6": return .noop
        default: return .unknown
        }
    }

    /// The frame that joins the default namespace.
    public static func connectFrame(auth: [String: Any]? = nil) -> String {
        guard
            let auth,
            JSONSerialization.isValidJSONObject(auth),
            let data = try? JSONSerialization.data(withJSONObject: auth),
            let json = String(data: data, encoding: .utf8)
        else { return "40" }
        return "40" + json
    }

    public static func eventFrame(name: String, args: [Any] = []) -> String? {
        var array: [Any] = [name]
        array.append(contentsOf: args)
        guard
            JSONSerialization.isValidJSONObject(array),
            let data = try? JSONSerialization.data(withJSONObject: array),
            let json = String(data: data, encoding: .utf8)
        else { return nil }
        return "42" + json
    }

    // MARK: - Decoding details

    private static func decodeOpen(_ body: String) -> SocketIOPacket {
        let object = jsonObject(body) as? [String: Any]
        return .open(
            sid: object?["sid"] as? String,
            pingInterval: JSONValue.double(object?["pingInterval"]),
            pingTimeout: JSONValue.double(object?["pingTimeout"])
        )
    }

    private static func decodeMessage(_ body: String) -> SocketIOPacket {
        guard let typeCharacter = body.first, let type = typeCharacter.wholeNumberValue else {
            return .unknown
        }
        // Binary packets (5, 6) aren't used by Cider.
        if type == 5 || type == 6 { return .binary }

        var rest = Substring(body.dropFirst())

        // Optional namespace: "/name," (or just "/name" with nothing after it).
        if rest.first == "/" {
            if let comma = rest.firstIndex(of: ",") {
                rest = rest[rest.index(after: comma)...]
            } else {
                rest = ""
            }
        }

        // Optional acknowledgement id on events and acks.
        if type == 2 || type == 3 {
            let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
            rest = rest.dropFirst(digits.count)
        }

        let payload = String(rest)
        switch type {
        case 0:
            let object = jsonObject(payload) as? [String: Any]
            return .connected(sid: object?["sid"] as? String)
        case 1:
            return .disconnected
        case 2:
            return decodeEvent(payload)
        case 3:
            return .ack
        case 4:
            let object = jsonObject(payload) as? [String: Any]
            return .connectError((object?["message"] as? String) ?? "Cider refused the connection.")
        default:
            return .unknown
        }
    }

    private static func decodeEvent(_ payload: String) -> SocketIOPacket {
        guard
            let array = jsonObject(payload) as? [Any],
            let name = array.first as? String
        else { return .unknown }
        let args: [Data] = array.dropFirst().compactMap { argument in
            try? JSONSerialization.data(withJSONObject: argument, options: [.fragmentsAllowed])
        }
        return .event(name: name, args: args)
    }

    private static func jsonObject(_ text: String) -> Any? {
        guard !text.isEmpty, let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }
}

/// A live Socket.IO connection. Consume `updates` to receive state changes and
/// events; the stream finishes when the connection ends, so create a fresh
/// client for every connection attempt.
public actor SocketIOClient {
    public enum State: Equatable, Sendable {
        case connecting
        case connected
        case disconnected
    }

    public enum Update: Sendable {
        case state(State, String?)
        case event(name: String, args: [Data])
    }

    public nonisolated let updates: AsyncStream<Update>

    private let continuation: AsyncStream<Update>.Continuation
    private let endpoint: CiderEndpoint
    private let eio: Int
    private let session: URLSession

    private var task: URLSessionWebSocketTask?
    private var receiver: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var pingInterval: TimeInterval = 25
    private var pingTimeout: TimeInterval = 20
    private var lastActivity = Date()
    private var connectStarted = Date()
    private var state: State = .disconnected
    private var finished = false

    public init(endpoint: CiderEndpoint, eio: Int = 4) {
        self.endpoint = endpoint
        self.eio = eio
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 10
        self.session = URLSession(configuration: configuration)
        let (stream, continuation) = AsyncStream.makeStream(of: Update.self)
        self.updates = stream
        self.continuation = continuation
    }

    public func connect() {
        guard task == nil, !finished else { return }
        guard let url = endpoint.socketURL(eio: eio) else {
            finish("That address isn't valid.")
            return
        }
        setState(.connecting, nil)
        let socket = session.webSocketTask(with: url)
        task = socket
        connectStarted = Date()
        lastActivity = Date()
        socket.resume()
        receiver = Task { [weak self] in
            await self?.receiveLoop(socket)
        }
        watchdog = Task { [weak self] in
            await self?.watch()
        }
    }

    public func disconnect() {
        finish(nil)
    }

    // MARK: - Internals

    private func receiveLoop(_ socket: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            do {
                let message = try await socket.receive()
                switch message {
                case .string(let text):
                    handle(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) { handle(text) }
                @unknown default:
                    break
                }
            } catch {
                finish(error.localizedDescription)
                return
            }
        }
    }

    private func handle(_ text: String) {
        lastActivity = Date()
        switch SocketIOCodec.decode(text) {
        case .open(_, let interval, let timeout):
            if let interval { pingInterval = interval / 1000 }
            if let timeout { pingTimeout = timeout / 1000 }
            if eio >= 4 {
                send(SocketIOCodec.connectFrame())
            } else {
                startHeartbeat()
            }
        case .ping:
            send(SocketIOCodec.pongFrame)
        case .connected:
            setState(.connected, nil)
        case .event(let name, let args):
            continuation.yield(.event(name: name, args: args))
        case .connectError(let message):
            finish(message)
        case .close, .disconnected:
            finish("Cider closed the connection.")
        case .pong, .noop, .ack, .binary, .unknown:
            break
        }
    }

    private func send(_ text: String) {
        task?.send(.string(text)) { [weak self] error in
            guard error != nil else { return }
            Task { await self?.finish("Lost the connection to Cider.") }
        }
    }

    /// Engine.IO v3 has the client ping the server.
    private func startHeartbeat() {
        heartbeat?.cancel()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = await self?.pingInterval else { return }
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                await self?.send(SocketIOCodec.pingFrame)
            }
        }
    }

    /// Gives up on handshakes that never complete and on connections that go
    /// silent (a sleeping laptop doesn't close its sockets politely).
    private func watch() async {
        while !Task.isCancelled && !finished {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            switch state {
            case .connecting:
                if Date().timeIntervalSince(connectStarted) > 8 {
                    finish("Timed out connecting to Cider.")
                }
            case .connected:
                if Date().timeIntervalSince(lastActivity) > pingInterval + pingTimeout + 5 {
                    finish("The connection to Cider went quiet.")
                }
            case .disconnected:
                break
            }
        }
    }

    private func setState(_ newState: State, _ message: String?) {
        state = newState
        continuation.yield(.state(newState, message))
    }

    private func finish(_ message: String?) {
        guard !finished else { return }
        finished = true
        receiver?.cancel()
        heartbeat?.cancel()
        watchdog?.cancel()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        state = .disconnected
        continuation.yield(.state(.disconnected, message))
        continuation.finish()
        session.invalidateAndCancel()
    }
}
