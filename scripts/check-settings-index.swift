// Run from the repo root:
//   swiftc -parse-as-library scripts/check-settings-index.swift -o /tmp/check-settings-index \
//     && /tmp/check-settings-index
//
// Settings search finds rows through SettingsIndex. Each entry's row must
// still carry `.settingAnchor("<id>")` and its title, in the same file, so a
// renamed or removed row fails here instead of leaving a dead search result.

import Foundation

@main
enum CheckSettingsIndex {
    static func main() throws {
        let folder = URL(fileURLWithPath: "Visor/components/Settings")
        let index = try String(contentsOf: folder.appendingPathComponent("SettingsIndex.swift"), encoding: .utf8)
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "SettingsIndex.swift" }
        let sources = try files.map { try String(contentsOf: $0, encoding: .utf8) }

        let entry = try NSRegularExpression(pattern: #"SettingEntry\(id: "(\w+)", title: "([^"]+)""#)
        let matches = entry.matches(in: index, range: NSRange(index.startIndex..., in: index))
        precondition(matches.count > 20, "the index looks empty")

        var problems: [String] = []
        var anchored = Set<String>()
        for match in matches {
            let id = String(index[Range(match.range(at: 1), in: index)!])
            let title = String(index[Range(match.range(at: 2), in: index)!])
            anchored.insert(id)
            let found = sources.contains { $0.contains(".settingAnchor(\"\(id)\")") && $0.contains("\"\(title)\"") }
            if !found { problems.append("\(id): no row with .settingAnchor(\"\(id)\") and the title \"\(title)\"") }
        }

        // And the other way: an anchor with no entry can't be searched for.
        let anchor = try NSRegularExpression(pattern: #"\.settingAnchor\("(\w+)"\)"#)
        for source in sources {
            for match in anchor.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                let id = String(source[Range(match.range(at: 1), in: source)!])
                if !anchored.contains(id) { problems.append("\(id): anchored but missing from SettingsIndex") }
            }
        }

        if !problems.isEmpty {
            problems.forEach { print("settings index: \($0)") }
            exit(1)
        }
        print("settings index: \(matches.count) rows checked")
    }
}
