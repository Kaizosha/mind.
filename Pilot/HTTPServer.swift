import Foundation
import Network

struct HTTPRequest {
    var method: String
    var path: String
    var query: [String: String]
    /// Names in lower case.
    var headers: [String: String]
    var body: Data
}

struct HTTPResponse {
    var status = 200
    var contentType = "application/json"
    var headers: [String: String] = [:]
    var body = Data()

    static func json<Value: Encodable>(_ value: Value, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status, body: (try? JSONEncoder().encode(value)) ?? Data("{}".utf8))
    }

    static func failure(_ status: Int, _ message: String) -> HTTPResponse {
        json(["error": message], status: status)
    }
}

/// Just enough HTTP/1.1 for the app to talk to the Pilot: one request at a time
/// on a connection that stays open.
final class HTTPServer {
    typealias Handler = (HTTPRequest, @escaping (HTTPResponse) -> Void) -> Void

    var handler: Handler?
    /// Asked first, on the server's own queue. What it answers is sent at once, without the handler: for
    /// the questions that must be answered even while the handler's thread is busy.
    var quick: ((HTTPRequest) -> HTTPResponse?)?
    /// Called with a line each time the port opens, fails or is opened again.
    var note: ((String) -> Void)?
    private var listener: NWListener?
    private let port: NWEndpoint.Port
    private let queue = DispatchQueue(label: "org.kaizosha.mind.Pilot.http")
    private var reopening = false
    private var failures = 0

    /// Listens on the loopback interface only, so that nothing off the device can reach it.
    init(port: UInt16) throws {
        guard let port = NWEndpoint.Port(rawValue: port) else {
            throw PilotError("\(port) is not a port.")
        }
        self.port = port
    }

    func start(ready: @escaping (Error?) -> Void) {
        queue.async {
            self.open(ready: ready)
        }
    }

    /// Opens the port afresh. iOS can take the port from under an app it has held still, and the listener
    /// that had it never hears a thing again.
    func restart() {
        queue.async {
            self.note?("opening the port again")
            self.open(ready: nil)
        }
    }

    private func open(ready: ((Error?) -> Void)?) {
        let old = listener
        listener = nil
        old?.stateUpdateHandler = nil
        old?.cancel()
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
        var told = false
        func tell(_ error: Error?) {
            guard !told else { return }
            told = true
            ready?(error)
        }
        do {
            let fresh = try NWListener(using: parameters)
            fresh.stateUpdateHandler = { [weak self, weak fresh] state in
                guard let self, let fresh, self.listener === fresh else { return }
                switch state {
                case .ready:
                    self.failures = 0
                    self.note?("the port is open")
                    tell(nil)
                case .failed(let error):
                    self.note?("the port failed: \(error)")
                    tell(error)
                    self.reopenSoon()
                case .waiting(let error):
                    self.note?("the port is waiting: \(error)")
                default:
                    break
                }
            }
            fresh.newConnectionHandler = { [weak self] connection in
                guard let self else { return }
                connection.start(queue: self.queue)
                self.receive(on: connection, buffer: Data())
            }
            listener = fresh
            fresh.start(queue: queue)
        } catch {
            note?("the port could not be opened: \(error)")
            tell(error)
            reopenSoon()
        }
    }

    private func reopenSoon() {
        guard !reopening else { return }
        reopening = true
        failures += 1
        queue.asyncAfter(deadline: .now() + min(0.7 * Double(failures), 6)) { [weak self] in
            guard let self else { return }
            self.reopening = false
            self.open(ready: nil)
        }
    }

