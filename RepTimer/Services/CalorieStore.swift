import Foundation
import WidgetKit

final class CalorieStore: Sendable {
    static let shared = CalorieStore()

    private enum Keys {
        static let dailyGoal = "calories.dailyGoal"
        static let snapshot = "calories.todaySnapshot"
        static let hasConnectedHealthKit = "calories.hasConnectedHealthKit"
        static let dailyHistory = "calories.dailyHistory"
        static let sleepGoalHour = "sleep.goalHour"
        static let sleepGoalMinute = "sleep.goalMinute"
        static let sleepDurationGoalMinutes = "sleep.durationGoalMinutes"
    }

    private static let maxCachedHistoryDays = 14

    private func defaults() -> UserDefaults {
        UserDefaults(suiteName: CalorieSharedConfig.appGroupID) ?? .standard
    }

    var dailyGoal: Double {
        get {
            let stored = defaults().double(forKey: Keys.dailyGoal)
            return stored > 0 ? stored : CalorieSharedConfig.defaultDailyGoal
        }
        set {
            let clamped = min(CalorieSharedConfig.maxDailyGoal, max(CalorieSharedConfig.minDailyGoal, newValue))
            defaults().set(clamped, forKey: Keys.dailyGoal)
        }
    }

    var hasConnectedHealthKit: Bool {
        get { defaults().bool(forKey: Keys.hasConnectedHealthKit) }
        set { defaults().set(newValue, forKey: Keys.hasConnectedHealthKit) }
    }

    var sleepBedtimeGoal: SleepBedtimeGoal {
        get {
            let userDefaults = defaults()
            guard userDefaults.object(forKey: Keys.sleepGoalHour) != nil else {
                return .defaultGoal
            }
            let hour = userDefaults.integer(forKey: Keys.sleepGoalHour)
            let minute = userDefaults.integer(forKey: Keys.sleepGoalMinute)
            return SleepBedtimeGoal(hour: hour, minute: minute)
        }
        set {
            let userDefaults = defaults()
            userDefaults.set(newValue.hour, forKey: Keys.sleepGoalHour)
            userDefaults.set(newValue.minute, forKey: Keys.sleepGoalMinute)
        }
    }

    var sleepDurationGoal: SleepDurationGoal {
        get {
            let userDefaults = defaults()
            guard userDefaults.object(forKey: Keys.sleepDurationGoalMinutes) != nil else {
                return .defaultGoal
            }
            let minutes = userDefaults.integer(forKey: Keys.sleepDurationGoalMinutes)
            return SleepDurationGoal(totalMinutes: minutes)
        }
        set {
            defaults().set(newValue.totalMinutes, forKey: Keys.sleepDurationGoalMinutes)
        }
    }

    func loadSnapshot(referenceDate: Date = .now, calendar: Calendar = .current) -> CalorieSnapshot? {
        guard let data = defaults().data(forKey: Keys.snapshot),
              let snapshot = try? JSONDecoder().decode(CalorieSnapshot.self, from: data) else {
            return nil
        }

        // Discard snapshots from previous calendar days so midnight resets cleanly.
        guard calendar.isDate(snapshot.dayStart, inSameDayAs: referenceDate) else {
            return nil
        }
        return snapshot
    }

    func saveSnapshot(_ snapshot: CalorieSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults().set(data, forKey: Keys.snapshot)
    }

    func todaySummary(referenceDate: Date = .now, calendar: Calendar = .current) -> CalorieSummary {
        let snapshot = loadSnapshot(referenceDate: referenceDate, calendar: calendar)
        return CalorieSummary(
            dailyGoal: dailyGoal,
            consumedCalories: snapshot?.consumedCalories ?? 0,
            exerciseCalories: snapshot?.exerciseCalories ?? 0,
            macros: snapshot?.macros ?? .zero
        )
    }

    // MARK: - Daily Calorie History

    func loadHistoryRecords() -> [DailyCalorieRecord] {
        guard let data = defaults().data(forKey: Keys.dailyHistory),
              let records = try? JSONDecoder().decode([DailyCalorieRecord].self, from: data) else {
            return []
        }
        return records
    }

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

    func reloadWidget() {
        WidgetCenter.shared.reloadTimelines(ofKind: CalorieSharedConfig.widgetKind)
        WidgetCenter.shared.reloadTimelines(ofKind: CalorieSharedConfig.historyWidgetKind)
    }
}
