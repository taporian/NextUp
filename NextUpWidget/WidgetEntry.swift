import Foundation
import WidgetKit
import NextUpKit

struct NextUpEntry: TimelineEntry {
    let date: Date
    let episodes: [WidgetEpisode]
    /// When the underlying data was last fetched — surfaced in the widget so a
    /// refresh is visibly confirmable, since WidgetKit shows no progress indicator.
    let generatedAt: Date?

    init(date: Date, episodes: [WidgetEpisode], generatedAt: Date? = nil) {
        self.date = date
        self.episodes = episodes
        self.generatedAt = generatedAt
    }
}
