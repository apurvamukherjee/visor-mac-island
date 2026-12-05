import AVFoundation
import Defaults
import EventKit
import KeyboardShortcuts
import SwiftUI

struct CalendarSettings: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @Default(.showCalendar) var showCalendar: Bool
    @Default(.taskAlerts) private var taskAlerts
    @Default(.taskAlertLead) private var taskAlertLead
    @Default(.meetingAlerts) private var meetingAlerts
    @Default(.meetingLead) private var meetingLead
    @Default(.meetingGrace) private var meetingGrace

    var body: some View {
        Form {
            Defaults.Toggle(key: .showCalendar) {
                Text("Show calendar")
            }
            .settingAnchor("showCalendar")
            Defaults.Toggle(key: .hideCompletedReminders) {
                Text("Hide completed reminders")
            }
            .settingAnchor("hideCompletedReminders")
            Defaults.Toggle(key: .hideAllDayEvents) {
                Text("Hide all-day events")
            }
            .settingAnchor("hideAllDayEvents")
            Defaults.Toggle(key: .autoScrollToNextEvent) {
                Text("Auto-scroll to next event")
            }
            .settingAnchor("autoScrollToNextEvent")
            Defaults.Toggle(key: .showFullEventTitles) {
                Text("Always show full event titles")
            }
            .settingAnchor("showFullEventTitles")
            Defaults.Toggle(key: .meetingAlerts) {
                Text("Join button before video calls")
                Text("Before a Zoom, Meet, Teams or Webex event, a Join button appears beside the notch.")
            }
            .onChange { _ in MeetingMonitor.shared.reschedule() }
            .settingAnchor("meetingAlerts")
            if meetingAlerts {
                Picker("Show it", selection: $meetingLead) {
                    ForEach([1, 2, 5, 10], id: \.self) { Text("\($0) min before").tag($0) }
                }
                .settingAnchor("meetingLead")
                .onChange(of: meetingLead) { MeetingMonitor.shared.reschedule() }
                Picker("Keep it", selection: $meetingGrace) {
                    Text("Until the start").tag(0)
                    ForEach([5, 10, 15], id: \.self) { Text("\($0) min into the call").tag($0) }
                }
                .settingAnchor("meetingGrace")
                .onChange(of: meetingGrace) { MeetingMonitor.shared.reschedule() }
            }
            Defaults.Toggle(key: .showWeather) {
                Text("Show weather")
            }
            .onChange { enabled in
                if enabled { WeatherManager.shared.refreshIfStale() }
            }
            .settingAnchor("showWeather")
            Section(header: Text("Tasks")) {
                Defaults.Toggle(key: .showTasks) {
                    Text("Show tasks")
                    Text("Your top task sits beside the player. With the calendar on too, a button in the notch switches between them.")
                }
                .settingAnchor("showTasks")
                Defaults.Toggle(key: .taskAlerts) {
                    Text("Deadline alerts")
                    Text("The closed notch counts down to a task's deadline and chimes once.")
                }
                .settingAnchor("taskAlerts")
                Picker("Alert before the deadline", selection: $taskAlertLead) {
                    ForEach([5, 15, 30, 60], id: \.self) { Text("\($0) min").tag($0) }
                }
                .settingAnchor("taskAlertLead")
                .disabled(!taskAlerts)
                RemindersSyncControls()
                Button("Open Tasks…") {
                    TasksWindowController.shared.showWindow()
                }
            }
            calendarSection(
                "Calendars",
                hasAccess: calendarManager.calendarAuthorizationStatus == .fullAccess,
                calendars: calendarManager.eventCalendars,
                deniedMessage: "Calendar access is denied. Please enable it in System Settings.",
                settingsButton: "Open Calendar Settings",
                privacyPane: "Privacy_Calendars"
            )
            calendarSection(
                "Reminders",
                hasAccess: calendarManager.reminderAuthorizationStatus == .fullAccess,
                calendars: calendarManager.reminderLists,
                deniedMessage: "Reminder access is denied. Please enable it in System Settings.",
                settingsButton: "Open Reminder Settings",
                privacyPane: "Privacy_Reminders"
            )
        }
        .navigationTitle("Calendar")
        .onAppear {
            Task {
                await calendarManager.checkAuthorization(for: .event)
                await calendarManager.checkAuthorization(for: .reminder)
            }
        }
    }

    // Visor: the Calendars and Reminders sections were two copies of this.
    private func calendarSection(
        _ title: LocalizedStringKey,
        hasAccess: Bool,
        calendars: [CalendarModel],
        deniedMessage: LocalizedStringKey,
        settingsButton: LocalizedStringKey,
        privacyPane: String
    ) -> some View {
        Section(header: Text(title)) {
            if !hasAccess {
                Text(deniedMessage)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding()
                Button(settingsButton) {
                    if let settingsURL = URL(
                        string: "x-apple.systempreferences:com.apple.preference.security?\(privacyPane)"
                    ) {
                        NSWorkspace.shared.open(settingsURL)
                    }
                }
            } else {
                List {
                    ForEach(calendars, id: \.id) { calendar in
                        Toggle(
                            isOn: Binding(
                                get: { calendarManager.getCalendarSelected(calendar) },
                                set: { isSelected in
                                    Task {
                                        await calendarManager.setCalendarSelected(
                                            calendar, isSelected: isSelected)
                                    }
                                }
                            )
                        ) {
                            Text(calendar.title)
                        }
                        .accentColor(lighterColor(from: calendar.color))
                        .disabled(!showCalendar)
                    }
                }
            }
        }
    }
}
