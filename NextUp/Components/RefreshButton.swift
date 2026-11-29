import SwiftUI

struct RefreshButton: View {
    let isLoading: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // A Label, not a bare icon: the toolbar shows only the icon, but when the
            // window is narrow the button moves into the overflow (») menu, which shows
            // the title, and an icon-only button appeared there as a blank row.
            Label {
                Text("Refresh")
            } icon: {
                // Both states are always laid out, one hidden, inside a fixed frame —
                // swapping the icon for a spinner of a different intrinsic width would
                // otherwise resize the button and shift the whole toolbar group.
                ZStack {
                    Image(systemName: "arrow.clockwise")
                        .opacity(isLoading ? 0 : 1)
                    ProgressView()
                        .controlSize(.small)
                        .opacity(isLoading ? 1 : 0)
                }
                .frame(width: 16, height: 16)
            }
        }
        .disabled(isLoading)
        .help("Refresh")
        .handCursor()
        .accessibilityIdentifier("refreshButton")
    }
}
