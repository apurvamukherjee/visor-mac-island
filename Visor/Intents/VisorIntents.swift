import AppIntents

// Shortcuts, Siri and Spotlight actions. Each one is a VisorCommand, run the
// same way as a `visor://` link or the `visor` tool.

enum VisorTabOption: String, AppEnum {
    case home, shelf, dev

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Visor Tab"
    static let caseDisplayRepresentations: [VisorTabOption: DisplayRepresentation] = [
        .home: "Home", .shelf: "Shelf", .dev: "Dev",
    ]
}

enum NotifyStyleOption: String, AppEnum {
    case info, success, error

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Style"
    static let caseDisplayRepresentations: [NotifyStyleOption: DisplayRepresentation] = [
        .info: "Info", .success: "Success", .error: "Error",
    ]
}

struct StartTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Timer"
    static let description = IntentDescription("Starts a countdown in the notch.")

    @Parameter(title: "Minutes", default: 25, inclusiveRange: (1, 600))
    var minutes: Int

    static var parameterSummary: some ParameterSummary { Summary("Start a \(\.$minutes) minute timer") }

    @MainActor
    func perform() async throws -> some IntentResult {
        CommandCenter.shared.run(.timer(minutes: minutes))
        return .result()
    }
}

struct CancelTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Cancel Timer"

    @MainActor
    func perform() async throws -> some IntentResult {
        CommandCenter.shared.run(.timer(minutes: nil))
        return .result()
    }
}

struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Task"
    static let description = IntentDescription("Adds a task to Visor. Dates and priority are read from the text, as in “call the bank tomorrow 5pm !!”.")

    @Parameter(title: "Task")
    var text: String

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$text) to Visor") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let item = CommandCenter.shared.addTask(text) else {
            return .result(dialog: "There was nothing to add.")
        }
        return .result(dialog: "Added “\(item.title)”.")
    }
}

struct OpenVisorIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Visor"
    static let description = IntentDescription("Opens the notch on a tab.")

    @Parameter(title: "Tab", default: .home)
    var tab: VisorTabOption

    @MainActor
    func perform() async throws -> some IntentResult {
        CommandCenter.shared.run(.open(tab: VisorCommand.Tab(rawValue: tab.rawValue) ?? .home))
        return .result()
    }
}

struct ShowPeekIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Now Playing"
    static let description = IntentDescription("Shows the song's title under the notch for a moment.")

    @MainActor
    func perform() async throws -> some IntentResult {
        CommandCenter.shared.run(.peek)
        return .result()
    }
}

struct JoinNextMeetingIntent: AppIntent {
    static let title: LocalizedStringResource = "Join Next Call"
    static let description = IntentDescription("Opens the Zoom, Meet, Teams or Webex link of your next call.")

    @MainActor
    func perform() async throws -> some IntentResult {
        CommandCenter.shared.run(.joinMeeting)
        return .result()
    }
}

struct NotifyIntent: AppIntent {
    static let title: LocalizedStringResource = "Show in Notch"
    static let description = IntentDescription("Shows a line of text under the notch for a few seconds.")

    @Parameter(title: "Text")
    var text: String

    @Parameter(title: "Style", default: .info)
    var style: NotifyStyleOption

    @Parameter(title: "Play Sound", default: false)
    var sound: Bool

    static var parameterSummary: some ParameterSummary { Summary("Show \(\.$text) in the notch") { \.$style; \.$sound } }

    @MainActor
    func perform() async throws -> some IntentResult {
        CommandCenter.shared.run(.notify(title: String(text.prefix(VisorCommand.maxText)), subtitle: nil, symbol: nil,
                                         style: VisorCommand.Style(rawValue: style.rawValue) ?? .info, sound: sound))
        return .result()
    }
}

struct SetProgressIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Progress"
    static let description = IntentDescription("Fills a ring beside the notch. Send 1 when it's done.")

    @Parameter(title: "Name", default: "Shortcut")
    var name: String

    @Parameter(title: "Progress", default: 0.5, inclusiveRange: (0, 1))
    var value: Double

    @MainActor
    func perform() async throws -> some IntentResult {
        CommandCenter.shared.run(.progress(id: name, progress: value >= 1 ? .done : .value(value), title: name))
        return .result()
    }
}

struct VisorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTimerIntent(), phrases: ["Start a timer in \(.applicationName)"],
                    shortTitle: "Start Timer", systemImageName: "timer")
        AppShortcut(intent: AddTaskIntent(), phrases: ["Add a task in \(.applicationName)"],
                    shortTitle: "Add Task", systemImageName: "checklist")
        AppShortcut(intent: JoinNextMeetingIntent(), phrases: ["Join my next call with \(.applicationName)"],
                    shortTitle: "Join Next Call", systemImageName: "video.fill")
        AppShortcut(intent: OpenVisorIntent(), phrases: ["Open \(.applicationName)"],
                    shortTitle: "Open Visor", systemImageName: "rectangle.topthird.inset.filled")
    }
}
