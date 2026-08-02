import SwiftUI
import NextUpKit

struct CountdownBadge: View {
    let airDate: Date

    var body: some View {
        Text(CountdownFormatter.string(for: airDate))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.thinMaterial, in: Capsule())
    }
}
