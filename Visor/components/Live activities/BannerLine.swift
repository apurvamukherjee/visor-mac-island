import SwiftUI

/// The line under the closed notch for `visor notify`, a finished `visor run`
/// or an agent that needs you.
struct BannerLine: View {
    let banner: Banner

    private var tint: Color {
        if banner.attention { return .orange }
        return switch banner.style {
        case .info: .white
        case .success: .green
        case .error: .red
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: banner.symbol)
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: banner.shownAt)
            Text(banner.title)
                .foregroundStyle(.white)
                .fontWeight(.medium)
            if let subtitle = banner.subtitle {
                Text(subtitle)
                    .foregroundStyle(.gray)
            }
        }
        .font(.subheadline)
        .lineLimit(1)
        .truncationMode(.middle)
        .frame(maxWidth: 380)
        .accessibilityElement(children: .combine)
    }
}
