import SwiftUI
import NextUpKit

struct CountdownBadge: View {
    /// How far the badge's text is inset from its capsule edge. Anything that needs to
    /// line up with that text — rather than with the capsule — applies the same inset,
    /// so the two stay aligned no matter what this value becomes.
    static let textInset: CGFloat = 8

    let airDate: Date

    var body: some View {
        Text(CountdownFormatter.string(for: airDate))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, Self.textInset)
            .padding(.vertical, 4)
            .background(.thinMaterial, in: Capsule())
    }
}
