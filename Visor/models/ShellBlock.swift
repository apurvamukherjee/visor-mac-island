import Foundation

/// Visor's own lines in a shell startup file, kept between two markers so they
/// can be rewritten or taken out without touching anything else in the file.
enum ShellBlock {
    static let start = "# >>> visor >>>"
    static let end = "# <<< visor <<<"

    /// The lines between the markers, or none.
    static func lines(in text: String) -> [String] {
        let all = text.components(separatedBy: "\n")
        guard let first = all.firstIndex(of: start), let last = all[first...].firstIndex(of: end) else { return [] }
        return Array(all[(first + 1) ..< last])
    }

    /// The file without Visor's block (and the blank line written before it).
    static func outside(_ text: String) -> String {
        var all = text.components(separatedBy: "\n")
        guard let first = all.firstIndex(of: start), let last = all[first...].firstIndex(of: end) else { return text }
        let from = first > 0 && all[first - 1].isEmpty ? first - 1 : first
        all.removeSubrange(from ... last)
        return all.joined(separator: "\n")
    }

    /// The file with Visor's block set to `lines`, appended at the end; no lines takes the block out.
    static func replacing(in text: String, with lines: [String]) -> String {
        let rest = outside(text)
        guard !lines.isEmpty else { return rest }
        let body = rest.isEmpty || rest.hasSuffix("\n") ? rest : rest + "\n"
        return body + "\n" + ([start] + lines + [end]).joined(separator: "\n") + "\n"
    }
}
