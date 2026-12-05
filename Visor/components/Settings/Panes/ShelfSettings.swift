import AVFoundation
import Defaults
import EventKit
import KeyboardShortcuts
import SwiftUI

struct Shelf: View {

    @Default(.quickShareProvider) var quickShareProvider
    @StateObject private var quickShareService = QuickShareService.shared

    private var selectedProvider: QuickShareProvider? {
        quickShareService.availableProviders.first(where: { $0.id == quickShareProvider })
    }

    init() {
        Task { await QuickShareService.shared.discoverAvailableProviders() }
    }

    // Visor: the picker rows and the selected-provider row drew this twice.
    private func providerIcon(_ provider: QuickShareProvider) -> some View {
        Group {
            if let imgData = provider.imageData, let nsImg = NSImage(data: imgData) {
                Image(nsImage: nsImg)
                    .resizable().scaledToFit()
            } else {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .frame(width: 16, height: 16)
        .foregroundColor(.accentColor)
    }

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .visorShelf) {
                    Text("Enable shelf")
                }
                .settingAnchor("visorShelf")
                Defaults.Toggle(key: .clipboardHistory) {
                    Text("Keep clipboard history")
                    Text("The last 20 things you copied, on the shelf's Clipboard side. "
                        + "Kept in memory only, skips passwords, and forgotten when you turn this off.")
                }
                .settingAnchor("clipboardHistory")
                Defaults.Toggle(key: .openShelfByDefault) {
                    Text("Open shelf by default if items are present")
                }
                .settingAnchor("openShelfByDefault")
                Defaults.Toggle(key: .expandedDragDetection) {
                    Text("Expanded drag detection area")
                }
                .settingAnchor("expandedDragDetection")
                Defaults.Toggle(key: .copyOnDrag) {
                    Text("Copy items on drag")
                }
                .settingAnchor("copyOnDrag")
                Defaults.Toggle(key: .autoRemoveShelfItems) {
                    Text("Remove from shelf after dragging")
                }
                .settingAnchor("autoRemoveShelfItems")

            } header: {
                Text("General")
            }

            Section {
                Picker("Quick Share Service", selection: $quickShareProvider) {
                    ForEach(quickShareService.availableProviders, id: \.id) { provider in
                        HStack {
                            providerIcon(provider)
                            Text(provider.id)
                        }
                        .tag(provider.id)
                    }
                }
                .settingAnchor("quickShareProvider")
                .pickerStyle(.menu)

                if let selectedProvider = selectedProvider {
                    HStack {
                        providerIcon(selectedProvider)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Currently selected: \(selectedProvider.id)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text("Files dropped on the shelf will be shared via this service")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                // Providers are always enabled; user can pick default service above.

            } header: {
                Text("Quick Share")
            } footer: {
                // swiftlint:disable:next line_length
                Text("Choose which service to use when sharing files from the shelf. Click the shelf button to select files, or drag files onto it to share immediately.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Shelf")
    }
}
