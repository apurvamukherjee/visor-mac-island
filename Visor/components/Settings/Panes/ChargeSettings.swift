import AVFoundation
import Defaults
import EventKit
import KeyboardShortcuts
import SwiftUI

struct Charge: View {
    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .showBatteryIndicator) {
                    Text("Show battery indicator")
                }
                .settingAnchor("showBatteryIndicator")
                Defaults.Toggle(key: .showPowerStatusNotifications) {
                    Text("Show power status notifications")
                }
                .settingAnchor("showPowerStatusNotifications")
            } header: {
                Text("General")
            }
            Section {
                Defaults.Toggle(key: .showBatteryPercentage) {
                    Text("Show battery percentage")
                }
                .settingAnchor("showBatteryPercentage")
                Defaults.Toggle(key: .showPowerStatusIcons) {
                    Text("Show power status icons")
                }
                .settingAnchor("showPowerStatusIcons")
            } header: {
                Text("Battery Information")
            }
        }
        .onAppear {
            Task { @MainActor in
                await AccessibilityPermission.shared.isAuthorized()
            }
        }
        .navigationTitle("Battery")
    }
}
