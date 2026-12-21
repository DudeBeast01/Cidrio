import Foundation
#if canImport(Network)
import Network
#endif

// Asking Cider for an access token. Cidrio sends one request to Cider; Cider
// shows an Allow / Deny dialog on the computer and answers when someone picks.
// That answer is the token Cidrio keeps in the Keychain.
//
// The request and its answers follow what Remote for Cider (a separate Android
// app, https://github.com/jefer30039/remote-for-cider) documents for Cider's
// `/api/v2/auth/request`. This is written independently from that description
// and has not been run against a real Cider yet; see Docs/PROTOCOL.md.

/// What an app can ask Cider's permission to do.
public enum PairingScope: String, CaseIterable, Sendable {
    case playback, queue, library, audio, account

    /// What Cidrio uses. `audio` is for the crossfade, Automix and Atmos switches.
    public static let cidrio: [PairingScope] = [.playback, .queue, .library, .audio, .account]
}

public enum PairingResult: Equatable, Sendable {
    case approved(token: String, scopes: [String])
    /// Someone chose Deny on the computer.
    case denied
    /// Nobody answered the dialog in time.
    case timedOut
    /// Cider is already showing a dialog, or wants the app to wait first.
    case tryLater(retryAfter: Int?)
    case failed(String)
}

// MARK: - The request

public enum PairingRequest {
    public static let path = "/api/v2/auth/request"

    public static func body(appName: String, scopes: [PairingScope]) -> Data {
        let object: [String: Any] = ["app_name": appName, "scopes": scopes.map(\.rawValue)]
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    /// The whole HTTP request, ready to write to a socket.
    public static func http(host: String, port: Int, appName: String, scopes: [PairingScope]) -> Data {
        let body = body(appName: appName, scopes: scopes)
        var head = "POST \(path) HTTP/1.1\r\n"
        head += "Host: \(host):\(port)\r\n"
        head += "Content-Type: application/json\r\n"
        head += "Accept: application/json\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "\r\n"
        return Data(head.utf8) + body
    }
}

// MARK: - Reading the answer

public struct RawHTTPResponse: Equatable, Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, headers: [String: String], body: Data) {
        self.status = status
        self.headers = headers
        self.body = body
    }
}

/// Reads an HTTP/1.1 response from bytes that may still be arriving.
public enum HTTPResponseParser {
    /// The finished response, or nil while more bytes are needed. Once the
    /// connection has closed, whatever body there is counts as complete.
    public static func parse(_ data: Data, connectionClosed: Bool = false) -> RawHTTPResponse? {
        let separator = Data("\r\n\r\n".utf8)
        guard let split = data.range(of: separator) else { return nil }

        let head = String(decoding: data[data.startIndex ..< split.lowerBound], as: UTF8.self)
        var lines = head.components(separatedBy: "\r\n")
        let statusLine = lines.removeFirst()
        let parts = statusLine.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2, parts[0].hasPrefix("HTTP/"), let status = Int(parts[1]) else { return nil }

        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }

        // Copied so indices start at zero.
        let rest = Data(data[split.upperBound...])
        func response(_ body: Data) -> RawHTTPResponse {
            RawHTTPResponse(status: status, headers: headers, body: body)
        }

        if status < 200 { return nil }
        if status == 204 || status == 304 { return response(Data()) }

        if let length = headers["content-length"].flatMap({ Int($0) }) {
            if rest.count >= length { return response(Data(rest.prefix(length))) }
            return connectionClosed ? response(rest) : nil
        }
        if headers["transfer-encoding"]?.lowercased().contains("chunked") == true {
            if let body = decodeChunked(rest) { return response(body) }
            return connectionClosed ? response(rest) : nil
        }
        return connectionClosed ? response(rest) : nil
    }

    /// The joined chunks, or nil if the last (empty) chunk hasn't arrived.
    static func decodeChunked(_ data: Data) -> Data? {
        let lineEnd = Data("\r\n".utf8)
        var output = Data()
        var index = data.startIndex
        while true {
            guard let end = data.range(of: lineEnd, in: index ..< data.endIndex) else { return nil }
            let sizeLine = String(decoding: data[index ..< end.lowerBound], as: UTF8.self)
            let sizeText = sizeLine.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            guard let size = Int(sizeText, radix: 16) else { return nil }
            if size == 0 { return output }
            let start = end.upperBound
            let stop = start + size
            guard stop + 2 <= data.endIndex else { return nil }
            output.append(data[start ..< stop])
            index = stop + 2
        }
    }
}

/// Turns Cider's answer into something the app can act on.
public enum PairingInterpreter {
    public static func interpret(_ response: RawHTTPResponse) -> PairingResult {
        let json = try? JSONSerialization.jsonObject(with: response.body)

        if (200 ..< 300).contains(response.status) {
            if let grant = grant(in: json) {
                return .approved(token: grant.token, scopes: grant.scopes)
            }
            return .failed("Cider approved the request but did not send an access token.")
        }

        let code = errorCode(in: json)
        if code == "AUTH_REQUEST_DENIED" { return .denied }
        if code == "AUTH_REQUEST_TIMEOUT" { return .timedOut }
        if response.status == 409 || response.status == 429 {
            return .tryLater(retryAfter: response.headers["retry-after"].flatMap { Int($0) })
        }
        if let code { return .failed("Cider answered \(code).") }
        return .failed("Cider answered with status \(response.status).")
    }

