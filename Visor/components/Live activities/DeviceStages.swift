//
//  DeviceStages.swift
//  Visor
//

import SwiftUI

/// What follows the brand in a device's Bluetooth name: its series words
/// and the model code at the end. "OnePlus Buds 3" gives Buds and 3,
/// "JBL Cinema SB510" gives Cinema and SB510. A name without the brand in
/// it, as after a rename, falls back to the model Visor was drawn from.
struct ModelName: Equatable {
    let series: String
    let code: String

    init(_ name: String, brand: String, fallback: (series: String, code: String)) {
        let words = name.split(separator: " ").map(String.init)
        guard let brandAt = words.firstIndex(where: { $0.caseInsensitiveCompare(brand) == .orderedSame }),
              brandAt + 1 < words.count
        else {
            (series, code) = fallback
            return
        }
        let rest = words[(brandAt + 1)...]
        if rest.count == 1 {
            (series, code) = (rest[rest.startIndex], "")
        } else {
            (series, code) = (rest.dropLast().joined(separator: " "), rest[rest.endIndex - 1])
        }
    }
}

/// Steps `step` through 1, 2, 3… at the given seconds after the view
/// appears, springing each change in. Stops if the view goes first.
@MainActor
func reveal(_ step: Binding<Int>, at times: [Double]) async {
    var clock = 0.0
    for (index, time) in times.enumerated() {
        guard (try? await Task.sleep(for: .seconds(time - clock))) != nil else { return }
        clock = time
        withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) { step.wrappedValue = index + 1 }
    }
}

// MARK: OnePlus

private let oneplusRed = Color(red: 0.96, green: 0.02, blue: 0.1)

/// Words on the left, the case on the right. The red 1+ mark flips in,
/// ONEPLUS draws itself together out of a blur, the series rises, then the
/// red model number drops in as the buds twirl out of the case, and last
/// the battery bars fill one after another.
struct OnePlusStage: View {
    let device: DeviceMonitor.Connected
    @State private var step = 0

    var body: some View {
        let model = ModelName(device.name, brand: "OnePlus", fallback: ("Buds", "3"))
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    OnePlusMark()
                        .frame(width: 17, height: 17)
                        .rotation3DEffect(.degrees(step >= 1 ? 0 : 100), axis: (x: 0, y: 1, z: 0))
                        .opacity(step >= 1 ? 1 : 0)
                    Text("ONEPLUS")
                        .font(.custom("Futura-Medium", size: 12))
                        .kerning(3)
                        .scaleEffect(x: step >= 2 ? 1 : 1.5, y: 1, anchor: .leading)
                        .blur(radius: step >= 2 ? 0 : 5)
                        .opacity(step >= 2 ? 1 : 0)
                }
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(model.series)
                        .font(.custom("AvenirNext-UltraLight", size: 30))
                        .offset(y: step >= 3 ? 0 : 18)
                        .opacity(step >= 3 ? 1 : 0)
                    Text(model.code)
                        .font(.custom("AvenirNext-Medium", size: 30))
                        .foregroundStyle(oneplusRed)
                        .scaleEffect(step >= 4 ? 1 : 2.2, anchor: .bottomLeading)
                        .opacity(step >= 4 ? 1 : 0)
                }
                .lineLimit(1)
                BudsBattery(battery: device.battery, shown: step >= 5)
            }
            .foregroundStyle(.white)
            Spacer(minLength: 0)
            DeviceModelView(kind: .oneplusBuds)
                .frame(width: 160, height: 84)
                .background {
                    RadialGradient(colors: [device.kind.glow.opacity(0.35), .clear], center: .center,
                                   startRadius: 0, endRadius: 64)
                }
                .opacity(step >= 1 ? 1 : 0)
        }
        // Timed to the scene: the buds clear the case at about 1.6 s.
        .task { await reveal($step, at: [0.05, 0.35, 0.8, 1.6, 2.1]) }
    }
}

/// The brand's red tile with a white 1+, set in the system font.
private struct OnePlusMark: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
            .fill(oneplusRed)
            .overlay {
                HStack(alignment: .top, spacing: 0) {
                    Text("1").font(.system(size: 11, weight: .bold))
                    Text("+").font(.system(size: 7, weight: .heavy)).offset(y: -1)
                }
                .foregroundStyle(.white)
            }
    }
}

/// Left, right and case as thin bars that fill in turn; one bar when the
/// buds report a single level, and Connected until they report anything.
private struct BudsBattery: View {
    let battery: DeviceBattery?
    let shown: Bool

