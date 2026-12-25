import Foundation
import Security

/// The Pilot as the rest of the app sees it. Tests stand a scripted phone in its place.
protocol PilotControlling: Sendable {
    func status() async throws -> PilotStatus
    func run(_ request: PilotRequest) async throws -> PilotResponse
}

/// The Pilot could not be reached, or did not answer as the Pilot does.
struct PilotUnreachable: LocalizedError, Equatable {
    var detail: String

    var errorDescription: String? {
        let next: String
        switch PilotStarter.way {
        case .mac: next = "In the simulator it is started from the Mac, with Scripts/pilot start."
        case .mind: next = "Ask again with the app in front, and it starts the Pilot itself."
        case .person: next = "Open mindPilot-Runner from the Home Screen, and ask again when mind. is back in front."
        }
        return "The Pilot is not running on this \(Device.name), so mind. has no hands. \(next) (\(detail))"
    }
}

/// The Pilot is running but has not yet seen for itself that it is mind asking.
struct PilotStranger: LocalizedError, Equatable {
    var errorDescription: String? {
        "The Pilot is running but has not seen mind. on the screen yet, so it does not take its word. Open the app, answer anything iOS is asking in front of it, and ask again."
    }
}

/// The key this run of mind is known to the Pilot by.
///
/// Any app on the iPhone can reach the Pilot's port. So that only mind is obeyed, mind sends this key
/// with every request and also holds it up in its own window, where the Pilot, and nothing else, can read it.
enum PilotKey {
    static let current: String = {
        var bytes = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            var generator = SystemRandomNumberGenerator()
            bytes = bytes.map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }()

    /// The identifier of the mark in mind's window.
    static var mark: String { PilotWire.keyMark + current }
}

/// Talks to the Pilot over the phone's own loopback interface.
struct PilotClient: PilotControlling {
    var host = "127.0.0.1"
    var port = PilotWire.port

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 75
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: configuration)
    }()

    func status() async throws -> PilotStatus {
        var call = request("status")
        call.timeoutInterval = 3
        return try await send(call)
    }

    /// What the Pilot found of Apple's testing tools when it started, and how its start went.
    func diagnostics() async throws -> [String: String] {
        var call = request("diagnostics")
        call.timeoutInterval = 3
        return try await send(call)
    }

    func run(_ request: PilotRequest) async throws -> PilotResponse {
        var call = self.request("run")
        call.httpMethod = "POST"
        call.setValue("application/json", forHTTPHeaderField: "Content-Type")
        call.httpBody = try JSONEncoder().encode(request)
        return try await send(call)
    }

    private func request(_ path: String) -> URLRequest {
        var call = URLRequest(url: URL(string: "http://\(host):\(port)/\(path)")!)
        call.setValue("1", forHTTPHeaderField: PilotWire.header)
        call.setValue(PilotKey.current, forHTTPHeaderField: PilotWire.keyHeader)
        return call
    }

    private func send<Answer: Decodable>(_ call: URLRequest, again: Bool = false) async throws -> Answer {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await Self.session.data(for: call)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw PilotUnreachable(detail: error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 {
            // The Pilot looks for the key in mind's window when it is asked. A window that was not ready
            // the first time is ready a moment later, and nothing was done in between.
            guard !again else { throw PilotStranger() }
            try await Task.sleep(for: .milliseconds(500))
            return try await send(call, again: true)
        }
        guard status == 200 else {
            let said = (try? JSON(parsing: data))?["error"]?.string ?? "It answered \(status)."
            throw PilotUnreachable(detail: said)
        }
        do {
            return try JSONDecoder().decode(Answer.self, from: data)
        } catch {
            throw PilotUnreachable(detail: "Its answer could not be read. The app and the Pilot may be different versions.")
        }
    }
}
