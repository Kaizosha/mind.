import Foundation

/// A conversation as it is kept: what was said and done, in order, and when.
struct Talk: Codable, Identifiable, Equatable, Sendable {
    /// One thing said or done.
    struct Line: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable {
            case person
            case reply
            /// Something done on the phone.
            case step
            case note
            case problem
        }

        var kind: Kind
        var text: String

        init(kind: Kind, text: String) {
            self.kind = kind
            self.text = text
        }

        // A kind that a later build wrote and this one does not know is read as a note, and the file is kept.
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            kind = Kind(rawValue: try values.decode(String.self, forKey: .kind)) ?? .note
            text = try values.decode(String.self, forKey: .text)
        }
    }

    var id: UUID
    /// The name the person gave it. Empty until they do, and until then it is called by what was first asked.
    var name: String
    var began: Date
    /// When something was last said or done in it. Naming it and pinning it do not count.
    var changed: Date
    var pinned: Bool
    /// The model that answered last.
    var model: String
    var lines: [Line]

    init(id: UUID = UUID(), name: String = "", began: Date = Date(), changed: Date? = nil, pinned: Bool = false, model: String = "", lines: [Line] = []) {
        self.id = id
        self.name = name
        self.began = began
        self.changed = changed ?? began
        self.pinned = pinned
        self.model = model
        self.lines = lines
    }

    // A file written by an earlier build may lack what was added since.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        began = try values.decodeIfPresent(Date.self, forKey: .began) ?? Date()
        changed = try values.decodeIfPresent(Date.self, forKey: .changed) ?? began
        pinned = try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        model = try values.decodeIfPresent(String.self, forKey: .model) ?? ""
        lines = try values.decodeIfPresent([Line].self, forKey: .lines) ?? []
    }
}

extension Talk {
    static let untitled = "New Conversation"

    /// What it is called: its name, or else what was first asked.
    var title: String {
        let name = name.trimmed
        if !name.isEmpty {
            return name
        }
        let first = lines.first { $0.kind == .person }?.text.onOneLine ?? ""
        return first.isEmpty ? Self.untitled : first.clipped(to: 80)
    }

    /// The last thing it said, for a glance: the answer, or what went wrong.
    var preview: String {
        let last = lines.last { $0.kind == .reply || $0.kind == .problem }
        return (last?.text.onOneLine ?? "").clipped(to: 200)
    }

    /// How many things were done on the phone.
    var steps: Int {
        lines.count { $0.kind == .step }
    }

    /// How many things the person asked.
    var asked: Int {
        lines.count { $0.kind == .person }
    }

    /// Whether the last piece of work came to nothing.
    var endedInTrouble: Bool {
        lines.last { $0.kind != .note }?.kind == .problem
    }

    /// Whether every one of these words is in its name or in what was said. Case and accents do not count.
    func matches(_ words: String) -> Bool {
        let wanted = words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !wanted.isEmpty else { return true }
        let said = [name] + lines.filter { $0.kind == .person || $0.kind == .reply }.map(\.text)
        return wanted.allSatisfy { word in
            said.contains { $0.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// The whole of it as plain text, to share or to keep somewhere else.
    func text(dated format: Date.FormatStyle = .dateTime.year().month().day().hour().minute()) -> String {
        var out = [title, began.formatted(format), ""]
        for line in lines {
            switch line.kind {
            case .person:
                out.append("You: " + line.text)
            case .reply:
                out.append("mind.: " + line.text)
                out.append("")
            case .step:
                out.append("    → " + line.text)
            case .note:
                out.append("    (" + line.text + ")")
            case .problem:
                out.append("mind. could not: " + line.text)
                out.append("")
            }
        }
        while out.last == "" {
            out.removeLast()
        }
        return out.joined(separator: "\n") + "\n"
    }

    /// A name a file of it can have.
    var fileName: String {
        let safe = title.clipped(to: 60).map { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" ? $0 : " " }
        let words = String(safe).split(separator: " ").joined(separator: " ")
        return (words.isEmpty ? "Conversation" : words) + ".txt"
    }
}

extension String {
    /// The text with its line breaks and runs of spaces made single spaces.
    var onOneLine: String {
        split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
