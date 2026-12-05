import Foundation

// Foundation only, so scripts/check-cliptext.swift can compile it alone.

/// How the shelf reads and rewrites copied text.
enum ClipText {
    /// A web link on its own, not a sentence that happens to hold one.
    static func link(in text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host() != nil else { return nil }
        return url
    }

    // ponytail: a few cheap signals, not a parser. A one-line shell command
    // reads as prose; set it in mono by hand if that ever matters.
    /// Set in monospace on the shelf: indented lines, code punctuation or keywords.
    static func looksLikeCode(_ text: String) -> Bool {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        if lines.count >= 2, lines.contains(where: { $0.hasPrefix("  ") || $0.hasPrefix("\t") }) { return true }
        let markers = ["=>", "->", "::", "func ", "const ", "let ", "def ", "#include", "import ", "</", "();", "{\n"]
        if markers.contains(where: text.contains) { return true }
        let symbols = text.filter { "{}();=<>[]".contains($0) }.count
        return text.count > 12 && Double(symbols) / Double(text.count) > 0.08
    }

    /// `[example.com/path](https://example.com/path)`.
    static func markdownLink(_ url: URL) -> String {
        var title = (url.host() ?? url.absoluteString) + url.path()
        if title.hasSuffix("/") { title.removeLast() }
        if title.hasPrefix("www.") { title.removeFirst(4) }
        return "[\(title)](\(url.absoluteString))"
    }

    static func codeBlock(_ text: String) -> String {
        "```\n" + text + (text.hasSuffix("\n") ? "" : "\n") + "```"
    }
}
