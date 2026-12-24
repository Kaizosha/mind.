import UIKit
import XCTest

struct PilotError: LocalizedError {
    var message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

/// The server inside the test runner. Requests arrive on a background queue and
/// are carried out one at a time on the main thread, where XCTest expects to be.
final class Pilot {
    static let environment = ProcessInfo.processInfo.environment
    /// Where the Pilot's hands and eyes leave a line for its diary. Safe from any thread.
    static var jotter: ((String) -> Void)?

    let port: UInt16
    private let server: HTTPServer
    private let started = Date()
    private let session = UUID().uuidString
    private var pending: [() -> Void] = []
    private var working = false
    private var stopped = false
    /// The key of the mind the Pilot has seen for itself.
    private var trusted: String?
    /// The last key that was looked for in mind's window and was not there, and when.
    private var refused: (key: String, at: Date)?

    /// What stays true of the device for as long as the Pilot runs. Read once, on the main thread, so that
    /// saying how the Pilot is never has to wait for that thread.
    private struct Facts {
        var name: String
        var model: String
        var system: String
        var width: Double
        var height: Double
        var scale: Double
    }

    private let facts: Facts
    /// Guards what other threads read: the trusted key, when the request in hand began, when the main thread
    /// last came round, whether mind's key is being looked for, and the diary.
    private let guarded = NSLock()
    private var trustedKey: String?
    private var requestBegan: Date?
    private var beat = Date()
    private var pairing = false
    private var serving = false
    private var diary: [String] = []
    private var watchdog: DispatchSourceTimer?
    /// Read and written only by the watchdog.
    private var watched = Date()
    private var rounds = 0

    init() throws {
        port = UInt16(Self.environment["MIND_PILOT_PORT"] ?? "") ?? PilotWire.port
        // The loopback interface only: the Pilot answers the device it is on, and nothing on the network.
        server = try HTTPServer(port: port)
        let screen = Observer.portraitScreen
        facts = Facts(
            name: UIDevice.current.name,
            model: UIDevice.current.model,
            system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
            width: screen.width,
            height: screen.height,
            scale: UIScreen.main.nativeScale
        )
    }

    func start() throws {
        MDPilotPrivate.started()
        MDPilotPrivate.disableQuiescenceWaits()
        jot("started")
        Self.jotter = { [weak self] line in
            self?.jot(line)
        }
        server.note = { [weak self] line in
            self?.jot(line)
        }
        // How the Pilot is, answered at once and off the main thread. mind takes no answer to mean the
        // Pilot is gone, and the main thread can be busy with the screen for seconds at a time.
        server.quick = { [weak self] request in
            guard let self, request.method == "GET", request.path == "/status",
                  request.headers[PilotWire.header.lowercased()] != nil, request.headers["origin"] == nil
            else { return nil }
            #if targetEnvironment(simulator)
            let named = true
            #else
            let key = request.headers[PilotWire.keyHeader.lowercased()]
            let named = key != nil && key == self.guarded.withLock { self.trustedKey }
            if !named, key?.count == 64 {
                // mind is looked for in the meantime, so that it is known by the time it asks for more.
                let looks = self.guarded.withLock { () -> Bool in
                    guard !self.pairing else { return false }
                    self.pairing = true
                    return true
                }
                if looks {
                    DispatchQueue.main.async {
                        self.pending.append {
                            _ = self.knows(request)
                            self.guarded.withLock { self.pairing = false }
                        }
                        self.drain()
                    }
                }
            }
            #endif
            return .json(self.status(named: named))
        }
        watch()
        server.handler = { [weak self] request, respond in
            guard let self else { return }
            guard request.headers[PilotWire.header.lowercased()] != nil, request.headers["origin"] == nil else {
                respond(.failure(403, "Only mind. may talk to the Pilot."))
                return
            }
            DispatchQueue.main.async {
                self.pending.append { respond(self.route(request)) }
                self.drain()
            }
        }
        var outcome: Result<Void, Error>?
        server.start { error in
            DispatchQueue.main.async {
                outcome = error.map { .failure($0) } ?? .success(())
            }
        }
        let deadline = Date().addingTimeInterval(8)
        while outcome == nil, Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        switch outcome {
        case .success: break
        case .failure(let error): throw error
        case nil: throw PilotError("The Pilot could not open port \(port).")
        }
    }

    /// The app the Pilot works for. Xcode names the Pilot's own app after it, with an ending of its own.
    static var appIdentifier: String {
        let own = Bundle.main.bundleIdentifier ?? ""
        let ending = ".Pilot.xctrunner"
        return own.hasSuffix(ending) ? String(own.dropLast(ending.count)) : "org.kaizosha.mind"
    }

