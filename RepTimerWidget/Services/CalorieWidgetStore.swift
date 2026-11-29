import Foundation

final class CalorieWidgetStore: Sendable {
    static let shared = CalorieWidgetStore()

    private enum Keys {
        static let dailyGoal = "calories.dailyGoal"
        static let snapshot = "calories.todaySnapshot"
        static let hasConnectedHealthKit = "calories.hasConnectedHealthKit"
        static let dailyHistory = "calories.dailyHistory"
    }

    /// Number of past days of history kept in the App Group cache.
    private static let maxCachedHistoryDays = 14

    private func defaults() -> UserDefaults {
        UserDefaults(suiteName: CalorieSharedConfig.appGroupID) ?? .standard
    }

    var dailyGoal: Double {
        let stored = defaults().double(forKey: Keys.dailyGoal)
        return stored > 0 ? stored : CalorieSharedConfig.defaultDailyGoal
    }

    var hasConnectedHealthKit: Bool {
        defaults().bool(forKey: Keys.hasConnectedHealthKit)
    }

    func loadSnapshot(referenceDate: Date = .now, calendar: Calendar = .current) -> CalorieSnapshot? {
        guard let data = defaults().data(forKey: Keys.snapshot),
              let snapshot = try? JSONDecoder().decode(CalorieSnapshot.self, from: data) else {
            return nil
        }

        // Discard stale snapshots from previous days so midnight resets cleanly.
        guard calendar.isDate(snapshot.dayStart, inSameDayAs: referenceDate) else {
            return nil
        }
        return snapshot
    }

    func saveSnapshot(_ snapshot: CalorieSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults().set(data, forKey: Keys.snapshot)
    }

    func cachedSummary(referenceDate: Date = .now, calendar: Calendar = .current) -> CalorieSummary {
        let snapshot = loadSnapshot(referenceDate: referenceDate, calendar: calendar)
        return CalorieSummary(
            dailyGoal: dailyGoal,
            consumedCalories: snapshot?.consumedCalories ?? 0,
            exerciseCalories: snapshot?.exerciseCalories ?? 0,
            macros: snapshot?.macros ?? .zero
        )
    }

    // MARK: - Daily History

    func loadHistoryRecords() -> [DailyCalorieRecord] {
        guard let data = defaults().data(forKey: Keys.dailyHistory),
              let records = try? JSONDecoder().decode([DailyCalorieRecord].self, from: data) else {
            return []
        }
        return records
    }

    /// Merges the given per-day records into the cache (newer values win) and trims to the most recent days.
    func saveHistoryRecords(_ records: [DailyCalorieRecord], calendar: Calendar = .current) {
        var byDay: [Date: DailyCalorieRecord] = [:]
        for record in loadHistoryRecords() + records {
            byDay[calendar.startOfDay(for: record.dayStart)] = record
        }
        let trimmed = byDay
            .sorted { $0.key < $1.key }
            .suffix(Self.maxCachedHistoryDays)
            .map(\.value)

        guard let data = try? JSONEncoder().encode(Array(trimmed)) else { return }
        defaults().set(data, forKey: Keys.dailyHistory)
    }

    /// History assembled from the App Group cache, preferring the app's latest today snapshot for the current day.
    func cachedHistory(
        dayCount: Int = CalorieHistory.maxDayCount,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> CalorieHistory {
        var byDay: [Date: DailyCalorieRecord] = [:]
        for record in loadHistoryRecords() {
            byDay[calendar.startOfDay(for: record.dayStart)] = record
        }
        let todaySnapshot = loadSnapshot(referenceDate: referenceDate, calendar: calendar)

        return CalorieHistory.build(
            dayCount: dayCount,
            dailyGoal: dailyGoal,
            referenceDate: referenceDate,
            calendar: calendar
        ) { day in
            if let todaySnapshot, calendar.isDate(day, inSameDayAs: referenceDate) {
                return DailyCalorieRecord(
                    dayStart: day,
                    consumedCalories: todaySnapshot.consumedCalories,
                    exerciseCalories: todaySnapshot.exerciseCalories
                )
            }
            return byDay[day]
        }
    }
}
