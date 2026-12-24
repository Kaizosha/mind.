import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A conversation as words, to send somewhere. They are written out only when they are sent.
struct TalkWords: Transferable {
    let talk: Talk

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (words: TalkWords) in words.talk.text() })
    }
}

/// A conversation as a text file, to keep somewhere.
struct TalkFile: Transferable {
    let talk: Talk

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { file in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(file.talk.fileName)
            try Data(file.talk.text().utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

extension Talk.Line {
    @MainActor
    init(_ entry: Agent.Entry) {
        let kind: Kind = switch entry.kind {
        case .person: .person
        case .reply: .reply
        case .step: .step
        case .note: .note
        case .problem: .problem
        }
        self.init(kind: kind, text: entry.text)
    }
}

extension Agent.Entry {
    init(_ line: Talk.Line) {
        let kind: Kind = switch line.kind {
        case .person: .person
        case .reply: .reply
        case .step: .step
        case .note: .note
        case .problem: .problem
        }
        self.init(kind: kind, text: line.text)
    }
}