    /// Opening the Pilot's own app is what starts it, and that leaves its empty window in front. mind is
    /// put back there, so that starting the Pilot on the iPhone ends where the person began.
    func handBack() {
        do {
            handedBack = try Automation.perform(.openApp(Self.appIdentifier))
        } catch {
            handedBack = error.localizedDescription
        }
    }

    /// How handing the screen back to mind went, for the diagnostics page.
    private var handedBack = ""

    /// Keeps the test, and so the runner, alive until someone calls /stop.
    func serve() {
        guarded.withLock {
            serving = true
            beat = Date()
        }
        while !stopped {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.5))
            guarded.withLock { beat = Date() }
        }
    }

    /// XCTest spins the run loop while it waits, so a second request can arrive in the middle of the first. It waits its turn.
    private func drain() {
        guard !working else { return }
        working = true
        while !pending.isEmpty {
            guarded.withLock { requestBegan = Date() }
            pending.removeFirst()()
            guarded.withLock {
                requestBegan = nil
                beat = Date()
            }
        }
        working = false
    }

    // MARK: Staying well

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private static let pen = DispatchQueue(label: "org.kaizosha.mind.Pilot.diary")

    /// Keeps a line about what happened to the Pilot: when it was held still, lost its port, was brought
    /// forward. The last of them go out with the diagnostics, and all are kept in a file a Mac can read.
    private func jot(_ line: String) {
        let entry = Self.clock.string(from: Date()) + " " + line
        guarded.withLock {
            diary.append(entry)
            if diary.count > 120 {
                diary.removeFirst(diary.count - 120)
            }
        }
        Self.pen.async {
            guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
            let file = folder.appendingPathComponent("diary.txt")
            var kept = (try? Data(contentsOf: file)) ?? Data()
            if kept.count > 200_000 {
                kept = kept.suffix(100_000)
            }
            kept.append(Data((entry + "\n").utf8))
            try? kept.write(to: file, options: .atomic)
        }
    }

    /// Watches over the Pilot from another thread, and listens for the app coming and going.
    private func watch() {
        let centre = NotificationCenter.default
        let events: [(Notification.Name, String)] = [
            (UIApplication.didBecomeActiveNotification, "came to the front"),
            (UIApplication.willResignActiveNotification, "left the front"),
            (UIApplication.didEnterBackgroundNotification, "went to the back"),
            (UIApplication.willEnterForegroundNotification, "is coming forward"),
            (UIApplication.protectedDataWillBecomeUnavailableNotification, "the iPhone is locking"),
            (UIApplication.protectedDataDidBecomeAvailableNotification, "the iPhone was unlocked"),
        ]
        for (name, words) in events {
            centre.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.jot(words)
                if name == UIApplication.didBecomeActiveNotification {
                    self?.cameForward()
                }
            }
        }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "org.kaizosha.mind.Pilot.watch"))
        timer.schedule(deadline: .now() + 2, repeating: 2)
        timer.setEventHandler { [weak self] in
            self?.lookOver()
        }
        timer.resume()
        watchdog = timer
    }

    /// Every two seconds, off the main thread.
    private func lookOver() {
        let now = Date()
        let gap = now.timeIntervalSince(watched)
        watched = now
        if gap > 8 {
            // Nothing in the app ran for that long: iOS held all of it still, the main thread too.
            jot("was held still for \(Int(gap)) s")
            guarded.withLock {
                beat = now
                // A request that was in hand all that while was held still too, and is not to blame for it.
                requestBegan = requestBegan?.addingTimeInterval(gap)
            }
            checkPort(saying: "the port did not answer after that")
            return
        }
        let (began, last, serving) = guarded.withLock { (requestBegan, beat, serving) }
        if let began, now.timeIntervalSince(began) > 150 {
            // A request that never comes back holds up every one after it. Starting afresh is the way out:
            // mind opens the Pilot again when it finds it gone.
            jot("one request has taken \(Int(now.timeIntervalSince(began))) s. Leaving, to be started afresh")
            Self.pen.sync {}
            exit(0)
        }
        if serving, began == nil, now.timeIntervalSince(last) > 45 {
            jot("the main thread has not come round for \(Int(now.timeIntervalSince(last))) s. Leaving, to be started afresh")
            Self.pen.sync {}
            exit(0)
        }
        rounds += 1
        if rounds % 8 == 0, began == nil {
            checkPort(saying: "the port stopped answering")
        }
    }

    private func checkPort(saying words: String) {
        server.probe { [weak self] alive in
            guard let self, !alive else { return }
            self.jot(words)
            self.server.restart()
        }
    }

    /// The Pilot's own app was brought to the front after it had started: by mind, which found it not
    /// answering, or by the person. Either wanted the Pilot awake, not on the screen.
    private func cameForward() {
        guard Date().timeIntervalSince(started) > 6 else { return }
        server.probe { [weak self] alive in
            guard let self else { return }
            if !alive {
                self.jot("the port was dead when the Pilot was brought forward")
                self.server.restart()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (alive ? 0.15 : 0.8)) {
                self.pending.append {
                    self.handBack()
                    self.jot("handed the screen back: \(self.handedBack)")
                }
                self.drain()
            }
        }
    }

    /// Whether a request comes from the mind on this device.
    ///
    /// Anything on the device can reach this port, and whoever does could look at the screen and work the
    /// whole phone. So mind makes a key each time it starts, sends it with every request, and holds it up
    /// in its own window, where only the Pilot can read it: no app can look inside another. A key is believed
    /// once the Pilot has found it there, in the app that iOS itself says is mind.
    private func knows(_ request: HTTPRequest) -> Bool {
        guard let key = request.headers[PilotWire.keyHeader.lowercased()], key.count == 64 else { return false }
        if key == trusted {
            return true
        }
        // Looking costs a reading of mind's window, so a key that was not there is not looked for again at once.
        if let refused, refused.key == key, Date().timeIntervalSince(refused.at) < 0.4 {
            return false
        }
        guard let found = Observer.finds(key: key, in: Self.appIdentifier) else { return false }
        guard found else {
            refused = (key, Date())
            return false
        }
        trusted = key
        guarded.withLock { trustedKey = key }
        refused = nil
        return true
    }

    private static let stranger = HTTPResponse.failure(401, "The Pilot does not know this app yet. It has to see mind. on the screen once: bring it to the front.")

    private func route(_ request: HTTPRequest) -> HTTPResponse {
        // Asked of every request, so that mind is known from the first time it asks anything while it is on screen.
        let known = knows(request)
        #if targetEnvironment(simulator)
        // A simulator's port is the Mac's, and the script that started the Pilot there asks how it is and stops it.
        let owner = true
        #else
        let owner = known
        #endif
        switch (request.method, request.path) {
        case ("GET", "/status"):
            return .json(status(named: owner))
        case ("GET", "/diagnostics"):
            guard owner else { return Self.stranger }
            return .json([
                "private": MDPilotPrivate.diagnostics(), "issue": Automation.lastIssue ?? "", "handedBack": handedBack,
                "key": trusted == nil ? "not known: " + Observer.lastSearch : "known",
                "diary": guarded.withLock { diary.suffix(40).joined(separator: "\n") },
                "settles": Observer.settles.joined(separator: "\n"),
                "readings": Observer.readings.joined(separator: "\n"),
                "snapshot": MDPilotPrivate.snapshotRequest(),
            ])
        case ("GET", "/screenshot"):
            guard known else { return Self.stranger }
            do {
                let shot = try Observer.screenshot(
                    imageScale: Double(request.query["scale"] ?? "") ?? 1,
                    quality: Double(request.query["quality"] ?? "") ?? 0.6
                )
                return HTTPResponse(
                    contentType: "image/jpeg",
                    headers: ["X-Image-Width": "\(shot.width)", "X-Image-Height": "\(shot.height)"],
                    body: shot.data
                )
            } catch {
                return .failure(500, error.localizedDescription)
            }
        case ("POST", "/run"):
            guard known else { return Self.stranger }
            guard let run = try? JSONDecoder().decode(PilotRequest.self, from: request.body) else {
                return .failure(400, "The body is not a PilotRequest.")
            }
            return .json(self.run(run))
        case ("POST", "/stop"):
            guard owner else { return Self.stranger }
            stopped = true
            return .json(["ok": true])
        default:
            return .failure(404, "The Pilot has no \(request.method) \(request.path).")
        }
    }

    private func run(_ request: PilotRequest) -> PilotResponse {
        let start = Date()
        Automation.lookingFirst = 0
        Observer.shots = 0
        Observer.shotTime = 0
        var laps: [String: Double] = [:]
        func add(_ what: String, since began: Date) {
            laps[what, default: 0] += (Date().timeIntervalSince(began) * 1000).rounded()
        }
        var notes: [String] = []
        var failure: String?
        var held: String?
        var moved = false
        let settles = request.observe?.settle == true
        let aims = request.actions.contains { $0.aimed == true }
        // origin is the screen the asker last saw: its actions were aimed at that, and what is said to have
        // changed is measured from it. latest is the screen just before the action that is about to run.
        var origin: [UInt8] = []
        var latest: [UInt8] = []
        if !request.actions.isEmpty, settles || aims || request.actions.count > 1 {
            let seen = Observer.lastSeen
            if aims || seen == nil {
                latest = Observer.markNow()
            }
            origin = seen ?? latest
            if latest.isEmpty {
                latest = origin
            }
        }
        var pace: (floor: Double, patience: Double, quiet: Double)?
        // Whether the screen has already been left to settle after the last action that ran.
        var rested = true
        var shaken = false
        // Whether the last action that ran was a key press with another to follow.
        var hurried = false
        // Whether it was a swipe, and whether one that let go at speed: what that drags goes on moving for
        // as long as it will, where what a finger puts down stays put.
        var swiped = false
        var flung = false
        Automation.askerInFront = request.askerInFront == true
        for action in request.actions {
            if let pace, !rested {
                // What the action before set off plays out first, so that this one lands on the screen it made.
                let paused = Date()
                defer { add("between", since: paused) }
                var next: [UInt8]
                if hurried {
                    // Long enough for the key to take the press, then one look to see the keys are still there.
                    Thread.sleep(forTimeInterval: pace.floor)
                    next = Observer.markNow()
                    if next.isEmpty {
                        next = latest
                    }
                } else {
                    next = Observer.pause(after: latest, floor: pace.floor, patience: pace.patience, quiet: pace.quiet)
                }
                shaken = shaken || Observer.differsGreatly(latest, next)
                latest = next
                rested = true
            }
            if action.aimed == true, Observer.differsGreatly(origin, latest) {
                moved = true
                failure = "\(action.kind.rawValue): not done. The screen is no longer as it was when this was aimed."
                break
            }
            let acting = Date()
            defer { add("act", since: acting) }
            do {
                notes.append(try Automation.perform(action))
                pace = Automation.pacing(after: action)
                hurried = action.brisk == true && action.kind == .tap
                swiped = action.kind == .swipe
                flung = swiped && (action.hold ?? 0) <= 0
                rested = false
            } catch let stop as Held {
                held = stop.label
                failure = "\(action.kind.rawValue): not pressed. “\(stop.label)” waits for the person to allow it."
                break
            } catch {
                failure = "\(action.kind.rawValue): \(error.localizedDescription)"
                break
            }
        }
        var observation: PilotObservation?
        if let options = request.observe {
            var before: Observer.Before?
            if moved || request.actions.isEmpty {
                // Nothing is waited for, but the screen may be in the middle of something all the same.
                before = options.settle ? Observer.Before(mark: [], floor: 0, patience: 0, quiet: 0) : nil
            } else if let pace, !rested {
                // The last action sets the pace: it is the one the screen is still answering.
                before = Observer.Before(mark: latest, floor: pace.floor, patience: pace.patience, quiet: pace.quiet)
                before?.flung = flung
                if swiped {
                    // Nothing slides in behind a finger: what it moved is where it is.
                    before?.arrives = false
                }
            } else {
                before = Observer.Before(mark: latest, floor: 0, patience: 0, quiet: 0)
            }
            before?.origin = origin.isEmpty ? nil : origin
            before?.shaken = shaken
            let observing = Date()
            observation = Observer.observe(options, after: before)
            add("observe", since: observing)
        }
        // The last touch came back as the finger lifted. By now the daemon has said how it went.
        do {
            try MDPilotPrivate.waitUntilDelivered()
        } catch {
            failure = failure ?? "\(request.actions.last?.kind.rawValue ?? "touch"): \(error.localizedDescription)"
        }
        laps["lookFirst"] = Automation.lookingFirst.rounded()
        laps["shots"] = Observer.shots
        laps["shotTime"] = Observer.shotTime.rounded()
        return PilotResponse(
            ok: failure == nil,
            error: failure,
            notes: notes,
            held: held,
            moved: moved ? true : nil,
            observation: observation,
            ms: Date().timeIntervalSince(start) * 1000,
            laps: laps
        )
    }

    /// That the Pilot is here is no secret. What the iPhone is called is, from anyone but mind.
    private func status(named: Bool) -> PilotStatus {
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        let busy = guarded.withLock { requestBegan.map { Date().timeIntervalSince($0) } }
        return PilotStatus(
            version: PilotWire.version,
            session: session,
            deviceName: named ? facts.name : facts.model,
            system: facts.system,
            simulator: simulator,
            screenWidth: facts.width,
            screenHeight: facts.height,
            screenScale: facts.scale,
            uptime: Date().timeIntervalSince(started),
            busy: busy
        )
    }
}
