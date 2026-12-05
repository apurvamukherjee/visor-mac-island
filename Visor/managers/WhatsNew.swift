import Defaults
import Foundation

/// After an update, the notch shows what's new, once: a line under the closed
/// notch at launch, then a card the first time it opens.
@MainActor
final class WhatsNew: ObservableObject {
    static let shared = WhatsNew()

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    /// The running version's notes, from the bundled CHANGELOG.md.
    static let notes: [ReleaseNotes.Note] = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return ReleaseNotes.notes(in: text, version: version)
    }()

    @Published private(set) var isPending = false

    private init() {}

    func checkAtLaunch(firstLaunch: Bool) {
        // A new install is welcomed by onboarding instead.
        guard !firstLaunch, let seen = Defaults[.lastSeenVersion] else {
            Defaults[.lastSeenVersion] = Self.version
            return
        }
        guard seen != Self.version, !Self.notes.isEmpty else { return }
        isPending = true
        ActivityCenter.shared.notify(title: String(localized: "New in Visor \(Self.version)"), subtitle: Self.notes.first?.headline,
                                     symbol: "sparkles", style: .info, sound: false)
    }

    func dismiss() {
        isPending = false
        Defaults[.lastSeenVersion] = Self.version
    }
}
