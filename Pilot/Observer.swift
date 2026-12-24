import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest

/// The Pilot's eyes: a small JPEG of the screen and a short list of what is on
/// it, taken from the accessibility tree of whichever app is in front.
enum Observer {
    struct Shot {
        var data: Data
        var width: Int
        var height: Int
    }

    /// The screen in points, held upright.
    static var portraitScreen: CGSize {
        let pixels = UIScreen.main.nativeBounds.size
        let scale = max(UIScreen.main.nativeScale, 1)
        return CGSize(width: min(pixels.width, pixels.height) / scale, height: max(pixels.width, pixels.height) / scale)
    }

    static func screenshot(imageScale: Double, quality: Double) throws -> Shot {
        let raw = try rawScreenshot()
        guard let shot = scaled(raw, imageScale: imageScale, quality: quality) else {
            throw PilotError("The screenshot could not be read.")
        }
        return shot
    }

    /// What the screen looked like before the actions of a request, and how long to give them to show.
    struct Before {
        var mark: [UInt8]
        /// The least time to wait, however still the screen is.
        var floor: Double
        /// How long to wait for a first change before deciding that nothing will happen.
        var patience: Double
        /// How long the screen must hold still after only a small change. A row lights up a moment before
        /// its page opens, so a small change is given longer than a large one to turn into something more.
        var quiet: Double
        /// What changed is measured from, when that is not mark: the screen before the first of several actions.
        var origin: [UInt8]?
        /// An action before the last one has already changed the screen a great deal.
        var shaken = false
        /// The last action was a swipe, and what was flung may go on moving a long while before it stops.
        var flung = false
        /// Whether a new page may be what comes, and has to be given the time to arrive. Not between two
        /// actions of one request: the second needs the screen to take a touch, not its list.
        var arrives = true
    }

    /// The cells of the screen known to move by themselves: a video, a spinner, a map that drifts. They are
    /// left out when the screen is watched for its answer, and when it is asked whether the screen is still
    /// as the asker last saw it. Settling says how they are learned and forgotten.
    private static var ambient: [Bool] = []

    /// Whether the last answer already said that something on the screen was at work.
    private static var wasBusy = false

    /// The screen the last answer described.
    private static var lastMark: [UInt8]?

    static var lastSeen: [UInt8]? { lastMark }

    /// A small grey picture of the screen as it is this instant.
    static func markNow() -> [UInt8] {
        (try? rawScreenshot()).map(signature(of:)) ?? []
    }

    /// Whether two screens differ by as much as a new page does. Not knowing one of them counts as no.
    static func differsGreatly(_ first: [UInt8], _ second: [UInt8]) -> Bool {
        !first.isEmpty && first.count == second.count && Settling.difference(first, second, ignoring: ambient) >= largeChange
    }

    /// Between the actions of one request: lets what the last one set off play out, so that the next lands
    /// on the screen it made. Gives back that screen.
    static func pause(after mark: [UInt8], floor: Double, patience: Double, quiet: Double) -> [UInt8] {
        var before = Before(mark: mark, floor: floor, patience: min(patience, 0.6), quiet: quiet)
        before.arrives = false
        let frame = settled(before, until: Date().addingTimeInterval(max(floor, 1.5))).frame
        return frame.map(signature(of:)) ?? mark
    }

    static func frontBundleIdentifier() -> String? {
        frontApplications().first.flatMap { MDPilotPrivate.bundleIdentifier(pid: $0) }
    }

    /// How the last search for a key went, for the Pilot's account of itself. Never the key.
    static var lastSearch = "none yet"

