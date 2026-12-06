//
//  SonyStage.swift
//  Visor
//

import SwiftUI

/// The ULT WEAR's stage: SONY on the left, the headset in the middle, ULT
/// WEAR on the right, the two names printed like the headset's own foil.
/// The frame is drawn from the seconds since it appeared, so every step
/// lands on the model's cue and a preview can draw any moment of it.
struct SonyStage: View {
    let device: DeviceMonitor.Connected
    @State private var start = Date.now
    @State private var settled = false

    var body: some View {
        // Ticks only while something is moving; the foil holds still after.
        TimelineView(.animation(minimumInterval: 1 / 60, paused: settled)) { context in
            SonyStageFrame(t: settled ? SonyCue.settled : context.date.timeIntervalSince(start),
                           battery: device.battery?.main, glow: device.kind.glow) {
                DeviceModelView(kind: .sonyUltWear)
            }
        }
        .task {
            start = .now
            guard (try? await Task.sleep(for: .seconds(SonyCue.settled))) != nil else { return }
            settled = true
        }
    }
}

enum SonyCue {
    /// When the last thing settles: the battery bar, and the foil's second pass.
    static let settled = 3.4
}

/// One moment of the stage, `t` seconds in. The cues follow the model:
/// it lands at 0.55 s, ULT is pressed at 0.7 s, the cups turn in from
/// 1.2 s, and it begins its sweep round at 1.75 s.
struct SonyStageFrame<Model: View>: View {
    let t: Double
    let battery: Int?
    let glow: Color
    @ViewBuilder let model: Model

    /// The holographic foil: cool pastels on silver, as the Forest Gray's prints read on a dark ground.
    static var foil: [Color] {
        [Color(red: 0.4, green: 0.67, blue: 0.98), Color(red: 0.6, green: 0.6, blue: 0.91),
         Color(red: 0.86, green: 0.72, blue: 0.95), Color(red: 0.37, green: 0.83, blue: 0.88),
         Color(red: 0.42, green: 0.88, blue: 0.78), Color(red: 0.9, green: 0.56, blue: 0.63)]
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 9) {
                sony
                paired
            }
            .frame(width: 104, alignment: .leading)
            Spacer(minLength: 0)
            model
                .frame(width: 140, height: 84)
                .background {
                    RadialGradient(colors: [glow.opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: 62)
                        .opacity(Self.spring(t - 0.05))
                }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                ultWear
                level
            }
            .frame(width: 104, alignment: .trailing)
        }
        .foregroundStyle(.white)
    }

    // MARK: Left: SONY and Paired

    /// Superclarendon, widened to the logo's proportions. It wipes on from
    /// the left with a band of foil riding the wipe's edge, and the band
    /// crosses once more as the headset finishes turning in.
    private var sony: some View {
        let wipe = Self.ease(min(max((t - 0.05) / 0.6, 0), 1))
        let sheen = t < 1.2 ? wipe : Self.ease(min(max((t - 2.2) / 0.9, 0), 1))
        let word = Text("SONY")
            .font(.custom("Superclarendon-Bold", size: 21))
            .kerning(0.6)
            .fixedSize()
            .scaleEffect(x: 1.42, y: 1, anchor: .leading)
            .frame(width: 98, height: 24, alignment: .leading)
        return word
            .overlay {
                // The band of foil, cut to the letters it passes over.
                GeometryReader { proxy in
                    LinearGradient(colors: Self.foil, startPoint: .leading, endPoint: .trailing)
                        .frame(width: 34)
                        .offset(x: -34 + (proxy.size.width + 34) * sheen)
                }
                .mask { word }
                .opacity(sheen > 0 && sheen < 1 ? 1 : 0)
            }
            .mask(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle().frame(width: proxy.size.width * wipe)
                }
            }
    }

    /// The pairing light's blue, then Paired, once the cups have turned in.
    private var paired: some View {
        let shown = Self.spring(t - 1.3)
        let blink = t < 1.3 ? (Int(t * 6) % 2 == 0 ? 1.0 : 0.25) : 1
        return HStack(spacing: 5) {
            Circle()
                .fill(Color(red: 0.3, green: 0.55, blue: 1))
                .frame(width: 6, height: 6)
                .shadow(color: Color(red: 0.3, green: 0.55, blue: 1).opacity(0.8), radius: 3)
                .opacity(t < 0.3 ? 0 : blink)
            Text("Paired")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.gray)
                .offset(x: -6 * (1 - shown))
                .opacity(min(1, shown))
        }
    }

    // MARK: Right: ULT WEAR and the battery

    /// ULT punches in as the button is pressed, in the system's black
    /// condensed with the foil turning slowly through it; WEAR's letters
    /// close up beneath it.
    private var ultWear: some View {
        let punch = Self.spring(t - 0.7, response: 0.36, damping: 0.62)
        let flash = max(0, 1 - (t - 0.7) / 0.35)
        let turn = t * 0.7
        let gradient = LinearGradient(colors: Self.foil,
                                      startPoint: UnitPoint(x: 0.5 - 0.5 * cos(turn), y: 0.5 - 0.5 * sin(turn)),
                                      endPoint: UnitPoint(x: 0.5 + 0.5 * cos(turn), y: 0.5 + 0.5 * sin(turn)))
        let close = Self.spring(t - 0.9, response: 0.5, damping: 0.85)
        return VStack(alignment: .trailing, spacing: -2) {
            Text("ULT")
                .font(.system(size: 30, weight: .black).width(.condensed))
                .foregroundStyle(gradient)
                .overlay { Text("ULT").font(.system(size: 30, weight: .black).width(.condensed)).opacity(t > 0.7 ? flash : 0) }
                .scaleEffect(1.7 - 0.7 * punch, anchor: .trailing)
                .blur(radius: 5 * max(0, 1 - punch))
                .opacity(min(1, punch * 1.4))
            Text("WEAR")
                .font(.system(size: 12, weight: .bold))
                .kerning(3.2 + 7 * (1 - close))
                .padding(.trailing, -3.2)
                .opacity(min(1, close))
        }
        .fixedSize()
    }

    /// The one level the headset reports, as a thin bar of the foil.
    @ViewBuilder private var level: some View {
        if let battery {
            let fill = Self.spring(t - 2.0, response: 0.6, damping: 0.85)
            HStack(spacing: 5) {
                Capsule()
                    .fill(.white.opacity(0.16))
                    .frame(width: 30, height: 4)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(battery <= 20 ? AnyShapeStyle(Color.red)
                                : AnyShapeStyle(LinearGradient(colors: Self.foil, startPoint: .leading, endPoint: .trailing)))
                            .frame(width: 30 * CGFloat(battery) / 100 * min(1, max(0, fill)))
                    }
                Text("\(battery)%")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
            }
            .opacity(min(1, Self.spring(t - 1.9)))
            .padding(.top, 3)
        }
    }

    // MARK: Motion

    /// A spring's travel from 0 to 1 `t` seconds after it starts, matching
    /// SwiftUI's `.spring(response:dampingFraction:)`; 0 before it starts.
    static func spring(_ t: Double, response: Double = 0.42, damping: Double = 0.7) -> Double {
        guard t > 0 else { return 0 }
        let omega = 2 * Double.pi / response
        let decay = damping * omega
        let ringing = omega * (1 - damping * damping).squareRoot()
        return 1 - exp(-decay * t) * (cos(ringing * t) + decay / ringing * sin(ringing * t))
    }

    static func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }
}
