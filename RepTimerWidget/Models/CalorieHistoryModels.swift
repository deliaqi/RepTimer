import Foundation

/// Consumed and active calories recorded for a single calendar day.
/// Cached in the App Group so the history widget can still render while HealthKit is locked.
struct DailyCalorieRecord: Codable, Equatable, Sendable {
    let dayStart: Date
    let consumedCalories: Double
    let exerciseCalories: Double
}

/// One bar group in the calorie history widget: calories consumed vs. that day's calorie budget.
struct CalorieHistoryDay: Identifiable, Equatable, Sendable {
    let dayStart: Date
    let dailyGoal: Double
    let consumedCalories: Double
    let exerciseCalories: Double

    var id: Date { dayStart }

    /// Effective budget for the day: base daily goal plus active calories burned.
    var budget: Double {
        max(0, dailyGoal + max(0, exerciseCalories))
    }

    var isOverBudget: Bool {
        consumedCalories > budget + 0.5
    }

    var hasConsumedData: Bool {
        consumedCalories >= 0.5
    }
}

struct CalorieHistory: Equatable, Sendable {
    /// Days ordered oldest → newest. The last element is always "today" relative to the entry date.
    let days: [CalorieHistoryDay]

    /// Number of days fetched, covering the largest (medium) widget layout.
    static let maxDayCount = 7

    var todayStart: Date? {
        days.last?.dayStart
    }

    func lastDays(_ count: Int) -> [CalorieHistoryDay] {
        Array(days.suffix(count))
    }

    /// Largest consumed or budget value across the given days, used to scale bar heights.
    static func chartMaximum(for days: [CalorieHistoryDay]) -> Double {
        let peak = days.map { max($0.budget, $0.consumedCalories) }.max() ?? 0
        return max(1, peak)
    }

    /// Shifts the window forward by one day at midnight: drops the oldest day and appends an empty "today".
    func rolledOver(toDayStarting dayStart: Date) -> CalorieHistory {
        guard let latest = days.last else { return self }
        var shifted = Array(days.dropFirst())
        shifted.append(
            CalorieHistoryDay(
                dayStart: dayStart,
                dailyGoal: latest.dailyGoal,
                consumedCalories: 0,
                exerciseCalories: 0
            )
        )
        return CalorieHistory(days: shifted)
    }

    /// Builds a history ending today, looking up each day's values through `record(for:)`.
    /// Days without a record are treated as zero consumed / zero active calories.
    static func build(
        dayCount: Int,
        dailyGoal: Double,
        referenceDate: Date,
        calendar: Calendar,
        record: (Date) -> DailyCalorieRecord?
    ) -> CalorieHistory {
        let today = calendar.startOfDay(for: referenceDate)
        let days = (0..<max(1, dayCount)).reversed().compactMap { offset -> CalorieHistoryDay? in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let values = record(day)
            return CalorieHistoryDay(
                dayStart: day,
                dailyGoal: dailyGoal,
                consumedCalories: values?.consumedCalories ?? 0,
                exerciseCalories: values?.exerciseCalories ?? 0
            )
        }
        return CalorieHistory(days: days)
    }

    static func sample(
        dailyGoal: Double = 2000,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> CalorieHistory {
        let samples: [(consumed: Double, exercise: Double)] = [
            (1820, 310),
            (2410, 180),
            (1960, 420),
            (2150, 0),
            (1640, 260),
            (2580, 320),
            (1150, 350)
        ]
        let today = calendar.startOfDay(for: referenceDate)
        let days = samples.enumerated().compactMap { index, sample -> CalorieHistoryDay? in
            let offset = samples.count - 1 - index
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return CalorieHistoryDay(
                dayStart: day,
                dailyGoal: dailyGoal,
                consumedCalories: sample.consumed,
                exerciseCalories: sample.exercise
            )
        }
        return CalorieHistory(days: days)
    }
}

struct CalorieHistoryReadResult: Sendable {
    let history: CalorieHistory
    let isConfigured: Bool
}
