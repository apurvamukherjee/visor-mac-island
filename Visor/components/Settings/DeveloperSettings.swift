import Defaults
import SwiftUI

/// Settings › Developer: the `visor` tool, agent connectors and the Dev tab.
struct DeveloperSettings: View {
    @Default(.devTab) private var devTab
    @State private var toolLink = AgentConnectors.installedLink
    @State private var claude = AgentConnectors.isClaudeConnected
    @State private var codex = AgentConnectors.isCodexConnected
    @State private var codexLine: String?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .devTab) {
                    Text("Dev tab in the notch")
                    Text("Builds, coding agents and the servers running on localhost, beside Home and Shelf.")
                }
                .settingAnchor("devTab")
            }

            Section {
                LabeledContent {
                    if toolLink != nil {
                        Button("Remove") { act { try AgentConnectors.uninstallTool() } }
                    } else {
                        Button("Install") { act { try AgentConnectors.installTool() } }
                    }
                } label: {
                    Text("visor command")
                    Text(toolLink.map { "Installed at \($0.path)" } ?? "Lets scripts and agents talk to the notch.")
                }
                if let toolLink, !AgentConnectors.isOnPath {
                    snippet("export PATH=\"\(toolLink.deletingLastPathComponent().path):$PATH\"",
                            caption: "Add this to your ~/.zshrc so your shell finds it:")
                }
                snippet("visor run -- npm test", caption: "Show a command's progress, and how it ended, in the notch:")
            } header: {
                Text("Command line")
            } footer: {
                Text("Also: visor notify, visor progress, visor timer, visor task. Run visor help for the rest.")
            }

            Section {
                connector("Claude Code", connected: claude,
                          detail: "Shows when Claude is working, needs your permission, or is done. Adds hooks to ~/.claude/settings.json and keeps a backup.",
                          connect: { try AgentConnectors.connectClaude() },
                          disconnect: { try AgentConnectors.disconnectClaude() })
                connector("Codex", connected: codex,
                          detail: "Shows when a Codex turn finishes. Adds a notify line to ~/.codex/config.toml.",
                          connect: {
                              if case let .needsManualEdit(line) = try AgentConnectors.connectCodex() { codexLine = line }
                          },
                          disconnect: { try AgentConnectors.disconnectCodex() })
                if let codexLine {
                    snippet(codexLine, caption: "Codex already runs a notify program. To use Visor instead, replace that line with:")
                }
                snippet("visor agent generic working --id my-agent", caption: "Any other agent: send working, waiting, done or end.")
            } header: {
                Text("Coding agents")
            }

            if let error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private func connector(_ name: String, connected: Bool, detail: String,
                           connect: @escaping () throws -> Void, disconnect: @escaping () throws -> Void) -> some View {
        LabeledContent {
            Button(connected ? "Disconnect" : "Connect") { act(connected ? disconnect : connect) }
        } label: {
            HStack(spacing: 6) {
                Text(name)
                if connected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        .accessibilityLabel("Connected")
                }
            }
            Text(detail)
        }
    }

    private func snippet(_ code: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(caption).font(.callout).foregroundStyle(.secondary)
            HStack {
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(2)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("Copy")
                .accessibilityLabel("Copy")
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary.opacity(0.6)))
        }
    }

    private func act(_ change: () throws -> Void) {
        do {
            try change()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        toolLink = AgentConnectors.installedLink
        claude = AgentConnectors.isClaudeConnected
        codex = AgentConnectors.isCodexConnected
    }
}
