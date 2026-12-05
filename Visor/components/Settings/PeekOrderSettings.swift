import Defaults
import SwiftUI

/// Settings › General › Peek: what the hover peek shows first.
/// Up and down buttons rather than drag, so it works from the keyboard and VoiceOver.
struct PeekOrderSettings: View {
    @Default(.peekOrder) private var order

    var body: some View {
        Section {
            ForEach(Array(order.enumerated()), id: \.element) { index, kind in
                HStack {
                    Label(kind.title, systemImage: kind.systemImage)
                    Spacer()
                    move(index, by: -1, systemImage: "chevron.up", label: "Move \(kind.title) up")
                    move(index, by: 1, systemImage: "chevron.down", label: "Move \(kind.title) down")
                }
            }
            Defaults.Toggle(key: .peekSecondLine) {
                Text("Show a second line")
                Text("The next thing in this order sits under the first, smaller.")
            }
            .settingAnchor("peekSecondLine")
        } header: {
            Text("Peek order")
        } footer: {
            Text("The first of these that has something to show leads the peek.")
                .foregroundStyle(.secondary)
                .font(.caption)
        }
    }

    private func move(_ index: Int, by offset: Int, systemImage: String, label: String) -> some View {
        let target = index + offset
        return Button {
            withAnimation(.smooth) { order.swapAt(index, target) }
        } label: {
            Image(systemName: systemImage)
        }
        .buttonStyle(.borderless)
        .disabled(!order.indices.contains(target))
        .help(label)
        .accessibilityLabel(label)
    }
}
