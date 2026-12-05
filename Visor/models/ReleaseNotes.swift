import Foundation

// Foundation only, so scripts/check-release-notes.swift can compile it alone.

/// A release's notes, read from the CHANGELOG.md bundled with the app (the
/// same file and split the website's release.ts uses).
enum ReleaseNotes {
    struct Note: Equatable, Hashable {
        /// The bold lead: "An alert when a timer ends".
        let headline: String
        let detail: String
    }

    static func notes(in changelog: String, version: String) -> [Note] {
        guard let section = changelog.components(separatedBy: "\n## ").first(where: { $0.hasPrefix(version + " ") }) else { return [] }
        return section.split(separator: "\n").compactMap { line in
            guard line.hasPrefix("- ") else { return nil }
            let text = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("**"), let close = text.range(of: "**", range: text.index(text.startIndex, offsetBy: 2)..<text.endIndex) else {
                return Note(headline: text, detail: "")
            }
            var headline = String(text[text.index(text.startIndex, offsetBy: 2)..<close.lowerBound])
            if headline.hasSuffix(".") { headline.removeLast() }
            return Note(headline: headline, detail: text[close.upperBound...].trimmingCharacters(in: .whitespaces))
        }
    }
}
