import Foundation
import Observation

/// The conversations kept on this device, and the one place they are read and written. Each is a file of
/// its own, so that a long history costs nothing when one conversation changes.
@MainActor
@Observable
final class Library {
    /// Every kept conversation, in no order. Shelving puts them in one.
    private(set) var talks: [Talk] = [] {
        didSet { plain = [:] }
    }
    /// The words of each conversation, plain. They are made when a search first wants them, and a search
    /// goes through them all again at every letter that is typed.
    @ObservationIgnored private var plain: [UUID: String] = [:]
    /// Whether what was kept has been read.
    private(set) var isOpen = false

    @ObservationIgnored private let files: Files?
    @ObservationIgnored private var opening: Task<Void, Never>?
    /// File work goes out one piece at a time, in the order it was asked for.
    @ObservationIgnored private var last: Task<Void, Never>?
    /// Called with the conversations whenever they change, for what is kept of them elsewhere, such as the
    /// system's search.
    @ObservationIgnored var changed: ([Talk]) -> Void = { _ in }

    /// - Parameter folder: Where they are kept. With none they last as long as the app runs.
    init(folder: URL?, holding talks: [Talk] = []) {
        files = folder.map { Files(folder: $0) }
        self.talks = talks
        isOpen = folder == nil
    }

    /// Where the app keeps them.
    static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Conversations", isDirectory: true)
    }

    /// Reads what was kept, once however often it is asked.
    @discardableResult
    func open() -> Task<Void, Never> {
        if let opening {
            return opening
        }
        let task = Task { [weak self, files] in
            let read = await files?.all() ?? []
            guard let self else { return }
            if !Task.isCancelled {
                // Anything kept while the reading went on is newer than its file.
                let here = Set(self.talks.map(\.id))
                self.talks += read.filter { !here.contains($0.id) }
            }
            self.isOpen = true
            self.changed(self.talks)
        }
        opening = task
        return task
    }

    subscript(id: UUID) -> Talk? {
        talks.first { $0.id == id }
    }

    /// The conversations with every one of these words in their name or in what was said in them. Case and
    /// accents do not count.
    func matching(_ search: String) -> [Talk] {
        let wanted = search.plain.split(whereSeparator: \.isWhitespace)
        return talks.filter { talk in
            let words = plain[talk.id] ?? talk.words.plain
            plain[talk.id] = words
            return wanted.allSatisfy { words.range(of: $0, options: .literal) != nil }
        }
    }

    /// Keeps this conversation as it stands, in place of what was kept of it before.
    func keep(_ talk: Talk) {
        if let index = talks.firstIndex(where: { $0.id == talk.id }) {
            guard talks[index] != talk else { return }
            talks[index] = talk
        } else {
            talks.append(talk)
        }
        send { await $0.write(talk) }
        changed(talks)
    }

    /// Gives it a name. An empty one gives it back the name it had from what was first asked.
    func rename(_ id: UUID, to name: String) {
        guard var talk = self[id] else { return }
        talk.name = name.trimmed.clipped(to: 120)
        keep(talk)
    }

    func pin(_ id: UUID, _ pinned: Bool) {
        guard var talk = self[id] else { return }
        talk.pinned = pinned
        keep(talk)
    }

    func remove(_ ids: Set<UUID>) {
        guard talks.contains(where: { ids.contains($0.id) }) else { return }
        talks.removeAll { ids.contains($0.id) }
        send { files in
            for id in ids {
                await files.remove(id)
            }
        }
        changed(talks)
    }

    func removeAll() {
        // What is still being read is deleted with the rest, and does not come back when the reading ends.
        opening?.cancel()
        talks = []
        send { await $0.removeAll() }
        changed(talks)
    }

    /// How much room they take on this device, in bytes.
    func size() async -> Int {
        await settled()
        return await files?.size() ?? 0
    }

    /// Waits until everything asked for so far is on the disk.
    func settled() async {
        await last?.value
    }

    private func send(_ work: @escaping @Sendable (Files) async -> Void) {
        guard let files else { return }
        let before = last
        last = Task {
            await before?.value
            await work(files)
        }
    }
}

/// The files themselves, read and written away from the main actor.
private actor Files {
    private let folder: URL

    init(folder: URL) {
        self.folder = folder
    }

    func all() -> [Talk] {
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        return found.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? decoder.decode(Talk.self, from: data)
        }
    }

    func write(_ talk: Talk) {
        guard let data = try? JSONEncoder().encode(talk) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A session goes on from the Lock Screen, so a conversation is written while the iPhone is locked too.
        try? data.write(to: url(talk.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }

    func size() -> Int {
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return found.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    private func url(_ id: UUID) -> URL {
        folder.appendingPathComponent(id.uuidString + ".json")
    }
}