    private static func grant(in json: Any?) -> (token: String, scopes: [String])? {
        guard let object = json as? [String: Any] else { return nil }
        let payload = (object["data"] as? [String: Any]) ?? object
        guard let token = payload["token"] as? String, !token.isEmpty else { return nil }
        return (token, payload["scopes"] as? [String] ?? [])
    }

    private static func errorCode(in json: Any?, depth: Int = 0) -> String? {
        guard depth < 3, let object = json as? [String: Any] else { return nil }
        if let code = object["code"] as? String { return code }
        if let error = object["error"] as? String { return error }
        for value in object.values {
            if let found = errorCode(in: value, depth: depth + 1) { return found }
        }
        return nil
    }
}

// MARK: - Sending it

#if canImport(Network)
public enum CiderPairing {
    /// How long Cider keeps the dialog open before it gives up (two minutes),
    /// plus a margin.
    public static let timeout: TimeInterval = 150

    /// Asks the Cider at `host:port` for a token and waits for someone to
    /// answer the dialog on the computer. Cancelling the task stops waiting.
    public static func request(
        host: String,
        port: Int,
        appName: String = "Cidrio Remote",
        scopes: [PairingScope] = PairingScope.cidrio
    ) async -> PairingResult {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)), port > 0 else {
            return .failed("That port number isn't valid.")
        }
        let bytes = PairingRequest.http(host: host, port: port, appName: appName, scopes: scopes)
        let exchange = RawHTTPExchange(host: NWEndpoint.Host(host), port: nwPort)
        do {
            let response = try await exchange.run(request: bytes, timeout: timeout)
            return PairingInterpreter.interpret(response)
        } catch is CancellationError {
            return .failed("Cancelled.")
        } catch let error as ExchangeError {
            return .failed(error.message)
        } catch {
            return .failed("Couldn't reach Cider. \(error.localizedDescription)")
        }
    }
}

enum ExchangeError: Error {
    case closed
    case timedOut

    var message: String {
        switch self {
        case .closed: return "Cider closed the connection without answering."
        case .timedOut: return "Cider didn't answer in time."
        }
    }
}

/// One HTTP request over a plain TCP connection, held open while the person
/// decides. Cider drops a connection that sits idle for 30 seconds, even with
/// the dialog still on screen, so an empty line is sent every 10 seconds.
/// HTTP allows blank lines before a request and Cider ignores them.
final class RawHTTPExchange: @unchecked Sendable {
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "cidrio.pairing")
    private var buffer = Data()
    private var continuation: CheckedContinuation<RawHTTPResponse, Error>?
    private var keepAlive: DispatchSourceTimer?
    private var finished = false

    init(host: NWEndpoint.Host, port: NWEndpoint.Port) {
        connection = NWConnection(host: host, port: port, using: .tcp)
    }

    func run(request: Data, timeout: TimeInterval) async throws -> RawHTTPResponse {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async { self.start(continuation, request: request, timeout: timeout) }
            }
        } onCancel: {
            queue.async { self.finish(.failure(CancellationError())) }
        }
    }

    // Everything below runs on `queue`.

    private func start(_ continuation: CheckedContinuation<RawHTTPResponse, Error>, request: Data, timeout: TimeInterval) {
        if finished {
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        connection.stateUpdateHandler = { [weak self] state in
            self?.stateChanged(state, request: request)
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
            self?.finish(.failure(ExchangeError.timedOut))
        }
    }

    private func stateChanged(_ state: NWConnection.State, request: Data) {
        switch state {
        case .ready:
            connection.send(content: request, completion: .contentProcessed { [weak self] error in
                if let error { self?.finish(.failure(error)) }
            })
            startKeepAlive()
            receive()
        case .failed(let error), .waiting(let error):
            // Waiting is what a refused Local Network permission looks like.
            finish(.failure(error))
        default:
            break
        }
    }

    private func startKeepAlive() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 10, repeating: 10)
        timer.setEventHandler { [weak self] in
            self?.connection.send(content: Data("\r\n".utf8), completion: .contentProcessed { _ in })
        }
        keepAlive = timer
        timer.resume()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data { self.buffer.append(data) }
            if let response = HTTPResponseParser.parse(self.buffer) {
                self.finish(.success(response))
            } else if let error {
                self.finish(.failure(error))
            } else if isComplete {
                if let response = HTTPResponseParser.parse(self.buffer, connectionClosed: true) {
                    self.finish(.success(response))
                } else {
                    self.finish(.failure(ExchangeError.closed))
                }
            } else {
                self.receive()
            }
        }
    }

    private func finish(_ result: Result<RawHTTPResponse, Error>) {
        guard !finished else { return }
        finished = true
        keepAlive?.cancel()
        keepAlive = nil
        connection.cancel()
        continuation?.resume(with: result)
        continuation = nil
    }
}
#endif
