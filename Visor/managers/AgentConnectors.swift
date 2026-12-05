import Defaults
import Foundation

struct ConnectorError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Puts the `visor` tool on the PATH and wires coding agents to it. Every
/// change to someone's config is additive, backed up first, and undoable.
@MainActor
enum AgentConnectors {
    // MARK: - Command-line tool

    static var helperURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/visor")
    }

    /// Where `visor` goes: /usr/local/bin when it's writable (on every PATH),
    /// else ~/.local/bin.
    static var linkURL: URL {
        let shared = URL(fileURLWithPath: "/usr/local/bin")
        if FileManager.default.isWritableFile(atPath: shared.path) { return shared.appendingPathComponent("visor") }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/visor")
    }

    /// The installed link, if one points at this Visor.
    static var installedLink: URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates = [URL(fileURLWithPath: "/usr/local/bin/visor"), home.appendingPathComponent(".local/bin/visor")]
        return candidates.first { link in
            (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) == helperURL.path
        }
    }

    static var isOnPath: Bool {
        guard let link = installedLink else { return false }
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        // A GUI app's PATH is launchd's, not the shell's; ~/.local/bin is only known to be on it if it shows here.
        return link.deletingLastPathComponent().path == "/usr/local/bin" || path.split(separator: ":").contains { $0 == link.deletingLastPathComponent().path }
    }

    @discardableResult
    static func installTool() throws -> URL {
        if let installedLink { return installedLink }
        guard FileManager.default.isExecutableFile(atPath: helperURL.path) else {
            throw ConnectorError("This build of Visor doesn't include the visor tool.")
        }
        let link = linkURL
        let manager = FileManager.default
        try manager.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        if (try? manager.destinationOfSymbolicLink(atPath: link.path)) != nil {
            try manager.removeItem(at: link)
        } else if manager.fileExists(atPath: link.path) {
            throw ConnectorError("\(link.path) already exists and isn't Visor's. Move it, then try again.")
        }
        try manager.createSymbolicLink(at: link, withDestinationURL: helperURL)
        Defaults[.devTab] = true
        return link
    }

    static func uninstallTool() throws {
        guard let installedLink else { return }
        try FileManager.default.removeItem(at: installedLink)
    }

    // MARK: - Claude Code

    static var claudeSettings: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    /// Which hook says what to the notch (see `visor agent claude`).
    static let claudeEvents = ["UserPromptSubmit", "PostToolUse", "Notification", "Stop", "SessionEnd"]
    private static let marker = "agent claude"

    static var isClaudeConnected: Bool {
        guard let hooks = (try? readJSON(claudeSettings))?["hooks"] as? [String: Any] else { return false }
        return claudeEvents.allSatisfy { contains(hooks[$0]) }
    }

    /// Adds one hook per event, beside whatever hooks are already there.
    static func connectClaude() throws {
        let tool = try installTool()
        var settings = try readJSON(claudeSettings) ?? [:]
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        let command = "\(shellQuoted(tool.path)) agent claude"
        for event in claudeEvents where !contains(hooks[event]) {
            var groups = hooks[event] as? [[String: Any]] ?? []
            groups.append(["hooks": [["type": "command", "command": command, "timeout": 5]]])
            hooks[event] = groups
        }
        settings["hooks"] = hooks
        try writeJSON(settings, to: claudeSettings)
        Defaults[.devTab] = true
    }

    static func disconnectClaude() throws {
        guard var settings = try readJSON(claudeSettings), var hooks = settings["hooks"] as? [String: Any] else { return }
        for event in claudeEvents {
            guard let groups = hooks[event] as? [[String: Any]] else { continue }
            let kept = groups.compactMap { group -> [String: Any]? in
                var group = group
                let commands = (group["hooks"] as? [[String: Any]] ?? []).filter { !(($0["command"] as? String) ?? "").contains(marker) }
                if commands.isEmpty { return nil }
                group["hooks"] = commands
                return group
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        settings["hooks"] = hooks.isEmpty ? nil : hooks
        try writeJSON(settings, to: claudeSettings)
    }

    private static func contains(_ event: Any?) -> Bool {
        (event as? [[String: Any]] ?? []).contains { group in
            (group["hooks"] as? [[String: Any]] ?? []).contains { (($0["command"] as? String) ?? "").contains(marker) }
        }
    }

    // MARK: - Codex

    static var codexConfig: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/config.toml")
    }

    static func codexLine(tool: URL) -> String {
        "notify = [\"\(tool.path)\", \"agent\", \"codex\"]"
    }

    static var isCodexConnected: Bool {
        guard let text = try? String(contentsOf: codexConfig, encoding: .utf8) else { return false }
        return text.contains("\"agent\", \"codex\"")
    }

    enum CodexResult { case connected, needsManualEdit(line: String) }

    /// Codex takes one `notify` program. When there's already one, it's theirs:
    /// hand back the line to paste rather than replace it.
    static func connectCodex() throws -> CodexResult {
        let tool = try installTool()
        let line = codexLine(tool: tool)
        let text = (try? String(contentsOf: codexConfig, encoding: .utf8)) ?? ""
        if text.contains("\"agent\", \"codex\"") { return .connected }
        if text.split(separator: "\n").contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("notify") }) {
            return .needsManualEdit(line: line)
        }
        try backup(codexConfig)
        // A top-level key must come before the first [table], so it goes first.
        try FileManager.default.createDirectory(at: codexConfig.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (line + "\n" + text).write(to: codexConfig, atomically: true, encoding: .utf8)
        Defaults[.devTab] = true
        return .connected
    }

    static func disconnectCodex() throws {
        guard let text = try? String(contentsOf: codexConfig, encoding: .utf8) else { return }
        let kept = text.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.contains("\"agent\", \"codex\"") }
        try kept.joined(separator: "\n").write(to: codexConfig, atomically: true, encoding: .utf8)
    }

    // MARK: - Files

    private static func readJSON(_ url: URL) throws -> [String: Any]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        if data.isEmpty { return [:] }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ConnectorError("\(url.path) isn't a JSON object, so it was left alone.")
        }
        return object
    }

    private static func writeJSON(_ object: [String: Any], to url: URL) throws {
        try backup(url)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .withoutEscapingSlashes])
        try data.write(to: url, options: .atomic)
    }

    /// The file as it was before Visor first touched it, beside it.
    private static func backup(_ url: URL) throws {
        let copy = url.appendingPathExtension("visor-backup")
        let manager = FileManager.default
        guard manager.fileExists(atPath: url.path), !manager.fileExists(atPath: copy.path) else { return }
        try manager.copyItem(at: url, to: copy)
    }

    private static func shellQuoted(_ path: String) -> String {
        path.contains(" ") ? "'\(path.replacingOccurrences(of: "'", with: "'\\''"))'" : path
    }
}
