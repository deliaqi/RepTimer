import Foundation

enum CalorieSharedConfig {
    static let appGroupID = "group.com.colin.RepTimer.shared"
    static let widgetKind = "DailyCaloriesWidget"
    static let historyWidgetKind = "CalorieHistoryWidget"
    static let defaultDailyGoal: Double = 2000
    static let minDailyGoal: Double = 500
    static let maxDailyGoal: Double = 10000
    static let settingsDeepLinkScheme = "reptimer"
    static let settingsDeepLinkHost = "calories-settings"

    static var settingsDeepLinkURL: URL? {
        URL(string: "\(settingsDeepLinkScheme)://\(settingsDeepLinkHost)")
    }
}

/// Macronutrient categories tracked alongside daily calories.
enum MacroKind: CaseIterable, Sendable {
    case protein
    case carbs
    case fat

    var title: String {
        switch self {
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        }
    }

    /// Energy density used to convert a calorie share into grams.
    var kilocaloriesPerGram: Double {
        switch self {
        case .protein, .carbs: 4
        case .fat: 9
        }
    }

    /// Recommended share of the total daily calorie goal (30% protein / 40% carbs / 30% fat).
    var recommendedCalorieShare: Double {
        switch self {
        case .protein: 0.30
        case .carbs: 0.40
        case .fat: 0.30
        }
    }
}

/// Grams of each macronutrient consumed today.
struct MacroNutrients: Equatable, Sendable {
    var proteinGrams: Double
    var carbsGrams: Double
    var fatGrams: Double

    static let zero = MacroNutrients(proteinGrams: 0, carbsGrams: 0, fatGrams: 0)

    func grams(for kind: MacroKind) -> Double {
        switch kind {
        case .protein: proteinGrams
        case .carbs: carbsGrams
        case .fat: fatGrams
        }
    }
}

/// Consumed vs. recommended grams for a single macronutrient.
struct MacroProgress: Identifiable, Sendable {
    let kind: MacroKind
    let consumedGrams: Double
    let recommendedGrams: Double

    var id: MacroKind { kind }

    /// Unclamped fraction of the recommended intake (may exceed 1).
    var fraction: Double {
        guard recommendedGrams > 0 else { return consumedGrams > 0 ? 1 : 0 }
        return max(0, consumedGrams / recommendedGrams)
    }

    var percentage: Int {
        Int((fraction * 100).rounded())
    }
}

struct CalorieSummary: Equatable, Sendable {
    let dailyGoal: Double
    let consumedCalories: Double
    let exerciseCalories: Double
    var macros: MacroNutrients = .zero

    /// Recommended grams of a macronutrient, derived from the base daily calorie goal.
    func recommendedGrams(for kind: MacroKind) -> Double {
        max(0, dailyGoal) * kind.recommendedCalorieShare / kind.kilocaloriesPerGram
    }

    var macroProgress: [MacroProgress] {
        MacroKind.allCases.map { kind in
            MacroProgress(
                kind: kind,
                consumedGrams: macros.grams(for: kind),
                recommendedGrams: recommendedGrams(for: kind)
            )
        }
    }

    /// Effective calorie budget for the day: daily goal plus active exercise calories burned.
    var effectiveBudget: Double {
        max(0, dailyGoal + exerciseCalories)
    }

    /// Remaining calories for the day: dailyGoal - consumedCalories + exerciseCalories.
    var remainingCalories: Double {
        dailyGoal - consumedCalories + exerciseCalories
    }

    var isOverBudget: Bool {
        remainingCalories < 0
    }

    var overageCalories: Double {
        max(0, -remainingCalories)
    }

    /// Rounded absolute calorie value shown in the center of the ring.
    var displayValue: Int {
        Int(abs(remainingCalories).rounded())
    }

    var statusLabel: String {
        isOverBudget ? "Over" : "Remaining"
    }

    /// Fraction of the effective budget consumed (clamped 0...1).
    var consumedFraction: Double {
        guard effectiveBudget > 0 else { return consumedCalories > 0 ? 1 : 0 }
        return min(1, max(0, consumedCalories / effectiveBudget))
    }

    /// Fraction of the effective budget coming from the base daily goal (clamped 0...1).
    /// Marks the ring boundary between the base goal allowance and calories added by activities.
    var goalBudgetFraction: Double {
        guard effectiveBudget > 0 else { return 1 }
        return min(1, max(0, dailyGoal / effectiveBudget))
    }

    /// Fraction of the effective budget added by active exercise calories (clamped 0...1).
    var exerciseBudgetFraction: Double {
        guard effectiveBudget > 0 else { return 0 }
        return min(1, max(0, exerciseCalories / effectiveBudget))
    }

    /// Fraction of the ring representing the over-budget excess (clamped 0...1).
    var overBudgetFraction: Double {
        guard isOverBudget else { return 0 }
        guard effectiveBudget > 0 else { return 1 }
        return min(1, max(0, overageCalories / effectiveBudget))
    }
}

struct CalorieSnapshot: Codable, Equatable, Sendable {
    let consumedCalories: Double
    let exerciseCalories: Double
    let dayStart: Date
    let updatedAt: Date
    // Macro grams shared with the medium widget. Optional so older snapshots still decode.
    var proteinGrams: Double?
    var carbsGrams: Double?
    var fatGrams: Double?

    var macros: MacroNutrients {
        MacroNutrients(
            proteinGrams: proteinGrams ?? 0,
            carbsGrams: carbsGrams ?? 0,
            fatGrams: fatGrams ?? 0
        )
    }
}

/// Consumed and active calories recorded for a single calendar day.
/// Shared in the App Group cache with the calorie history widget.
struct DailyCalorieRecord: Codable, Equatable, Sendable {
    let dayStart: Date
    let consumedCalories: Double
    let exerciseCalories: Double
}

/// One bar in the calorie history chart: calories consumed vs. that day's calorie budget.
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

    var remainingCalories: Double {
        budget - consumedCalories
    }

    var isOverBudget: Bool {
        consumedCalories > budget + 0.5
    }

    var hasConsumedData: Bool {
        consumedCalories >= 0.5
    }
}

struct CalorieHistory: Equatable, Sendable {
    /// Days ordered oldest -> newest. The last element is always "today" relative to the reference date.
    let days: [CalorieHistoryDay]

    static let maxDayCount = 7

    var todayStart: Date? {
        days.last?.dayStart
    }

    static func chartMaximum(for days: [CalorieHistoryDay]) -> Double {
        let peak = days.map { max($0.budget, $0.consumedCalories) }.max() ?? 0
        return max(1, peak)
    }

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
}
