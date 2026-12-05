import Defaults
import AppKit

/// Puts a Join button beside the notch from a little before a video call
/// starts until a few minutes into it.
///
/// One sleep per meeting, no polling: it sleeps until the next alert is due,
/// shows it, sleeps until it lapses, then looks for the next. A calendar
/// change reschedules from scratch.
@MainActor
final class MeetingMonitor: ObservableObject {
    static let shared = MeetingMonitor()

    /// How early the button appears, and how long into the call it stays (Settings › Calendar).
    private var lead: TimeInterval { TimeInterval(Defaults[.meetingLead] * 60) }
    private var grace: TimeInterval { TimeInterval(Defaults[.meetingGrace] * 60) }

    @Published private(set) var active: EventModel?
    /// The active call's start has passed: Join stops counting down.
    @Published private(set) var hasStarted = false

    private var task: Task<Void, Never>?

    private init() {}

    func reschedule() {
        task?.cancel()
        guard Defaults[.meetingAlerts] else {
            active = nil
            return
        }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let meeting = CalendarManager.shared.nextMeeting(grace: self.grace) else {
                    self?.active = nil
                    return
                }
                let showAt = meeting.start.addingTimeInterval(-self.lead)
                if showAt > Date() {
                    self.active = nil
                    guard (try? await Task.sleep(for: .seconds(showAt.timeIntervalSinceNow))) != nil else { return }
                }
                self.hasStarted = meeting.start <= Date()
                self.active = meeting
                if !self.hasStarted {
                    guard (try? await Task.sleep(for: .seconds(max(0, meeting.start.timeIntervalSinceNow)))) != nil else { return }
                    self.hasStarted = true
                }
                let hideAt = meeting.start.addingTimeInterval(self.grace)
                guard (try? await Task.sleep(for: .seconds(max(0, hideAt.timeIntervalSinceNow)))) != nil else { return }
            }
        }
    }

    func join() {
        guard let url = active?.meetingURL else { return }
        NSWorkspace.shared.open(url)
    }
}