    var body: some View {
        let levels = battery.map(Self.levels) ?? []
        HStack(spacing: 9) {
            if levels.isEmpty {
                Text("Connected")
                    .font(.custom("AvenirNext-Medium", size: 11))
                    .foregroundStyle(.gray)
            }
            ForEach(Array(levels.enumerated()), id: \.offset) { index, item in
                HStack(spacing: 4) {
                    Text(item.label)
                        .font(.custom("AvenirNext-DemiBold", size: 9))
                        .foregroundStyle(.gray)
                    Capsule()
                        .fill(.white.opacity(0.18))
                        .frame(width: 16, height: 4)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(item.percent <= 20 ? oneplusRed : .white)
                                .frame(width: shown ? 16 * CGFloat(item.percent) / 100 : 0)
                                .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(index) * 0.12), value: shown)
                        }
                    Text("\(item.percent)%")
                        .font(.custom("AvenirNext-Medium", size: 10))
                        .monospacedDigit()
                }
            }
        }
        .animation(.smooth, value: battery)
    }

    private static func levels(_ battery: DeviceBattery) -> [(label: String, percent: Int)] {
        if let main = battery.main, battery.left == nil, battery.right == nil { return [("BUDS", main)] }
        return [("L", battery.left), ("R", battery.right), ("CASE", battery.caseLevel)]
            .compactMap { label, percent in percent.map { (label, $0) } }
    }
}

// MARK: JBL

private let jblOrange = Color(red: 1, green: 0.4, blue: 0.05)

/// A header over a widescreen strip, for a speaker wider than it is tall.
/// The badge slams in, the series wipes on and the model code slides in,
/// while the equaliser wakes with the bar's power light and kicks on the
/// three bass notes the bar plays below it.
struct JBLStage: View {
    let device: DeviceMonitor.Connected
    @State private var step = 0
    @State private var start = Date.now

    var body: some View {
        let model = ModelName(device.name, brand: "JBL", fallback: ("Cinema", "SB510"))
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                JBLBadge()
                    .scaleEffect(step >= 1 ? 1 : 2.4)
                    .rotationEffect(.degrees(step >= 1 ? 0 : -10))
                    .opacity(step >= 1 ? 1 : 0)
                // DIN Condensed sets its capitals high in the line: any tighter and they collide.
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.series.uppercased())
                        .font(.custom("DINCondensed-Bold", size: 11))
                        .kerning(2.4)
                        .foregroundStyle(.gray)
                        .mask(alignment: .leading) {
                            Rectangle().scaleEffect(x: step >= 2 ? 1 : 0, y: 1, anchor: .leading)
                        }
                    Text(model.code.uppercased())
                        .font(.custom("DINCondensed-Bold", size: 22))
                        .kerning(1.2)
                        .foregroundStyle(.white)
                        .offset(x: step >= 3 ? 0 : 18)
                        .opacity(step >= 3 ? 1 : 0)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Equalizer(start: start)
                    .frame(width: 96, height: 24)
            }
            .padding(.horizontal, 6)
            DeviceModelView(kind: .jblBar)
                .frame(height: 60)
                .frame(maxWidth: .infinity)
                .background {
                    EllipticalGradient(colors: [jblOrange.opacity(0.28), .clear], center: .center,
                                       startRadiusFraction: 0, endRadiusFraction: 0.5)
                        .opacity(step >= 3 ? 1 : 0)
                }
        }
        .task {
            start = .now
            await reveal($step, at: [0.1, 0.45, 0.75])
        }
    }
}

/// White heavy condensed capitals on the orange block.
private struct JBLBadge: View {
    var body: some View {
        Text("JBL")
            .font(.custom("HelveticaNeue-CondensedBlack", size: 16))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(jblOrange, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
    }
}

/// Orange bars, flat until the bar's power light comes on at 0.85 s, then
/// moving gently, with a kick on each of the bar's bass notes.
private struct Equalizer: View {
    let start: Date

    /// The bar's three thumps, as `DeviceModels.jblBar` plays them.
    static let beats = [1.5, 1.95, 2.4]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let t = context.date.timeIntervalSince(start)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<11, id: \.self) { bar in
                    Capsule()
                        .fill(LinearGradient(colors: [jblOrange, Color(red: 1, green: 0.7, blue: 0.2)],
                                             startPoint: .bottom, endPoint: .top))
                        .frame(width: 5, height: 24 * Self.level(bar, at: t))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    static func level(_ bar: Int, at t: Double) -> CGFloat {
        let power = min(1, max(0, (t - 0.85) / 0.4))
        let phase = Double(bar)
        let idle = 0.3 + 0.18 * sin(t * (4.1 + phase * 0.37) + phase * 1.7) + 0.1 * sin(t * 9.3 + phase)
        // Each beat peaks in the middle bars and dies away over a third of a second.
        let centre = 1 - abs(phase - 5) / 6
        let kick = beats.map { beat in t >= beat ? max(0, 1 - (t - beat) / 0.35) : 0 }.max() ?? 0
        return CGFloat(max(0.12, min(1, 0.12 + power * (idle + 0.65 * kick * centre))))
    }
}
