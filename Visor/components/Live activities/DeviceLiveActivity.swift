//
//  DeviceLiveActivity.swift
//  Visor
//

import SceneKit
import SwiftUI

/// What the closed notch grows into when AirPods, OnePlus Buds, the JBL
/// soundbar, a Marshall Major IV or a Sony ULT WEAR connect: the device's
/// model under the notch with its name. The OnePlus Buds, the soundbar and
/// the ULT WEAR have stages of their own; AirPods and the Marshall share
/// the model-left layout.
struct DeviceLiveActivity: View {
    let device: DeviceMonitor.Connected
    /// The hardware notch's height, kept clear so nothing hides behind it.
    let notchHeight: CGFloat

    @State private var appeared = false

    static let width: CGFloat = 400

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchHeight)
            switch device.kind {
            case .oneplusBuds:
                OnePlusStage(device: device)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
            case .jblBar:
                JBLStage(device: device)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            case .sonyUltWear:
                SonyStage(device: device)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
            case .airpods, .marshallMajor:
                modelLeft
            }
        }
        .frame(width: Self.width)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { appeared = true }
        }
    }

    private var modelLeft: some View {
        HStack(spacing: 12) {
            DeviceModelView(kind: device.kind)
                .frame(width: 150, height: 84)
                .background {
                    RadialGradient(colors: [device.kind.glow.opacity(0.35), .clear], center: .center,
                                   startRadius: 0, endRadius: 60)
                }
                // The scene grows and spins itself in; SwiftUI only fades the glow.
                .opacity(appeared ? 1 : 0)

            VStack(alignment: .leading, spacing: 2) {
                if device.kind == .marshallMajor {
                    MajorTitle()
                    Text("Connected")
                        .font(.subheadline)
                        .foregroundStyle(.gray)
                } else {
                    Text(device.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let battery = device.battery {
                        BatteryRow(battery: battery)
                            .transition(.opacity)
                    } else {
                        Text("Connected")
                            .font(.subheadline)
                            .foregroundStyle(.gray)
                    }
                }
            }
            .animation(.smooth, value: device.battery)
            .offset(x: appeared ? 0 : -8)
            .opacity(appeared ? 1 : 0)
            Spacer(minLength: 0)
            // The headset's wordmark leaves no room for the battery row
            // under it, so its one level gets the space on the right.
            if device.kind == .marshallMajor {
                BatteryRing(level: device.battery?.main, tint: device.kind.glow)
                    .scaleEffect(appeared ? 1 : 0.8)
                    .opacity(appeared ? 1 : 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }
}

/// The headset's name as it is printed: "Marshall" in script, then MAJOR IV
/// cut out of a white box, the numeral barred top and bottom. The script
/// slides in, the box follows with MAJOR, and IV punches through as the
/// model's cups lock open.
private struct MajorTitle: View {
    @State private var shown = 0

    private static let size: CGFloat = 15
    private static let capitals = Font.system(size: size, weight: .heavy).width(.condensed)
    /// The capitals' height: the numeral is drawn to it and the plate hugs it.
    private static let capHeight = NSFont.systemFont(ofSize: size, weight: .heavy).capHeight

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Marshall")
                .font(.custom("SnellRoundhand-Black", size: 22))
                .foregroundStyle(.white)
                .opacity(shown >= 1 ? 1 : 0)
                .offset(x: shown >= 1 ? 0 : -6)
            plate
                .scaleEffect(x: shown >= 2 ? 1 : 0.2, y: 1, anchor: .leading)
                .opacity(shown >= 2 ? 1 : 0)
        }
        .lineLimit(1)
        .task {
            // 0.15 s, 0.45 s and 0.9 s in: the last lands as the cups lock open.
            for (step, wait) in [(1, 150), (2, 300), (3, 450)] {
                guard (try? await Task.sleep(for: .milliseconds(wait))) != nil else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { shown = step }
            }
        }
    }

    /// Letters knocked out of the white, so the notch shows through them.
    private var plate: some View {
        HStack(spacing: 7) {
            Text("MAJOR").kerning(1.4)
            numeral
                .opacity(shown >= 3 ? 1 : 0)
                .scaleEffect(shown >= 3 ? 1 : 1.5)
        }
        .font(Self.capitals)
        .foregroundStyle(.black)
        .blendMode(.destinationOut)
        // Hugs the capitals, as the printed badge does, not the line's full height.
        .frame(height: Self.capHeight + 7)
        .padding(.horizontal, 7)
        .background(.white)
        .compositingGroup()
    }

    /// Drawn, not typed: as text, the bars were placed from the font's
    /// metrics and the condensed V hung below the bottom one.
    private var numeral: some View {
        RomanFour().frame(width: Self.capHeight * 1.3, height: Self.capHeight)
    }
}

/// The numeral as it is printed on the badge: an I and a V between a bar
/// along the top and a bar along the bottom.
private struct RomanFour: Shape {
    func path(in rect: CGRect) -> Path {
        let (width, height) = (rect.width, rect.height)
        let bar = height * 0.17
        let stroke = height * 0.26
        var path = Path()
        path.addRect(CGRect(x: rect.minX, y: rect.minY, width: width, height: bar))
        path.addRect(CGRect(x: rect.minX, y: rect.maxY - bar, width: width, height: bar))
        path.addRect(CGRect(x: rect.minX + width * 0.1, y: rect.minY, width: stroke, height: height))
        // The V: two strokes from the top bar meeting on the bottom one.
        let (left, right, middle) = (rect.minX + width * 0.4, rect.maxX - width * 0.06, rect.minX + width * 0.67)
        path.addLines([
            CGPoint(x: left, y: rect.minY + bar),
            CGPoint(x: left + stroke, y: rect.minY + bar),
            CGPoint(x: middle, y: rect.maxY - bar - stroke * 1.2),
            CGPoint(x: right - stroke * 0.8, y: rect.minY + bar),
            CGPoint(x: right, y: rect.minY + bar),
            CGPoint(x: middle + stroke * 0.4, y: rect.maxY - bar),
            CGPoint(x: middle - stroke * 0.4, y: rect.maxY - bar),
        ])
        path.closeSubpath()
        return path
    }
}

/// One battery level as a ring filled to it, in the device's glow and red at
/// 20% and under. Until macOS reports a level, a dim ring round the
/// headphones symbol holds the space; the ring fills when the level arrives.
private struct BatteryRing: View {
    let level: Int?
    let tint: Color

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: 5)
            Circle()
                .trim(from: 0, to: CGFloat(level ?? 0) / 100)
                .stroke((level ?? 100) <= 20 ? .red : tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if let level {
                VStack(spacing: -2) {
                    Text("\(level)").font(.system(size: 17, weight: .bold, design: .rounded))
                        + Text("%").font(.system(size: 10, weight: .semibold, design: .rounded))
                    Text("BATTERY").font(.system(size: 6.5, weight: .semibold)).kerning(0.6).foregroundStyle(.gray)
                }
                .foregroundStyle(.white)
                .monospacedDigit()
                .transition(.opacity)
            } else {
                Image(systemName: "headphones")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.gray)
            }
        }
        .frame(width: 58, height: 58)
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: level)
    }
}

/// Left, right and case for AirPods; one level for a headset that reports
/// the pair together.
private struct BatteryRow: View {
    let battery: DeviceBattery

    var body: some View {
        HStack(spacing: 10) {
            if let main = battery.main, battery.left == nil, battery.right == nil {
                level("Buds", main)
            }
            if let left = battery.left { level("L", left) }
            if let right = battery.right { level("R", right) }
            if let caseLevel = battery.caseLevel { level("Case", caseLevel) }
        }
    }

    private func level(_ label: String, _ percent: Int) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.gray)
            Capsule()
                .fill(.white.opacity(0.2))
                .frame(width: 18, height: 7)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(percent <= 20 ? .red : .green)
                        .frame(width: 18 * CGFloat(percent) / 100)
                }
            Text("\(percent)%").foregroundStyle(.white).monospacedDigit()
        }
        .font(.caption)
    }
}

/// The turntable in SwiftUI. It only exists while the notch shows the device,
/// so the scene renders for a few seconds and is torn down with the view.
struct DeviceModelView: NSViewRepresentable {
    let kind: DeviceKind

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.scene = DeviceModels.scene(for: kind)
        view.isPlaying = true
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {}
}
