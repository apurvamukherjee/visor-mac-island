import AVFoundation
import Defaults
import EventKit
import KeyboardShortcuts
import SwiftUI

struct Appearance: View {
    @ObservedObject var coordinator = VisorViewCoordinator.shared
    @Default(.mirrorShape) var mirrorShape
    @Default(.sliderColor) var sliderColor
    @Default(.visualizerStyle) var visualizerStyle

    var body: some View {
        Form {
            Section {
                Toggle("Always show tabs", isOn: $coordinator.alwaysShowTabs)
                Defaults.Toggle(key: .settingsIconInNotch) {
                    Text("Show settings icon in notch")
                }
                .settingAnchor("settingsIconInNotch")
                if #available(macOS 26, *) {
                    Defaults.Toggle(key: .liquidGlass) {
                        Text("Liquid Glass when open")
                        Text("The closed notch stays black so it still blends into the camera housing.")
                    }
                    .settingAnchor("liquidGlass")
                }

            } header: {
                Text("General")
            }

            Section {
                Defaults.Toggle(key: .coloredSpectrogram) {
                    Text("Colored spectrogram")
                }
                .settingAnchor("coloredSpectrogram")
                Defaults
                    .Toggle("Player tinting", key: .playerColorTinting)
                Defaults.Toggle(key: .lightingEffect) {
                    Text("Enable blur effect behind album art")
                }
                .settingAnchor("lightingEffect")
                Defaults.Toggle(key: .vinylMode) {
                    Text("Vinyl mode")
                }
                .settingAnchor("vinylMode")
                Picker("Slider color", selection: $sliderColor) {
                    ForEach(SliderColorEnum.allCases, id: \.self) { option in
                        Text(option.rawValue)
                    }
                }
                .settingAnchor("sliderColor")
            } header: {
                Text("Media")
            }

            Section {
                Defaults.Toggle(key: .showTimer) {
                    Text("Show timer button")
                }
                .settingAnchor("showTimer")
                Defaults.Toggle(key: .timerAlert) {
                    Text("Alert when a timer ends")
                    Text("The notch opens out with Repeat and Stop, and the chime rings until you answer it, for up to a minute.")
                }
                .settingAnchor("timerAlert")
                Defaults.Toggle(key: .showDownloadProgress) {
                    Text("Show download progress")
                }
                .settingAnchor("showDownloadProgress")
                Defaults.Toggle(key: .deviceConnectAnimation) {
                    Text("Show audio devices connecting")
                    Text("AirPods, OnePlus Buds, JBL soundbars and Marshall Major IV headphones turn in the notch for a few seconds when they connect.")
                }
                .settingAnchor("deviceConnectAnimation")
                Defaults.Toggle(key: .catchScreenshots) {
                    Text("Catch screenshots in the shelf")
                    Text("New screenshots appear in the notch's shelf as they are saved. macOS asks for access to your screenshot folder the first time.")
                }
                .settingAnchor("catchScreenshots")
                Defaults.Toggle(key: .showPrivacyIndicators) {
                    Text("Show camera and microphone indicators")
                    Text("A green dot in the notch while an app uses a camera, orange while one uses the microphone.")
                }
                .settingAnchor("showPrivacyIndicators")
                Defaults.Toggle(key: .showMirror) {
                    Text("Enable mirror")
                }
                .settingAnchor("showMirror")
                    .disabled(AVCaptureDevice.default(for: .video) == nil)
                Picker("Mirror shape", selection: $mirrorShape) {
                    Text("Circle")
                        .tag(MirrorShapeEnum.circle)
                    Text("Square")
                        .tag(MirrorShapeEnum.rectangle)
                }
                .settingAnchor("mirrorShape")
                Defaults.Toggle(key: .showNotHumanFace) {
                    Text("Show cool face animation while inactive")
                }
                .settingAnchor("showNotHumanFace")
            } header: {
                Text("Additional features")
            }

            Section {
                Picker(selection: $visualizerStyle) {
                    ForEach(VisualizerStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                } label: {
                    Text("Visualizer style")
                    Text("What moves beside the closed notch while music plays. Pet is a small creature that bobs along and naps when paused.")
                }
                Defaults.Toggle(key: .shelfCopyText) {
                    Text("Copy text from shelf images")
                    Text("Right-click an image on the shelf › Image Actions › Copy Text. Read on your Mac; nothing is uploaded.")
                }
                .settingAnchor("shelfCopyText")
            } header: {
                HStack {
                    Text("Beta features")
                    customBadge(text: "Beta")
                }
            }
        }
        .navigationTitle("Appearance")
    }
}
