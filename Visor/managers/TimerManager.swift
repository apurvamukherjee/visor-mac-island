import AppKit
import Defaults

/// A single countdown, started from the open notch and shown in the closed
/// notch and on the lock screen. Nothing ticks while it runs: the views use
/// `Text(timerInterval:)`, which the system redraws on its own, and the only
/// wakeup is the one sleep that ends it.
@MainActor
final class TimerManager: ObservableObject {
    static let shared = TimerManager()

    static let presetMinutes = [1, 5, 10, 15, 25, 60]
    /// How long the bell stays in the notch after the timer ends.
    private static let ringDuration: Duration = .seconds(4)
    /// How long an unanswered alert rings before it clears itself.
    private static let alertDuration: Duration = .seconds(60)

    @Published private(set) var startDate: Date?
    @Published private(set) var endDate: Date?
    @Published private(set) var isRinging = false
    /// The ended timer's alert is out of the notch, ringing until it is answered.
    @Published private(set) var isAlerting = false
    /// The length of the last timer, for the alert's label and Repeat.
    @Published private(set) var minutes = 0

    private var task: Task<Void, Never>?
    private var chime: NSSound?

    var isRunning: Bool { endDate != nil }

    private init() {}

    func start(minutes: Int) {
        stopChime()
        isAlerting = false
        self.minutes = minutes
        let now = Date()
        let duration = TimeInterval(minutes * 60)
        startDate = now
        endDate = now.addingTimeInterval(duration)
        isRinging = false
        task?.cancel()
        // Task.sleep(for:) runs on the continuous clock, so a Mac that sleeps
        // mid-timer still rings on time when it wakes.
        task = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(duration))) != nil else { return }
            await self?.ring()
        }
    }

    /// Stops a running timer, or answers a ringing one.
    func cancel() {
        task?.cancel()
        task = nil
        stopChime()
        startDate = nil
        endDate = nil
        isRinging = false
        isAlerting = false
    }

    func repeatLast() {
        start(minutes: minutes)
    }

    private func ring() async {
        startDate = nil
        endDate = nil
        isRinging = true
        guard Defaults[.timerAlert] else {
            NSSound(named: "Glass")?.play()
            guard (try? await Task.sleep(for: Self.ringDuration)) != nil else { return }
            isRinging = false
            return
        }
        isAlerting = true
        // A copy: the named sound is shared, and looping it would loop it everywhere.
        chime = (NSSound(named: "Glass")?.copy() as? NSSound)
        chime?.loops = true
        chime?.play()
        guard (try? await Task.sleep(for: Self.alertDuration)) != nil else { return }
        cancel()
    }

    private func stopChime() {
        chime?.stop()
        chime = nil
    }
}
