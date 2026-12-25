import Foundation

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The text without case and accents, for finding words in it.
    var plain: String { folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    /// The text cut to a length a line can show, with a mark where it was cut.
    func clipped(to limit: Int) -> String {
        count <= limit ? self : String(prefix(max(limit - 1, 0))) + "…"
    }
}
