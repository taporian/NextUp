import SwiftUI

struct EmptyState: View {
    let title: String
    let message: String
    var systemImage: String = "tv"
    var action: (label: String, handler: () -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            if let action {
                Button(action.label, action: action.handler)
            }
        }
    }
}