    /// Whether the app with this identifier holds this key up in its window. Nil when the app is not on
    /// screen, which costs next to nothing to find out; reading its window is the part that takes time.
    static func finds(key: String, in identifier: String) -> Bool? {
        let front = frontApplications().filter { MDPilotPrivate.bundleIdentifier(pid: $0) == identifier }
        guard !front.isEmpty else {
            lastSearch = "not in front"
            return nil
        }
        let mark = PilotWire.keyMark + key
        lastSearch = "in front"
        for pid in front {
            guard let root = try? MDPilotPrivate.snapshot(pid: pid) else {
                lastSearch += ", no snapshot"
                continue
            }
            let top = root.children.prefix(6).map { "\($0.elementType.rawValue):\($0.identifier.hasPrefix(PilotWire.keyMark) ? "marked" : $0.identifier.isEmpty ? "-" : "named")" }
            lastSearch += ", top \(top.joined(separator: " "))"
            // The mark is on the window, so it is among the first few things looked at.
            var row: [XCUIElementSnapshot] = [root]
            var visited = 0
            while !row.isEmpty, visited < 4000 {
                var below: [XCUIElementSnapshot] = []
                for node in row {
                    visited += 1
                    if node.identifier == mark {
                        return true
                    }
                    below.append(contentsOf: node.children)
                }
                row = below
            }
            lastSearch += ", \(visited) looked at"
        }
        return false
    }

    /// before is nil when nothing was done first, so there is nothing to wait for.
    ///
    /// After an action the picture and the list have to be of the same screen, and that takes care. A list
    /// read while a page is still sliding in holds the page that is leaving too, though the picture already
    /// looks finished. So the screen is watched until it holds still, and after a large change the list is
    /// read until two readings agree; if the picture moved in the meantime, both are taken again.
    static func observe(_ options: PilotObserveOptions, after before: Before?) -> PilotObservation {
        var timings: [String: Double] = [:]
        var clock = Date()
        let deadline = Date().addingTimeInterval(max(Double(options.settleMaxMs) / 1000, before?.floor ?? 0))
        var raw: Data?
        var large = false
        var moving = false
        if let before, options.settle {
            (raw, large, moving) = settled(before, until: deadline)
            timings["settle"] = milliseconds(since: clock)
        } else {
            if let before {
                Thread.sleep(forTimeInterval: before.floor)
            }
            if options.screenshot {
                raw = try? rawScreenshot()
                timings["capture"] = milliseconds(since: clock)
            }
        }

        var landscape = false
        var screen = portraitScreen
        var front: [pid_t] = []
        var keyboard = false
        var returnKey: String?
        var elements: [PilotElement]?
        var reads = 0
        var busy = false
        var previous: [PilotElement]?
        // Confirming a list is given a little time of its own, past what the screen was given to settle.
        var limit = deadline.addingTimeInterval(0.8)
        while true {
            if let raw, let size = pixelSize(of: raw) {
                landscape = size.width > size.height
            }
            let portrait = portraitScreen
            screen = landscape ? CGSize(width: portrait.height, height: portrait.width) : portrait
            if landscape {
                Automation.orientation = XCUIDevice.shared.orientation == .landscapeRight ? .landscapeLeft : .landscapeRight
            } else {
                Automation.orientation = .portrait
            }
            front = frontApplications()
            guard options.elements else { break }
            clock = Date()
            let reading = Date()
            var collector = Collector(screen: CGRect(origin: .zero, size: screen))
            for pid in front {
                if let root = window(of: pid) {
                    collector.beginApp()
                    collector.walk(root, under: "", inside: false, around: .null, clip: collector.screen, scrolling: false)
                }
            }
            collector.markCovered()
            reads += 1
            busy = collector.busy
            keyboard = collector.keyboard
            returnKey = collector.returnKey
            elements = collector.trimmed(to: options.maxElements)
            timings["elements"] = (timings["elements"] ?? 0) + milliseconds(since: clock)

            // An app that was long in giving its list was busy with something, and the picture is as old as
            // the wait: that is looked into even when the time for confirming has run out.
            let slow = Date().timeIntervalSince(reading) > 0.4 && reads < 3
            guard before != nil, options.settle, reads < 4, Date() < limit || slow else { break }
            if busy, !wasBusy, let pictured = raw, Date() < deadline {
                // Something on it says it is at work. It is given what is left of the time to bring what it
                // is fetching, so that the answer is the page and not the wait for it.
                clock = Date()
                let arrived = awaited(since: signature(of: pictured), until: deadline)
                timings["busy"] = (timings["busy"] ?? 0) + milliseconds(since: clock)
                if arrived {
                    raw = settled(Before(mark: [], floor: 0, patience: 0, quiet: stillness), until: limit).frame ?? raw
                    large = true
                    previous = nil
                    continue
                }
            }
            if let pictured = raw, let check = try? rawScreenshot(),
               moved(from: signature(of: pictured), to: signature(of: check)) >= smallChange {
                // The screen moved while its list was being read.
                clock = Date()
                let again = settled(Before(mark: [], floor: 0, patience: 0, quiet: stillness), until: max(limit, Date().addingTimeInterval(0.5)))
                raw = again.frame ?? check
                moving = again.moving
                timings["resettle"] = (timings["resettle"] ?? 0) + milliseconds(since: clock)
                large = true
                previous = nil
                if !again.moving {
                    // The screen it came to rest as has yet to be read, and read again: an app slow with its
                    // list may have used up the time for that, and is the one most likely to need it.
                    limit = max(limit, Date().addingTimeInterval(0.4))
                }
                continue
            }
            guard large else { break }
            if let previous, previous == collector.elements {
                break
            }
            previous = collector.elements
            Thread.sleep(forTimeInterval: 0.05)
        }
        if reads > 1 {
            timings["reads"] = Double(reads)
        }
        wasBusy = busy
        var changed: Bool?
        if let raw {
            let mark = signature(of: raw)
            lastMark = mark
            if let base = before.map({ $0.origin ?? $0.mark }), !base.isEmpty {
                changed = !same(base, mark)
            }
        } else {
            lastMark = nil
        }
        var shot: Shot?
        if let raw, options.screenshot {
            clock = Date()
            shot = scaled(raw, imageScale: options.imageScale, quality: options.quality)
            timings["encode"] = milliseconds(since: clock)
        }
        let app = front.first.flatMap { MDPilotPrivate.bundleIdentifier(pid: $0) } ?? ""

        return PilotObservation(
            app: app,
            screenWidth: screen.width,
            screenHeight: screen.height,
            landscape: landscape,
            keyboard: keyboard,
            returnKey: returnKey,
            changed: changed,
            moving: moving || busy ? true : nil,
            elements: elements,
            image: shot?.data.base64EncodedString(),
            imageWidth: shot?.width,
            imageHeight: shot?.height,
            timings: timings
        )
    }

