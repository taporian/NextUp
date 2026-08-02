import SwiftUI

struct NetworkBadge: View {
    let name: String

    var body: some View {
        Label(name, systemImage: "tv")
            .labelStyle(.titleOnly)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
    }
}
