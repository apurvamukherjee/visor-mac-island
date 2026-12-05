import AppKit
import ApplicationServices
import Defaults

/// What you were looking at when you pressed the capture shortcut.
enum CaptureContext: Equatable {
    case link(URL)
    case file(URL)
    case text(String)

    var label: String {
        switch self {
        case .link(let url): (url.host() ?? "") + url.path()
        case .file(let url): url.lastPathComponent
        case .text(let text): "“\(text.trimmingCharacters(in: .whitespacesAndNewlines))”"
        }
    }

    var symbol: String {
        switch self {
        case .link: "link"
        case .file: "doc"
        case .text: "text.quote"
        }
    }

    /// How it's kept in the task's notes, where the row's link button finds a URL.
    var note: String {
        switch self {
        case .link(let url): url.absoluteString
        case .file(let url): url.isFileURL ? url.path : url.absoluteString
        case .text(let text): text
        }
    }
}

/// The capture shortcut: the notch opens with a field to type a task into,
/// with whatever you were looking at attached, without leaving your app.
@MainActor
final class QuickCapture: ObservableObject {
    static let shared = QuickCapture()

    struct Session: Equatable {
        let id = UUID()
        var context: [CaptureContext] = []
        let appName: String?
    }

    @Published private(set) var session: Session?
    /// The task just added, for Undo, until the notch closes.
    @Published private(set) var added: TodoItem?

    /// Gives the notch window keyboard focus, or takes it back; set by the app delegate.
    var setKeyboardFocus: ((Bool) -> Void)?
    var closeNotch: (() -> Void)?
    /// Opens capture on the notch under the pointer, as the shortcut does; set by the app delegate.
    var launch: (() -> Void)?
    private var previousApp: NSRunningApplication?
    private var finishTask: Task<Void, Never>?

    private static let chromiumBrowsers: Set<String> = [
        "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser", "com.vivaldi.Vivaldi",
    ]

    private init() {}

    var isActive: Bool { session != nil }

    func requestFromMenu() {
        launch?()
    }

    func begin() {
        finishTask?.cancel()
        added = nil
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : front
        var session = Session(appName: previousApp?.localizedName)
        if let app = previousApp {
            session.context = Self.accessibilityContext(pid: app.processIdentifier)
        }
        self.session = session
        setKeyboardFocus?(true)
        if let app = previousApp, let bundleID = app.bundleIdentifier, Defaults[.captureBrowserPage] {
            fetchBrowserURL(bundleID: bundleID, for: session.id)
        }
    }

    func drop(_ context: CaptureContext) {
        session?.context.removeAll { $0 == context }
    }

    /// Saves the task. Returns false when there's nothing to save.
    @discardableResult
    func commit(_ text: String, openTasks: Bool) -> Bool {
        guard let session else { return false }
        let notes = session.context.map(\.note).joined(separator: "\n")
        guard let item = CommandCenter.shared.addTask(text, notes: notes.isEmpty ? nil : notes) else { return false }
        added = item
        if openTasks {
            end()
            TasksWindowController.shared.showWindow()
        } else {
            // Long enough to read "Added" and reach Undo.
            finishTask = Task { [weak self] in
                guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
                self?.end()
            }
        }
        return true
    }

    func undo() {
        guard let added else { return }
        Defaults[.todos].removeAll { $0.id == added.id }
        self.added = nil
        finishTask?.cancel()
    }

    func end() {
        finishTask?.cancel()
        guard session != nil else { return }
        session = nil
        added = nil
        setKeyboardFocus?(false)
        closeNotch?()
        previousApp?.activate()
        previousApp = nil
    }

    // MARK: - Context

    /// The selected text and the open document, read through Accessibility,
    /// which Visor has when the HUDs are on. Without it, there's simply none.
    private static func accessibilityContext(pid: pid_t) -> [CaptureContext] {
        guard AXIsProcessTrusted() else { return [] }
        let app = AXUIElementCreateApplication(pid)
        var found: [CaptureContext] = []
        if let window: AXUIElement = attribute(app, kAXFocusedWindowAttribute),
           let document: String = attribute(window, kAXDocumentAttribute),
           let url = URL(string: document) {
            found.append(url.isFileURL ? .file(url) : .link(url))
        }
        if let focused: AXUIElement = attribute(app, kAXFocusedUIElementAttribute),
           let selected: String = attribute(focused, kAXSelectedTextAttribute) {
            let text = selected.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { found.append(.text(String(text.prefix(2000)))) }
        }
        return found
    }

    private static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    /// The front tab's address, from Safari or a Chromium browser. Asked off the
    /// main thread: the first time, macOS asks whether Visor may, and waits.
    private func fetchBrowserURL(bundleID: String, for sessionID: UUID) {
        let script: String
        if bundleID == "com.apple.Safari" {
            script = "tell application id \"com.apple.Safari\" to get URL of front document"
        } else if Self.chromiumBrowsers.contains(bundleID) {
            script = "tell application id \"\(bundleID)\" to get URL of active tab of front window"
        } else {
            return
        }
        Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard process.terminationStatus == 0, let url = URL(string: output), url.scheme?.hasPrefix("http") == true else { return }
            await MainActor.run {
                let capture = QuickCapture.shared
                guard capture.session?.id == sessionID, capture.session?.context.contains(.link(url)) == false else { return }
                capture.session?.context.insert(.link(url), at: 0)
            }
        }
    }
}