    /// Finds out whether the port still answers, by asking it from inside the app.
    func probe(_ answer: @escaping (Bool) -> Void) {
        queue.async {
            let connection = NWConnection(host: .ipv4(.loopback), port: self.port, using: .tcp)
            var done = false
            func finish(_ alive: Bool) {
                guard !done else { return }
                done = true
                connection.stateUpdateHandler = nil
                connection.cancel()
                answer(alive)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.send(content: Data("GET /ping HTTP/1.1\r\n\r\n".utf8), completion: .contentProcessed { _ in })
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 256) { data, _, _, _ in
                        finish(data?.isEmpty == false)
                    }
                case .failed, .cancelled, .waiting:
                    finish(false)
                default:
                    break
                }
            }
            connection.start(queue: self.queue)
            self.queue.asyncAfter(deadline: .now() + 1.5) {
                finish(false)
            }
        }
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, finished, error in
            guard let self else { return }
            var buffer = buffer
            if let data {
                buffer.append(data)
            }
            self.process(on: connection, buffer: buffer, finished: finished || error != nil)
        }
    }

    private func process(on connection: NWConnection, buffer: Data, finished: Bool) {
        switch Self.parse(buffer) {
        case .incomplete:
            if finished {
                connection.cancel()
            } else {
                receive(on: connection, buffer: buffer)
            }
        case .invalid:
            send(.failure(400, "Not a request the Pilot understands."), on: connection) {
                connection.cancel()
            }
        case .request(let request, let rest):
            if request.path == "/ping" {
                // The port's own pulse. It says nothing about anything.
                send(HTTPResponse(contentType: "text/plain", body: Data("pong".utf8)), on: connection) {
                    self.process(on: connection, buffer: rest, finished: finished)
                }
                return
            }
            if let answer = quick?(request) {
                send(answer, on: connection) {
                    self.process(on: connection, buffer: rest, finished: finished)
                }
                return
            }
            guard let handler else {
                connection.cancel()
                return
            }
            handler(request) { [weak self] response in
                guard let self else { return }
                self.queue.async {
                    self.send(response, on: connection) {
                        self.process(on: connection, buffer: rest, finished: finished)
                    }
                }
            }
        }
    }

    private func send(_ response: HTTPResponse, on connection: NWConnection, then: @escaping () -> Void) {
        var head = "HTTP/1.1 \(response.status) \(response.status == 200 ? "OK" : "Error")\r\n"
        head += "Content-Type: \(response.contentType)\r\n"
        head += "Content-Length: \(response.body.count)\r\n"
        head += "Connection: keep-alive\r\n"
        for (name, value) in response.headers {
            head += "\(name): \(value)\r\n"
        }
        head += "\r\n"
        var data = Data(head.utf8)
        data.append(response.body)
        connection.send(content: data, completion: .contentProcessed { error in
            if error != nil {
                connection.cancel()
            } else {
                then()
            }
        })
    }

    private enum Parsed {
        case incomplete
        case invalid
        case request(HTTPRequest, rest: Data)
    }

    private static func parse(_ buffer: Data) -> Parsed {
        guard let end = buffer.range(of: Data("\r\n\r\n".utf8)) else {
            return buffer.count > 64 * 1024 ? .invalid : .incomplete
        }
        guard let head = String(data: buffer.subdata(in: buffer.startIndex..<end.lowerBound), encoding: .utf8) else {
            return .invalid
        }
        var lines = head.components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ")
        guard first.count >= 2 else {
            return .invalid
        }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "") ?? 0
        guard length >= 0, length <= 64 * 1024 * 1024 else {
            return .invalid
        }
        let bodyStart = end.upperBound
        guard buffer.endIndex - bodyStart >= length else {
            return .incomplete
        }
        let bodyEnd = bodyStart + length
        let components = URLComponents(string: "http://pilot" + String(first[1]))
        var query: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            query[item.name] = item.value ?? ""
        }
        let request = HTTPRequest(
            method: String(first[0]).uppercased(),
            path: components?.path ?? String(first[1]),
            query: query,
            headers: headers,
            body: buffer.subdata(in: bodyStart..<bodyEnd)
        )
        return .request(request, rest: buffer.subdata(in: bodyEnd..<buffer.endIndex))
    }
}
