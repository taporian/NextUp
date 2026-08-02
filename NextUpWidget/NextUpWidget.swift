import SwiftUI
import WidgetKit

struct NextUpWidget: Widget {
    let kind: String = "NextUpWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            NextUpWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Upcoming Episodes")
        .description("See what's airing next across your tracked shows.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
