import SwiftUI
import WidgetKit

struct CalorieHistoryEntry: TimelineEntry {
    let date: Date
    let history: CalorieHistory
    let isConfigured: Bool

    static let sample = CalorieHistoryEntry(
        date: .now,
        history: .sample(),
        isConfigured: true
    )
}

struct CalorieHistoryTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CalorieHistoryEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping (CalorieHistoryEntry) -> Void) {
        if context.isPreview {
            completion(.sample)
            return
        }

        Task {
            let result = await CalorieWidgetHealthReader.shared.fetchDailyHistory()
            completion(
                CalorieHistoryEntry(
                    date: .now,
                    history: result.history,
                    isConfigured: result.isConfigured
                )
            )
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CalorieHistoryEntry>) -> Void) {
        Task {
            let now = Date.now
            let calendar = Calendar.current
            let result = await CalorieWidgetHealthReader.shared.fetchDailyHistory(now: now, calendar: calendar)

            var entries = [
                CalorieHistoryEntry(date: now, history: result.history, isConfigured: result.isConfigured)
            ]

            // At midnight, shift the window forward a day so "Today" starts empty even before the next reload.
            let startOfToday = calendar.startOfDay(for: now)
            let nextMidnight = calendar.date(byAdding: .day, value: 1, to: startOfToday)
            if let nextMidnight {
                entries.append(
                    CalorieHistoryEntry(
                        date: nextMidnight,
                        history: result.history.rolledOver(toDayStarting: nextMidnight),
                        isConfigured: result.isConfigured
                    )
                )
            }

            let periodicRefresh = calendar.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
            let reloadDate = min(periodicRefresh, nextMidnight ?? periodicRefresh)

            completion(Timeline(entries: entries, policy: .after(reloadDate)))
        }
    }
}

struct CalorieHistoryWidget: Widget {
    let kind = CalorieSharedConfig.historyWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CalorieHistoryTimelineProvider()) { entry in
            CalorieHistoryWidgetContainerView(entry: entry)
        }
        .configurationDisplayName("Calorie History")
        .description("Compare calories consumed with your daily calorie budget over recent days.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct CalorieHistoryWidgetContainerView: View {
    @Environment(\.colorScheme) private var colorScheme
    let entry: CalorieHistoryEntry

    var body: some View {
        CalorieHistoryWidgetView(entry: entry)
            .widgetURL(CalorieSharedConfig.settingsDeepLinkURL)
            .containerBackground(for: .widget) {
                if colorScheme == .dark {
                    Color(red: 0.04, green: 0.045, blue: 0.05)
                } else {
                    Color.white
                }
            }
    }
}

// MARK: - Previews

#Preview("Small - 3 Days", as: .systemSmall) {
    CalorieHistoryWidget()
} timeline: {
    CalorieHistoryEntry.sample
}

#Preview("Medium - 7 Days", as: .systemMedium) {
    CalorieHistoryWidget()
} timeline: {
    CalorieHistoryEntry.sample
}

#Preview("Small - Unconfigured", as: .systemSmall) {
    CalorieHistoryWidget()
} timeline: {
    CalorieHistoryEntry(date: .now, history: .sample(), isConfigured: false)
}

#Preview("Medium - Unconfigured", as: .systemMedium) {
    CalorieHistoryWidget()
} timeline: {
    CalorieHistoryEntry(date: .now, history: .sample(), isConfigured: false)
}
