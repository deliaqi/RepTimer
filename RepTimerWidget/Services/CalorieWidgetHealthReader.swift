import Foundation
import HealthKit

final class CalorieWidgetHealthReader: Sendable {
    static let shared = CalorieWidgetHealthReader()

    private let healthStore = HKHealthStore()
    private let store = CalorieWidgetStore.shared

    func fetchTodaySummary(now: Date = .now, calendar: Calendar = .current) async -> CalorieWidgetReadResult {
        let goal = store.dailyGoal
        let isConfigured = store.hasConnectedHealthKit

        guard HKHealthStore.isHealthDataAvailable(), isConfigured else {
            return CalorieWidgetReadResult(
                summary: store.cachedSummary(referenceDate: now, calendar: calendar),
                isConfigured: isConfigured
            )
        }

        let startOfDay = calendar.startOfDay(for: now)

        do {
            async let consumed = fetchCumulativeSum(for: .dietaryEnergyConsumed, unit: .kilocalorie(), start: startOfDay, end: now)
            async let exercise = fetchCumulativeSum(for: .activeEnergyBurned, unit: .kilocalorie(), start: startOfDay, end: now)
            async let protein = fetchCumulativeSum(for: .dietaryProtein, unit: .gram(), start: startOfDay, end: now)
            async let carbs = fetchCumulativeSum(for: .dietaryCarbohydrates, unit: .gram(), start: startOfDay, end: now)
            async let fat = fetchCumulativeSum(for: .dietaryFatTotal, unit: .gram(), start: startOfDay, end: now)

            let (consumedValue, exerciseValue) = try await (consumed, exercise)
            let macros = try await MacroNutrients(proteinGrams: protein, carbsGrams: carbs, fatGrams: fat)
            let snapshot = CalorieSnapshot(
                consumedCalories: consumedValue,
                exerciseCalories: exerciseValue,
                dayStart: startOfDay,
                updatedAt: now,
                proteinGrams: macros.proteinGrams,
                carbsGrams: macros.carbsGrams,
                fatGrams: macros.fatGrams
            )
            store.saveSnapshot(snapshot)

            return CalorieWidgetReadResult(
                summary: CalorieSummary(
                    dailyGoal: goal,
                    consumedCalories: consumedValue,
                    exerciseCalories: exerciseValue,
                    macros: macros
                ),
                isConfigured: true
            )
        } catch {
            // HealthKit is encrypted when the iPhone is locked (.errorDatabaseInaccessible).
            // Fall back to the latest App Group snapshot for today.
            return CalorieWidgetReadResult(
                summary: store.cachedSummary(referenceDate: now, calendar: calendar),
                isConfigured: true
            )
        }
    }

    /// Fetches consumed and active calories for each of the last `dayCount` days (including today).
    func fetchDailyHistory(
        dayCount: Int = CalorieHistory.maxDayCount,
        now: Date = .now,
        calendar: Calendar = .current
    ) async -> CalorieHistoryReadResult {
        let goal = store.dailyGoal
        let isConfigured = store.hasConnectedHealthKit
        let today = calendar.startOfDay(for: now)

        guard HKHealthStore.isHealthDataAvailable(), isConfigured,
              let start = calendar.date(byAdding: .day, value: -(max(1, dayCount) - 1), to: today) else {
            return CalorieHistoryReadResult(
                history: store.cachedHistory(dayCount: dayCount, referenceDate: now, calendar: calendar),
                isConfigured: isConfigured
            )
        }

        do {
            async let consumed = fetchDailySums(for: .dietaryEnergyConsumed, start: start, end: now, calendar: calendar)
            async let exercise = fetchDailySums(for: .activeEnergyBurned, start: start, end: now, calendar: calendar)
            let (consumedByDay, exerciseByDay) = try await (consumed, exercise)

            let history = CalorieHistory.build(
                dayCount: dayCount,
                dailyGoal: goal,
                referenceDate: now,
                calendar: calendar
            ) { day in
                DailyCalorieRecord(
                    dayStart: day,
                    consumedCalories: consumedByDay[day] ?? 0,
                    exerciseCalories: exerciseByDay[day] ?? 0
                )
            }

            store.saveHistoryRecords(
                history.days.map {
                    DailyCalorieRecord(
                        dayStart: $0.dayStart,
                        consumedCalories: $0.consumedCalories,
                        exerciseCalories: $0.exerciseCalories
                    )
                },
                calendar: calendar
            )

            return CalorieHistoryReadResult(history: history, isConfigured: true)
        } catch {
            // HealthKit is encrypted while the device is locked; fall back to the cached history.
            return CalorieHistoryReadResult(
                history: store.cachedHistory(dayCount: dayCount, referenceDate: now, calendar: calendar),
                isConfigured: true
            )
        }
    }

    /// Daily kilocalorie sums keyed by the start of each calendar day.
    private func fetchDailySums(
        for identifier: HKQuantityTypeIdentifier,
        start: Date,
        end: Date,
        calendar: Calendar
    ) async throws -> [Date: Double] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let samplePredicate = HKSamplePredicate.quantitySample(
            type: HKQuantityType(identifier),
            predicate: predicate
        )
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: samplePredicate,
            options: .cumulativeSum,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        let collection = try await descriptor.result(for: healthStore)

        var sums: [Date: Double] = [:]
        for statistics in collection.statistics() {
            let day = calendar.startOfDay(for: statistics.startDate)
            sums[day, default: 0] += statistics.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
        }
        return sums
    }

    private func fetchCumulativeSum(
        for identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        start: Date,
        end: Date
    ) async throws -> Double {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let samplePredicate = HKSamplePredicate.quantitySample(
            type: HKQuantityType(identifier),
            predicate: predicate
        )
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: samplePredicate,
            options: .cumulativeSum
        )
        let statistics = try await descriptor.result(for: healthStore)
        return statistics?.sumQuantity()?.doubleValue(for: unit) ?? 0
    }
}