    // MARK: The screen

    /// How many pictures of the screen were taken, and the milliseconds they took, since last set to nothing.
    static var shots = 0.0
    static var shotTime = 0.0

    private static func rawScreenshot() throws -> Data {
        let start = Date()
        defer {
            let took = Date().timeIntervalSince(start)
            shots += 1
            shotTime += took * 1000
            shotLength = shotLength * 0.7 + took * 0.3
        }
        return try MDPilotPrivate.screenshot(uti: UTType.jpeg.identifier, quality: 0.9)
    }

    private static let stillness = Settling.stillness
    private static let largeChange = Settling.largeChange
    private static let smallChange = Settling.trifle

    /// About how long a picture of the screen takes, in seconds.
    private static var shotLength = 0.03

    /// Watches the screen after an action: first for it to start changing, then for it to hold still. A
    /// screen that never changes is given up on after before.patience, and one that never stops, a video
    /// say, at the deadline. An empty mark means the screen is already known to be moving.
    private static func settled(_ before: Before, until deadline: Date) -> (frame: Data?, large: Bool, moving: Bool) {
        let start = Date()
        var frame: Data?
        var pace = Settling.Pace(floor: before.floor, patience: before.patience, quiet: before.quiet)
        if before.flung {
            pace.restless = .infinity
        }
        if before.flung || !before.arrives {
            pace.arrival = 0
        }
        var watch = Settling(after: before.mark, pace: pace, ignoring: ambient)
        var verdict = Settling.Verdict.wait
        while true {
            // A picture is timed from when it was asked for, so that the next can be asked for at a set moment.
            let asked = Date()
            guard let next = try? rawScreenshot() else { break }
            frame = next
            verdict = watch.see(signature(of: next), at: asked.timeIntervalSince(start))
            if verdict != .wait {
                break
            }
            if Date() >= deadline {
                watch.giveUp()
                break
            }
            // When the screen falls due soon, the next picture is taken as it does, and not once a little
            // before and once again after.
            var rest = 0.03
            if let due = watch.due {
                let gap = due - Date().timeIntervalSince(start)
                if gap <= 0.09 {
                    rest = max(gap, 0.002)
                }
            }
            Thread.sleep(forTimeInterval: rest)
        }
        let moving = verdict == .moving || (verdict == .wait && watch.began && Date() >= deadline)
        ambient = watch.ambientAfter(ambient)
        keep(watch, verdict, before)
        return (frame, watch.large || before.shaken, moving)
    }

