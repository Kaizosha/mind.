import Foundation

/// One event of a server-sent event stream.
struct ServerEvent: Sendable, Equatable {
    /// "message" when the stream did not name it.
    var name: String
    var data: String
}

/// Reads a server-sent event stream a line at a time.
struct ServerEventParser {
    private var name = ""
    private var data: [String] = []

    /// Gives the event a blank line ends, and nil for every other line.
    mutating func take(_ line: String) -> ServerEvent? {
        if line.isEmpty {
            return finish()
        }
        if line.hasPrefix(":") {
            return nil
        }
        let field: Substring
        var value: Substring
        if let colon = line.firstIndex(of: ":") {
            field = line[..<colon]
            value = line[line.index(after: colon)...]
            if value.hasPrefix(" ") {
                value = value.dropFirst()
            }
        } else {
            field = Substring(line)
            value = ""
        }
        switch field {
        case "event": name = String(value)
        case "data": data.append(String(value))
        default: break
        }
        return nil
    }

    /// The event that was being read when the stream ended without a blank line.
    mutating func finish() -> ServerEvent? {
        defer {
            name = ""
            data = []
        }
        guard !data.isEmpty else { return nil }
        return ServerEvent(name: name.isEmpty ? "message" : name, data: data.joined(separator: "\n"))
    }
}

/// The answer to a request whose body arrives over time.
struct HTTPReply: Sendable {
    var status: Int
    var headers: [String: String]
    /// The body, a line at a time, with the empty lines kept.
    var lines: AsyncThrowingStream<String, Error>

    /// The rest of the body as one text, for an answer that is an error and not a stream.
    func text(limit: Int = 200_000) async -> String {
        var collected: [String] = []
        var size = 0
        do {
            for try await line in lines {
                collected.append(line)
                size += line.utf8.count + 1
                if size > limit { break }
            }
        } catch {}
        return collected.joined(separator: "\n")
    }
}

/// How the engines reach their servers. Tests put a scripted one in its place.
protocol HTTPTransport: Sendable {
    func open(_ request: URLRequest) async throws -> HTTPReply
}

struct LiveTransport: HTTPTransport {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        // Between two pieces of a stream. A model that thinks first still sends keep-alives.
        configuration.timeoutIntervalForRequest = 120
        configuration.timeoutIntervalForResource = 900
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    func open(_ request: URLRequest) async throws -> HTTPReply {
        let (bytes, response) = try await Self.session.bytes(for: request)
        let http = response as? HTTPURLResponse
        var headers: [String: String] = [:]
        for (key, value) in http?.allHeaderFields ?? [:] {
            if let key = key as? String, let value = value as? String {
                headers[key.lowercased()] = value
            }
        }
        let lines = AsyncThrowingStream<String, Error> { continuation in
            let task = Task {
                do {
                    var line: [UInt8] = []
                    for try await byte in bytes {
                        if byte == 0x0A {
                            if line.last == 0x0D {
                                line.removeLast()
                            }
                            continuation.yield(String(decoding: line, as: UTF8.self))
                            line.removeAll(keepingCapacity: true)
                        } else {
                            line.append(byte)
                        }
                    }
                    if !line.isEmpty {
                        continuation.yield(String(decoding: line, as: UTF8.self))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        return HTTPReply(status: http?.statusCode ?? 0, headers: headers, lines: lines)
    }
}

enum Attempts {
    /// Runs work, and runs it again when it fails in a way that asking again can cure: three times in all,
    /// with a pause before each. With no network it is the network that is waited for, and for as long as
    /// patience lasts, so that a lift or a tunnel costs its own length and not the whole task. The engine's
    /// events tell of each time, for whoever showed something of the reply that failed.
    static func run<Value: Sendable>(
        patience: Duration = .seconds(60),
        events: @Sendable (EngineEvent) -> Void,
        _ work: @Sendable () async throws -> Value
    ) async throws -> Value {
        var failures = 0
        var offlineSince: ContinuousClock.Instant?
        while true {
            do {
                let value = try await work()
                // The stream of a reply that is called off just ends, and what had come of it can look whole.
                try Task.checkCancellation()
                return value
            } catch let error as EngineError where error.retryable {
                var pause = 1.0
                if error.offline {
                    let since = offlineSince ?? .now
                    guard since.duration(to: .now) < patience else { throw error }
                    offlineSince = since
                } else {
                    failures += 1
                    guard failures < 3 else { throw error }
                    offlineSince = nil
                    pause = min(error.retryAfter ?? 0.8 * pow(2.5, Double(failures - 1)), 20)
                }
                events(.again(offline: error.offline))
                try await Task.sleep(for: .seconds(pause))
            }
        }
    }

    /// What a failure of the connection itself means for the engines.
    static func failure(from error: Error) -> Error {
        if error is CancellationError || error is EngineError {
            return error
        }
        if let error = error as? URLError {
            if error.code == .cancelled {
                return CancellationError()
            }
            let retryable = [.timedOut, .networkConnectionLost, .cannotConnectToHost, .dnsLookupFailed, .notConnectedToInternet]
                .contains(error.code)
            // For a computer nearby the same code can mean that iOS keeps mind. off the local network, which
            // no waiting cures.
            let offline = error.code == .notConnectedToInternet && !isNearby(error.failingURL?.host ?? "")
            return EngineError(message: explain(error), retryable: retryable, offline: offline)
        }
        return EngineError(message: error.localizedDescription)
    }

    /// Says why a server could not be reached. A computer on the same network gets words of its own: an
    /// iPhone that has not been allowed onto the local network reports only that it is offline.
    static func explain(_ error: URLError) -> String {
        let unreached: [URLError.Code] = [.notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .timedOut, .networkConnectionLost]
        guard unreached.contains(error.code), let host = error.failingURL?.host, isNearby(host) else {
            return error.localizedDescription
        }
        return "mind. could not reach \(host). Check that the server there is running and on the same network as "
            + "this \(Device.name), and that mind. is switched on in the Settings app, under Privacy & Security, Local Network."
    }

    /// Whether a server's name or address belongs to the network the iPhone is on, and not to the internet
    /// or to the iPhone itself.
    static func isNearby(_ host: String) -> Bool {
        let name = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if name.isEmpty || name == "localhost" || name == "::1" {
            return false
        }
        if name.contains(":") {
            // Addresses a network gives out for itself: link-local and unique local.
            return name.hasPrefix("fe80") || name.hasPrefix("fc") || name.hasPrefix("fd")
        }
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 4, let first = Int(parts[0]), let second = Int(parts[1]), parts.allSatisfy({ Int($0) != nil }) {
            return first == 10 || (first == 172 && (16...31).contains(second)) || (first == 192 && second == 168)
                || (first == 169 && second == 254)
        }
        return name.hasSuffix(".local") || !name.contains(".")
    }
}
