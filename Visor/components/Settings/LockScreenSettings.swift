import Defaults
import SwiftUI

struct LockScreenSettings: View {
    @Default(.lockScreenLook) private var look
    @Default(.lockScreenBackdrop) private var backdrop
    @Default(.lockScreenLyricHighlight) private var highlight

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .lockScreenWidgets) {
                    Text("Now Playing and timer on the lock screen")
                }
                .settingAnchor("lockScreenWidgets")
                Picker("Look", selection: $look) {
                    ForEach(LockScreenLook.allCases) { Text($0.rawValue).tag($0) }
                }
                .settingAnchor("look")
                .pickerStyle(.segmented)
                Picker("Background", selection: $backdrop) {
                    ForEach(LockScreenBackdrop.allCases) { Text($0.rawValue).tag($0) }
                }
                .settingAnchor("backdrop")
                HStack {
                    Text("See it without locking your Mac")
                    Spacer()
                    Button("Preview") { LockScreenPlayer.shared.preview() }
                }
            } header: {
                Text("Now Playing")
            } footer: {
                Text(
                    "On the lock screen, click the cover to switch between Cover and Lyrics. "
                        + "A song without synced lyrics shows the cover. "
                        + "The background shows behind the cover and the lyrics."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                Picker("Light up", selection: $highlight) {
                    ForEach(LyricHighlight.allCases) { Text($0.rawValue).tag($0) }
                }
                .settingAnchor("highlight")
                .pickerStyle(.segmented)
                Defaults.Toggle(key: .lockScreenLyricsAlbumColor) {
                    Text("Color the words from the album cover")
                }
                .settingAnchor("lockScreenLyricsAlbumColor")
                Defaults.Toggle(key: .lockScreenKeepAwake) {
                    Text("Keep the screen awake while lyrics play")
                }
                .settingAnchor("lockScreenKeepAwake")
            } header: {
                Text("Lyrics")
            } footer: {
                Text(
                    "Lyrics come from LRCLIB and YouTube Music. "
                        + "The song's title and artist are sent to look them up, and only while the lyrics are showing."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Lock Screen")
    }
}

/// The edge glow's settings, shown in the Media pane: it follows the music on
/// the desktop as well as the lock screen.
struct EdgeGlowSettings: View {
    @Default(.edgeGlow) private var isOn
    @Default(.edgeGlowIntensity) private var intensity
    @Default(.edgeGlowPlacement) private var placement

    private static let privacyPane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")

    var body: some View {
        Section {
            Defaults.Toggle(key: .edgeGlow) {
                Text("Glow around the screen edge while music plays")
            }
            .settingAnchor("edgeGlow")
            Picker("Show", selection: $placement) {
                ForEach(EdgeGlowPlacement.allCases) { Text($0.rawValue).tag($0) }
            }
            .settingAnchor("placement")
            .disabled(!isOn)
            Slider(value: $intensity, in: 0.4 ... 2) {
                Text("Strength")
            }
            .disabled(!isOn)
            if let url = Self.privacyPane {
                HStack {
                    Text("System Audio Recording permission")
                    Spacer()
                    Button("Open Privacy Settings…") { NSWorkspace.shared.open(url) }
                }
            }
        } header: {
            Text("Edge glow")
        } footer: {
            Text(
                "A line of light in the album's colors runs around the screen and thickens on the bass. "
                    + "To hear the bass, Visor asks for System Audio Recording permission the first time. "
                    + "It only measures how loud the music is and saves nothing. "
                    + "Without the permission, or before macOS 14.2, the glow breathes slowly instead."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