    /// The share of two pictures that differs, leaving out what is known to move by itself.
    private static func moved(from first: [UInt8], to second: [UInt8]) -> Double {
        Settling.difference(first, second, ignoring: ambient)
    }

    /// Watches a screen on which something says it is at work, for more than that thing's own turning to
    /// change. True when it did before the time ran out.
    private static func awaited(since mark: [UInt8], until deadline: Date) -> Bool {
        while Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
            guard let next = try? rawScreenshot() else { return false }
            if moved(from: mark, to: signature(of: next)) > smallChange {
                return true
            }
        }
        return false
    }

    /// The last waits, picture by picture, for finding out why one was long. Each picture is written as
    /// milliseconds:cells that differ from the picture before/cells that differ from before the action.
    static var settles: [String] = []

    private static func keep(_ watch: Settling, _ verdict: Settling.Verdict, _ before: Before) {
        let pictures = watch.samples.map { "\(Int(($0.at * 1000).rounded())):\($0.stirred)/\($0.changed)/\(Int(($0.drift * 100).rounded()))" }
        let pace = "f\(Int(before.floor * 1000)) p\(Int(before.patience * 1000)) q\(Int(before.quiet * 1000))"
        let masked = ambient.filter { $0 }.count
        settles.append("\(verdict)\(watch.large ? " large" : "")\(masked > 0 ? " masked \(masked)" : "") \(pace) | " + pictures.joined(separator: " "))
        if settles.count > 30 {
            settles.removeFirst(settles.count - 30)
        }
    }

    /// How long each app's window took to read, the last times windows were read.
    static var readings: [String] = []

    private static func pixelSize(of data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double
        else { return nil }
        return CGSize(width: width, height: height)
    }

    private static func thumbnail(of data: Data, longSide: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(longSide, 16),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func scaled(_ data: Data, imageScale: Double, quality: Double) -> Shot? {
        let portrait = portraitScreen
        let longSide = Int((max(portrait.width, portrait.height) * min(max(imageScale, 0.25), 3)).rounded())
        guard let image = thumbnail(of: data, longSide: longSide) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: min(max(quality, 0.1), 1)] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return Shot(data: output as Data, width: image.width, height: image.height)
    }

    /// A small grey picture of the screen, to tell a moving screen from a still one.
    private static func signature(of data: Data) -> [UInt8] {
        guard let small = thumbnail(of: data, longSide: 128) else { return [] }
        let width = 32
        let height = 64
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            context.interpolationQuality = .low
            context.draw(small, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }

    private static func same(_ first: [UInt8], _ second: [UInt8]) -> Bool {
        Settling.same(first, second)
    }

    private static func difference(_ first: [UInt8], _ second: [UInt8]) -> Double {
        Settling.difference(first, second)
    }

    private static func milliseconds(since start: Date) -> Double {
        (Date().timeIntervalSince(start) * 1000).rounded()
    }

    // MARK: What is on it

    /// The apps on screen, front first, without the Pilot's own runner.
    private static func frontApplications() -> [pid_t] {
        let own = ProcessInfo.processInfo.processIdentifier
        return MDPilotPrivate.activeApplicationPIDs().map(\.int32Value).filter { $0 != own }
    }

    private static let names: [XCUIElement.ElementType: String] = [
        .button: "button", .link: "link", .cell: "cell", .textField: "field", .secureTextField: "secure-field",
        .searchField: "search-field", .textView: "text-area", .switch: "switch", .toggle: "toggle", .slider: "slider",
        .stepper: "stepper", .picker: "picker", .pickerWheel: "wheel", .datePicker: "date-picker", .icon: "icon",
        .image: "image", .staticText: "text", .menuItem: "menu-item", .menuButton: "menu-button", .popUpButton: "pop-up",
        .checkBox: "checkbox", .radioButton: "radio", .tab: "tab", .alert: "alert", .sheet: "sheet",
        .navigationBar: "nav-bar", .pageIndicator: "page-dots", .other: "item", .key: "key",
        .activityIndicator: "spinner", .progressIndicator: "progress",
    ]

    private static let editable: Set<XCUIElement.ElementType> = [.textField, .secureTextField, .searchField, .textView]
    /// What is tapped as one thing, whatever is drawn inside it.
    private static let controls: Set<XCUIElement.ElementType> = [
        .button, .link, .cell, .switch, .toggle, .menuItem, .menuButton, .popUpButton, .checkBox, .radioButton, .tab, .icon, .key,
    ]

    /// Whether a label is the name of a drawing, like chevron.forward, and not words for a person.
    private static func isSymbolName(_ label: String) -> Bool {
        label.contains(".") && label.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == ".") }
    }
    /// A small thing that cannot be pressed and is named the way a symbol is, like the arrow at the end of a row.
    private static func isOrnament(_ label: String, enabled: Bool, size: CGSize) -> Bool {
        !enabled && size.width <= 30 && size.height <= 30 && !label.isEmpty
            && label.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == ".") }
    }

    private static let headings: Set<XCUIElement.ElementType> = [.alert, .sheet, .navigationBar]
    /// What shows only a part of what is in it, and moves the rest about.
    private static let scrollers: Set<XCUIElement.ElementType> = [.scrollView, .table, .collectionView, .webView]

    /// What a touch at the point would press, for the look a careful tap takes first. Nil when it is
    /// nothing that needs asking about.
    static func held(at point: CGPoint) -> String? {
        let collector = currentScreen(probe: point)
        if let key = collector.probedKey {
            return Risk.holdsReturnKey(key) ? key : nil
        }
        let under = collector.elements.filter { element in
            abs(element.x - point.x) <= element.width / 2 && abs(element.y - point.y) <= element.height / 2
        }
        // The smallest thing under the finger is the one it presses.
        guard let hit = under.min(by: { $0.width * $0.height < $1.width * $1.height }) else { return nil }
        return Risk.holds(type: hit.type, label: hit.label) ? hit.label : nil
    }

    /// What the return key says, when it says something a careful press should stop at.
    static func heldReturnKey() -> String? {
        let collector = currentScreen(probe: nil)
        guard let key = collector.returnKey, Risk.holdsReturnKey(key) else { return nil }
        return key
    }

    private static func currentScreen(probe: CGPoint?) -> Collector {
        let portrait = portraitScreen
        let turned = Automation.orientation == .landscapeLeft || Automation.orientation == .landscapeRight
        let size = turned ? CGSize(width: portrait.height, height: portrait.width) : portrait
        var collector = Collector(screen: CGRect(origin: .zero, size: size))
        collector.probe = probe
        for pid in frontApplications() {
            if let root = window(of: pid) {
                collector.walk(root, under: "", inside: false, around: .null, clip: collector.screen, scrolling: false)
            }
        }
        return collector
    }

    /// Apps whose windows could not be read and were slow to say so, and until when they are left alone.
    private static var unreadable: [pid_t: Date] = [:]

    /// What is in an app's window. An app that takes long to answer that it cannot be read, as Siri's does,
    /// is not asked again for a while: every asking holds up all else the Pilot is asked meanwhile.
    private static func window(of pid: pid_t) -> XCUIElementSnapshot? {
        if let until = unreadable[pid] {
            if Date() < until {
                return nil
            }
            unreadable[pid] = nil
        }
        let start = Date()
        let root = try? MDPilotPrivate.snapshot(pid: pid)
        let took = Date().timeIntervalSince(start)
        readings.append("\(MDPilotPrivate.bundleIdentifier(pid: pid) ?? "pid \(pid)") \(Int((took * 1000).rounded())) ms")
        if readings.count > 30 {
            readings.removeFirst(readings.count - 30)
        }
        if took > 1.5 {
            let name = MDPilotPrivate.bundleIdentifier(pid: pid) ?? "pid \(pid)"
            Pilot.jotter?("reading \(name) took \(String(format: "%.1f", took)) s\(root == nil ? " and gave nothing" : "")")
            if root == nil {
                unreadable[pid] = Date().addingTimeInterval(30)
            }
        }
        return root
    }

    /// The keys of a keyboard that are never its return key.
    private static let utilityKeys: Set<String> = [
        "shift", "delete", "more", "numbers", "letters", "symbols", "emoji", "next keyboard", "dictate",
        "dictation", "hide keyboard", "undo", "redo", "paste", "space", "caps lock",
    ]

    private struct Collector {
        var screen: CGRect
        var keyboard = false
        var returnKey: String?
        /// Whether something that turns while the app is at work is showing.
        var busy = false
        /// A point to find the keyboard key under, and the key that was found there.
        var probe: CGPoint?
        var probedKey: String?
        var elements: [PilotElement] = []
        private var visited = 0
        /// For each listed thing, where in the list the things inside it end.
        private var ends: [Int] = []
        /// Where each app's things begin. The apps are walked front first.
        private var starts: [Int] = []
        private var keyboardFrame = CGRect.null
        /// Whether each listed thing is inside something that scrolls.
        private var scrolls: [Bool] = []
        /// The bars that scrolling content slides under: where each is, which app it belongs to, and which
        /// listed things are its own. top is a navigation bar; the others sit at the foot of the screen.
        private var bars: [(frame: CGRect, app: Int, from: Int, to: Int, top: Bool)] = []
        /// How far down the list the walk had come when it met the keyboard. What is listed after that is the
        /// keyboard's own, and so is on top of it.
        private var keyboardAt: Int?

        mutating func beginApp() {
            starts.append(elements.count)
        }

        /// Marks what has something else over its middle, where a tap would press that other thing instead:
        /// the keyboard, a bar that scrolling content has slid under, a control that floats over a list,
        /// another app's alert.
        mutating func markCovered() {
            let passive: Set<String> = ["text", "image", "item", "nav-bar", "alert", "sheet", "page-dots"]
            let frames = elements.map { element in
                CGRect(x: element.x - element.width / 2, y: element.y - element.height / 2, width: element.width, height: element.height)
            }
            for index in elements.indices where !["nav-bar", "alert", "sheet"].contains(elements[index].type) {
                let point = CGPoint(x: elements[index].x, y: elements[index].y)
                let app = starts.lastIndex(where: { $0 <= index }) ?? 0
                let start = starts.indices.contains(app) ? starts[app] : 0
                let end = starts.indices.contains(app + 1) ? starts[app + 1] : elements.count
                var covered = keyboardFrame.contains(point) && index < (keyboardAt ?? Int.max)
                // What cannot be pressed is taken to be hidden, and so to cover nothing.
                func blocks(_ other: Int) -> Bool {
                    elements[other].enabled && !passive.contains(elements[other].type) && frames[other].contains(point)
                }
                if !covered, start > 0 {
                    // An app in front of this one has an alert up, or a control over this very spot.
                    covered = (0..<start).contains { elements[$0].type == "alert" || blocks($0) }
                }
                if !covered, scrolls[index] {
                    // What scrolls goes under the bars: behind a bar at the foot of the screen, and behind
                    // or beyond one at the top.
                    covered = bars.contains { bar in
                        bar.app == app && !(bar.from <= index && index < bar.to)
                            && point.x >= bar.frame.minX && point.x <= bar.frame.maxX
                            && (bar.top ? point.y <= bar.frame.maxY : bar.frame.contains(point))
                    }
                }
                // A navigation bar's own buttons are above whatever is listed after them.
                let onBar = bars.contains { $0.top && $0.from <= index && index < $0.to }
                if !covered, !onBar, ends[index] < end {
                    // Otherwise a control listed after everything inside this one is drawn over it.
                    covered = (ends[index]..<end).contains(where: blocks)
                }
                if covered {
                    elements[index].covered = true
                }
            }
        }

        /// The return key is the lowest, then the rightmost, of the keyboard's buttons that are not its fixtures.
        private mutating func readKeyboard(_ keyboard: XCUIElementSnapshot) {
            var best: (label: String, rank: CGFloat)?
            var pending = keyboard.children
            var seen = 0
            while let node = pending.popLast(), seen < 600 {
                seen += 1
                let type = node.elementType
                if type == .button || type == .key {
                    let label = Observer.clean(node.label)
                    let frame = node.frame
                    if let probe, frame.contains(probe), !label.isEmpty {
                        probedKey = label
                    }
                    if type == .button, !label.isEmpty, !Observer.utilityKeys.contains(label.lowercased()) {
                        let rank = frame.midY * 10 + frame.midX
                        if best == nil || rank > best!.rank {
                            best = (label, rank)
                        }
                    }
                }
                pending.append(contentsOf: node.children)
            }
            returnKey = best?.label
        }

        init(screen: CGRect) {
            self.screen = screen
        }

        /// ancestor is the words of the nearest thing above that has any, around is where that thing is, and
        /// inside says whether it is itself something to tap, so that what is in it is only its decoration.
        ///
        /// clip is the part of the screen this can show through: what scrolls is seen only inside the thing
        /// it scrolls in. scrolling says whether it is inside such a thing at all.
        mutating func walk(_ node: XCUIElementSnapshot, under ancestor: String, inside: Bool, around: CGRect, clip: CGRect, scrolling: Bool) {
            visited += 1
            guard visited < 6000, elements.count < 400 else { return }
            let type = node.elementType
            if type == .keyboard {
                // The keys are not listed: typing does not go through them.
                keyboard = true
                var shown = node.frame.intersection(screen)
                if !shown.isNull, !shown.isEmpty {
                    if shown.width >= screen.width * 0.9, shown.maxY >= screen.maxY - 140 {
                        // Docked: all that is below its top is the keyboard's, down to the edge of the screen.
                        shown.size.height = screen.maxY - shown.minY
                    }
                    keyboardFrame = keyboardFrame.union(shown)
                    keyboardAt = keyboardAt ?? elements.count
                }
                readKeyboard(node)
                return
            }
            // A key met here is not the keyboard's, whose keys are never walked: it is one of an app's own,
            // as on a calculator or a dial pad, and is pressed like any button.
            let frame = node.frame
            let visible = frame.intersection(clip)
            if !frame.isEmpty, visible.isNull || visible.width < 2 || visible.height < 2 {
                // Off the screen, or scrolled out of sight, and so is everything inside it.
                return
            }
            if type == .activityIndicator, !frame.isEmpty {
                busy = true
            }
            let children = node.children
            var inner = clip
            var moving = scrolling
            if Observer.scrollers.contains(type), !frame.isEmpty {
                inner = visible
                moving = true
            }
            var bar: Int?
            if type == .navigationBar || type == .tabBar || type == .toolbar, !frame.isEmpty {
                // Only a strip along the top or the foot of the screen is taken for a bar. Some apps give
                // these names to things that fill the screen and merely hold the bar's buttons.
                let top = type == .navigationBar
                let strip = visible.height <= 200 && visible.width >= screen.width * 0.5
                    && (top ? visible.minY < screen.height * 0.3 : visible.maxY > screen.maxY - 60)
                if strip {
                    bars.append((visible, max(starts.count - 1, 0), elements.count, elements.count, top))
                    bar = bars.count - 1
                }
            }
            var label = ancestor
            var within = inside
            var area = around
            var listed: Int?
            if let name = Observer.names[type], !frame.isEmpty {
                let words = Observer.words(for: node, type: type)
                if !words.full.isEmpty {
                    label = words.full
                    within = Observer.controls.contains(type)
                    area = visible
                }
                let repeats = inside && words.full == ancestor && !around.isNull && visible.contains(CGPoint(x: around.midX, y: around.midY))
                let decorates = inside && Observer.isOrnament(words.full, enabled: node.isEnabled, size: visible.size)
                if !repeats, !decorates,
                   keep(type: type, label: words.full, ancestor: ancestor, inside: inside, isLeaf: children.isEmpty, size: visible.size) {
                    let element = PilotElement(
                        type: name,
                        label: words.label,
                        value: words.value,
                        x: (visible.midX * 10).rounded() / 10,
                        y: (visible.midY * 10).rounded() / 10,
                        width: visible.width.rounded(),
                        height: visible.height.rounded(),
                        enabled: node.isEnabled,
                        selected: node.isSelected,
                        focused: Observer.hasKeyboardFocus(node)
                    )
                    if let last = elements.last, last.type == element.type, last.label == element.label,
                       abs(last.x - element.x) < 1, abs(last.y - element.y) < 1 {
                        // The same thing twice, as a cell and its button often are.
                    } else {
                        elements.append(element)
                        ends.append(elements.count)
                        scrolls.append(scrolling)
                        listed = elements.count - 1
                    }
                }
            }
            for child in children {
                walk(child, under: label, inside: within, around: area, clip: inner, scrolling: moving)
            }
            if let listed {
                ends[listed] = elements.count
            }
            if let bar {
                bars[bar].to = elements.count
            }
        }

        private func keep(type: XCUIElement.ElementType, label: String, ancestor: String, inside: Bool, isLeaf: Bool, size: CGSize) -> Bool {
            switch type {
            case .staticText:
                // A button's own words are already in the button's label.
                return !label.isEmpty && !ancestor.contains(label)
            case .image:
                // A picture inside a button is the button's own, and one named like a symbol says nothing.
                return !label.isEmpty && !inside && !ancestor.contains(label) && !Observer.isSymbolName(label)
            case .other:
                return isLeaf && !label.isEmpty && size.width >= 8 && size.height >= 8 && !ancestor.contains(label)
            case .cell:
                return !label.isEmpty
            default:
                if Observer.headings.contains(type) {
                    return !label.isEmpty
                }
                // A nameless part of something that has a name adds nothing to it.
                return !(label.isEmpty && inside)
            }
        }

        /// When there is too much, what can be tapped stays and plain text goes first.
        func trimmed(to limit: Int) -> [PilotElement] {
            guard elements.count > limit else { return elements }
            var texts = max(limit - elements.filter { $0.type != "text" }.count, 0)
            let kept = elements.filter { element in
                guard element.type == "text" else { return true }
                texts -= 1
                return texts >= 0
            }
            return Array(kept.prefix(limit))
        }
    }

    /// label is cut to a length fit for a list. full is not, so that words inside a thing can be told to
    /// be a part of its own.
    private static func words(for node: XCUIElementSnapshot, type: XCUIElement.ElementType) -> (label: String, value: String?, full: String) {
        let raw = node.value.map { String(describing: $0) } ?? ""
        var full = clean(node.label, limit: 2000)
        if full.isEmpty { full = clean(node.title, limit: 2000) }
        if full.isEmpty, let placeholder = node.placeholderValue { full = clean(placeholder, limit: 2000) }
        if full.isEmpty, type == .staticText || type == .other { full = clean(raw, limit: 2000) }
        if full.isEmpty, type != .other, type != .cell, !isTypeName(node.identifier) { full = clean(node.identifier, limit: 2000) }
        let label = clean(full)

        var value: String?
        switch type {
        case .switch, .toggle, .checkBox, .radioButton:
            value = raw == "1" ? "on" : "off"
        case _ where editable.contains(type):
            let text = clean(raw, limit: 200)
            if !text.isEmpty, text != node.placeholderValue {
                value = text
            }
        case .slider, .stepper, .pickerWheel, .picker, .pageIndicator, .button, .cell, .popUpButton:
            let text = clean(raw)
            if !text.isEmpty, text != label {
                value = text
            }
        case .staticText, .other:
            // A display named for what it is, which holds what it shows: a calculator's, or a timer's.
            let text = clean(raw)
            if !text.isEmpty, !label.isEmpty, text != label {
                value = text
            }
        default:
            break
        }
        return (label, value, full)
    }

    /// Whether an identifier is the name of a class, which SwiftUI gives to a bar that has no title, and
    /// not a word meant for a person.
    private static func isTypeName(_ identifier: String) -> Bool {
        identifier.hasPrefix("_Tt") || identifier.hasPrefix("$s")
    }

    private static func clean(_ text: String, limit: Int = 80) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return flat.count > limit ? String(flat.prefix(limit - 1)) + "…" : flat
    }

    private static func hasKeyboardFocus(_ node: XCUIElementSnapshot) -> Bool {
        let selector = NSSelectorFromString("hasKeyboardFocus")
        guard let object = node as? NSObject, object.responds(to: selector) else { return false }
        return (object.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }
}
