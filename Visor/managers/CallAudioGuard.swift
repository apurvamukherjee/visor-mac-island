import AppKit
import Combine
import Defaults

enum CallPause: String, CaseIterable, Defaults.Serializable {
    case off
    /// When a calendar call is on, or a call app is in use.
    case calls
    case anyApp

    var label: String {
        switch self {
        case .off: "Off"
        case .calls: "During calls"
        case .anyApp: "Whenever an app uses it"
        }
    }
}

/// Pauses the music when a call takes the microphone, and plays it again
/// once the call is over. Music you start yourself mid-call is left alone.
@MainActor
final class CallAudioGuard {
    static let shared = CallAudioGuard()

    /// Apps whose microphone use is a call. Zoom, Teams and Webex only take the mic in one.
    private static let callApps: Set<String> = ["us.zoom.xos", "com.microsoft.teams2", "com.microsoft.teams", "Cisco-Systems.Spark"]
    /// These hold the mic for other things too, so only count while in front.
    private static let frontCallApps: Set<String> = ["com.apple.FaceTime", "com.tinyspeck.slackmacgap", "com.hnc.Discord"]
    /// A mic that blinks off for a moment (a device switch, a mute) isn't the end of the call.
    private static let resumeDelay: Duration = .seconds(5)

    private var pausedByVisor = false
    private var resumeTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []

    private init() {}

    func start() {
        PrivacyMonitor.shared.$micInUse
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] inUse in self?.micChanged(inUse) }
            .store(in: &cancellables)
        MusicManager.shared.$isPlaying
            .removeDuplicates()
            .sink { [weak self] playing in
                // Played by hand during the call: it's theirs now.
                if playing, PrivacyMonitor.shared.micInUse { self?.pausedByVisor = false }
            }
            .store(in: &cancellables)
    }

    private func micChanged(_ inUse: Bool) {
        let mode = Defaults[.callPause]
        guard mode != .off else { return }
        let music = MusicManager.shared
        if inUse {
            resumeTask?.cancel()
            guard music.isPlaying, !pausedByVisor, mode == .anyApp || isInCall() else { return }
            music.togglePlay()
            pausedByVisor = true
            ActivityCenter.shared.notify(title: String(localized: "Paused for your call"), subtitle: nil, symbol: "mic.fill", style: .info, sound: false)
        } else if pausedByVisor {
            resumeTask?.cancel()
            resumeTask = Task { [weak self] in
                guard (try? await Task.sleep(for: Self.resumeDelay)) != nil, let self,
                      !PrivacyMonitor.shared.micInUse, self.pausedByVisor else { return }
                self.pausedByVisor = false
                if !music.isPlaying { music.togglePlay() }
                ActivityCenter.shared.notify(title: String(localized: "Music resumed"), subtitle: nil, symbol: "play.fill", style: .info, sound: false)
            }
        }
    }

    private func isInCall() -> Bool {
        let now = Date()
        if let meeting = CalendarManager.shared.nextMeeting(grace: 3 * 60 * 60),
           meeting.start.addingTimeInterval(-10 * 60) <= now, now <= meeting.end {
            return true
        }
        if let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           Self.frontCallApps.contains(front) || Self.callApps.contains(front) {
            return true
        }
        return NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier.map(Self.callApps.contains) ?? false }
    }
}
