import AVFoundation
import Defaults
import EventKit
import KeyboardShortcuts
import SwiftUI

struct Shortcuts: View {
    var body: some View {
        Form {
            Section {
                KeyboardShortcuts.Recorder("Toggle Sneak Peek:", name: .toggleSneakPeek)
            } header: {
                Text("Media")
            } footer: {
                Text(
                    "Sneak Peek shows the media title and artist under the notch for a few seconds."
                )
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.secondary)
                .font(.caption)
            }
            Section {
                KeyboardShortcuts.Recorder("Toggle Notch Open:", name: .toggleNotchOpen)
            }
            Section {
                KeyboardShortcuts.Recorder("Capture a Task:", name: .quickCapture)
                Defaults.Toggle(key: .captureBrowserPage) {
                    Text("Bring the browser's page along")
                    Text("From Safari or a Chrome-family browser. macOS asks once to let Visor read its page.")
                }
                .settingAnchor("captureBrowserPage")
            } header: {
                Text("Tasks")
            } footer: {
                Text("Opens the notch with a field to type a task into, from any app. "
                    + "What you have selected, the open file or the browser's page comes along as a link.")
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        }
        .navigationTitle("Shortcuts")
    }
}
