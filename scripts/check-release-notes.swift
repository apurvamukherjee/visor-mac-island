// Run from the repo root:
//   swiftc -parse-as-library Visor/models/ReleaseNotes.swift scripts/check-release-notes.swift -o /tmp/check-release-notes \
//     && /tmp/check-release-notes

import Foundation

@main
enum CheckReleaseNotes {
    static func main() throws {
        let sample = """
        # Changelog

        ## 4.0.0 (build 80) · 2026-12-20

        - **A Dev tab.** Servers and agents.
        - Plain line without a lead.

        ## 3.18.2 (build 71) · 2026-12-05

        - **Older.** Not this one.
        """
        let notes = ReleaseNotes.notes(in: sample, version: "4.0.0")
        precondition(notes == [
            .init(headline: "A Dev tab", detail: "Servers and agents."),
            .init(headline: "Plain line without a lead.", detail: ""),
        ])
        precondition(ReleaseNotes.notes(in: sample, version: "4.0").isEmpty, "a version prefix isn't a match")
        precondition(ReleaseNotes.notes(in: sample, version: "9.9.9").isEmpty)

        // The real file has a section for the version project.yml ships.
        let project = try String(contentsOfFile: "project.yml", encoding: .utf8)
        let version = project.components(separatedBy: "MARKETING_VERSION: \"")[1].components(separatedBy: "\"")[0]
        let changelog = try String(contentsOfFile: "CHANGELOG.md", encoding: .utf8)
        precondition(!ReleaseNotes.notes(in: changelog, version: version).isEmpty, "CHANGELOG.md has no notes for \(version)")
        print("release notes checks passed")
    }
}
