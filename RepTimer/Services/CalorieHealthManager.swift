import Foundation
import HealthKit
import Observation

@MainActor
@Observable
final class CalorieHealthManager {
    static let shared = CalorieHealthManager()

    private let healthStore = HKHealthStore()
    private let store = CalorieStore.shared
    private var activeObserverQueries: [HKObserverQuery] = []
    private var calorieDayRequestID = 0

    var dailyGoal: Double
    var todaySummary: CalorieSummary
    var selectedCalorieDay: Date
    var selectedCalorieSummary: CalorieSummary
    var calorieHistory: CalorieHistory
    var sleepBedtimeGoal: SleepBedtimeGoal
    var sleepDurationGoal: SleepDurationGoal
    var selectedSleepMonth: Date
    var monthlySleepRecords: [Date: DailySleepRecord] = [:]
    var hasConnectedHealthKit: Bool
    var isSyncing = false
    var isLoadingCalorieDay = false
    var isLoadingSleep = false
    var lastUpdated: Date?
    var errorMessage: String?

    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    var isSelectedCalorieDayToday: Bool {
        Calendar.current.isDate(selectedCalorieDay, inSameDayAs: .now)
    }

    var canAdvanceCalorieDay: Bool {
        let today = Calendar.current.startOfDay(for: .now)
        return selectedCalorieDay < today
    }

    var monthlySleepSummary: MonthlySleepSummary {
        MonthlySleepSummary(
            monthStart: selectedSleepMonth,
            recordsByDay: monthlySleepRecords,
            bedtimeGoal: sleepBedtimeGoal,
            durationGoal: sleepDurationGoal
        )
    }

    var canAdvanceSleepMonth: Bool {
        let currentMonth = Self.startOfMonth(for: .now)
        return selectedSleepMonth < currentMonth
    }

    private var readTypes: Set<HKObjectType> {
        [
            HKQuantityType(.dietaryEnergyConsumed),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.dietaryProtein),
            HKQuantityType(.dietaryCarbohydrates),
            HKQuantityType(.dietaryFatTotal),
            HKCategoryType(.sleepAnalysis)
        ]
    }

    private init() {
        let initialGoal = store.dailyGoal
        let snapshot = store.loadSnapshot()
        let today = Calendar.current.startOfDay(for: .now)
        let initialTodaySummary = CalorieSummary(
            dailyGoal: initialGoal,
            consumedCalories: snapshot?.consumedCalories ?? 0,
            exerciseCalories: snapshot?.exerciseCalories ?? 0,
            macros: snapshot?.macros ?? .zero
        )
        dailyGoal = initialGoal
        hasConnectedHealthKit = store.hasConnectedHealthKit
        lastUpdated = snapshot?.updatedAt
        sleepBedtimeGoal = store.sleepBedtimeGoal
        sleepDurationGoal = store.sleepDurationGoal
        selectedSleepMonth = Self.startOfMonth(for: .now)
        selectedCalorieDay = today
        todaySummary = initialTodaySummary
        selectedCalorieSummary = initialTodaySummary
        calorieHistory = store.cachedHistory()
    }

    func updateDailyGoal(_ newGoal: Double) {
        let clamped = min(CalorieSharedConfig.maxDailyGoal, max(CalorieSharedConfig.minDailyGoal, newGoal.rounded()))
        store.dailyGoal = clamped
        dailyGoal = clamped
        todaySummary = CalorieSummary(
            dailyGoal: clamped,
            consumedCalories: todaySummary.consumedCalories,
            exerciseCalories: todaySummary.exerciseCalories,
            macros: todaySummary.macros
        )
        selectedCalorieSummary = CalorieSummary(
            dailyGoal: clamped,
            consumedCalories: selectedCalorieSummary.consumedCalories,
            exerciseCalories: selectedCalorieSummary.exerciseCalories,
            macros: selectedCalorieSummary.macros
        )
        calorieHistory = CalorieHistory(
            days: calorieHistory.days.map { day in
                CalorieHistoryDay(
                    dayStart: day.dayStart,
                    dailyGoal: clamped,
                    consumedCalories: day.consumedCalories,
                    exerciseCalories: day.exerciseCalories
                )
            }
        )
        store.reloadWidget()
    }

    func stepCalorieDay(by offset: Int) async {
        let calendar = Calendar.current
        guard let candidate = calendar.date(byAdding: .day, value: offset, to: selectedCalorieDay) else { return }
        let normalized = calendar.startOfDay(for: candidate)
        let today = calendar.startOfDay(for: .now)
        guard normalized <= today else { return }
        selectedCalorieDay = normalized
        await refreshSelectedCalorieDay(for: normalized)
    }

    func selectTodayCalories() async {
        let today = Calendar.current.startOfDay(for: .now)
        guard selectedCalorieDay != today else { return }
        selectedCalorieDay = today
        await refreshSelectedCalorieDay(for: today)
    }

    func updateSleepBedtimeGoal(_ newGoal: SleepBedtimeGoal) {
        store.sleepBedtimeGoal = newGoal
        sleepBedtimeGoal = newGoal
    }

    func updateSleepDurationGoal(_ newGoal: SleepDurationGoal) {
        store.sleepDurationGoal = newGoal
        sleepDurationGoal = newGoal
    }

    func stepSleepMonth(by offset: Int) async {
        let calendar = Calendar.current
        guard let candidate = calendar.date(byAdding: .month, value: offset, to: selectedSleepMonth) else { return }
        let normalized = Self.startOfMonth(for: candidate, calendar: calendar)
        let currentMonth = Self.startOfMonth(for: .now, calendar: calendar)
        guard normalized <= currentMonth else { return }
        selectedSleepMonth = normalized
        await refreshSleepMonth(for: normalized)
    }

    func selectCurrentSleepMonth() async {
        let currentMonth = Self.startOfMonth(for: .now)
        guard selectedSleepMonth != currentMonth else { return }
        selectedSleepMonth = currentMonth
        await refreshSleepMonth(for: currentMonth)
    }

    func requestAuthorizationAndSync() async {
        guard isHealthDataAvailable else {
            errorMessage = "Apple Health is not available on this device."
            return
        }

        errorMessage = nil
        isSyncing = true
        defer { isSyncing = false }

        do {
            try await healthStore.requestAuthorization(toShare: [], read: readTypes)
            store.hasConnectedHealthKit = true
            hasConnectedHealthKit = true
            registerBackgroundObserversIfNeeded()
            await refreshAllHealthData()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func handleAppBecameActive() async {
        dailyGoal = store.dailyGoal
        sleepBedtimeGoal = store.sleepBedtimeGoal
        sleepDurationGoal = store.sleepDurationGoal
        hasConnectedHealthKit = store.hasConnectedHealthKit

        guard isHealthDataAvailable, hasConnectedHealthKit else {
            todaySummary = store.todaySummary()
            if isSelectedCalorieDayToday {
                selectedCalorieSummary = todaySummary
            }
            calorieHistory = store.cachedHistory()
            return
        }

        registerBackgroundObserversIfNeeded()
        await requestNewlyAddedReadTypesIfNeeded()
        await refreshTodayCalories()
    }

    /// Refreshes today's calories & macros, the selected day's calories, the 7-day calorie history, and the selected month's sleep records.
    func refreshAllHealthData() async {
        guard isHealthDataAvailable, hasConnectedHealthKit else {
            todaySummary = store.todaySummary()
            selectedCalorieSummary = isSelectedCalorieDayToday
                ? todaySummary
                : CalorieSummary(dailyGoal: dailyGoal, consumedCalories: 0, exerciseCalories: 0)
            calorieHistory = store.cachedHistory()
            monthlySleepRecords = [:]
            return
        }

        await requestNewlyAddedReadTypesIfNeeded()
        let shouldRefreshPastDay = !isSelectedCalorieDayToday
        let targetDay = selectedCalorieDay
        async let todayTask: Void = refreshTodayCalories()
        async let historyTask: Void = refreshCalorieHistory()
        async let sleepTask: Void = refreshSleepMonth(for: selectedSleepMonth)
        if shouldRefreshPastDay {
            async let selectedDayTask: Void = refreshSelectedCalorieDay(for: targetDay)
            _ = await (todayTask, historyTask, sleepTask, selectedDayTask)
        } else {
            _ = await (todayTask, historyTask, sleepTask)
        }
    }

    /// Prompts users who connected Apple Health before macro or sleep tracking existed to grant newly added read types.
    /// HealthKit only reports `.shouldRequest` for undetermined types.
    private func requestNewlyAddedReadTypesIfNeeded() async {
        guard let status = try? await healthStore.statusForAuthorizationRequest(toShare: [], read: readTypes),
              status == .shouldRequest else { return }
        try? await healthStore.requestAuthorization(toShare: [], read: readTypes)
    }

    func refreshTodayCalories() async {
        guard isHealthDataAvailable else { return }

        isSyncing = true
        errorMessage = nil
        defer { isSyncing = false }

        let now = Date.now
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: now)

        do {
            async let consumed = fetchCumulativeSum(for: .dietaryEnergyConsumed, unit: .kilocalorie(), start: startOfDay, end: now)
            async let exercise = fetchCumulativeSum(for: .activeEnergyBurned, unit: .kilocalorie(), start: startOfDay, end: now)
            async let protein = fetchCumulativeSum(for: .dietaryProtein, unit: .gram(), start: startOfDay, end: now)
            async let carbs = fetchCumulativeSum(for: .dietaryCarbohydrates, unit: .gram(), start: startOfDay, end: now)
            async let fat = fetchCumulativeSum(for: .dietaryFatTotal, unit: .gram(), start: startOfDay, end: now)

            let (consumedValue, exerciseValue) = try await (consumed, exercise)
            let (proteinValue, carbsValue, fatValue) = try await (protein, carbs, fat)
            let macros = MacroNutrients(
                proteinGrams: proteinValue,
                carbsGrams: carbsValue,
                fatGrams: fatValue
            )
            let snapshot = CalorieSnapshot(
                consumedCalories: consumedValue,
                exerciseCalories: exerciseValue,
                dayStart: startOfDay,
                updatedAt: now,
                proteinGrams: proteinValue,
                carbsGrams: carbsValue,
                fatGrams: fatValue
            )

            store.saveSnapshot(snapshot)
            store.saveHistoryRecords(
                [
                    DailyCalorieRecord(
                        dayStart: startOfDay,
                        consumedCalories: consumedValue,
                        exerciseCalories: exerciseValue
                    )
                ],
                calendar: calendar
            )
            lastUpdated = now
            todaySummary = CalorieSummary(
                dailyGoal: store.dailyGoal,
                consumedCalories: consumedValue,
                exerciseCalories: exerciseValue,
                macros: macros
            )
            if calendar.isDate(selectedCalorieDay, inSameDayAs: startOfDay) {
                selectedCalorieSummary = todaySummary
            }
            calorieHistory = store.cachedHistory(referenceDate: now, calendar: calendar)
            store.reloadWidget()
        } catch let hkError as HKError where hkError.code == .errorDatabaseInaccessible {
            // Device locked while syncing in background; keep cached summary intact.
            todaySummary = store.todaySummary(referenceDate: now, calendar: calendar)
            if calendar.isDate(selectedCalorieDay, inSameDayAs: startOfDay) {
                selectedCalorieSummary = todaySummary
            }
            calorieHistory = store.cachedHistory(referenceDate: now, calendar: calendar)
        } catch {
            errorMessage = error.localizedDescription
            todaySummary = store.todaySummary(referenceDate: now, calendar: calendar)
            if calendar.isDate(selectedCalorieDay, inSameDayAs: startOfDay) {
                selectedCalorieSummary = todaySummary
            }
            calorieHistory = store.cachedHistory(referenceDate: now, calendar: calendar)
        }
    }

    func refreshSelectedCalorieDay(for dayStart: Date? = nil) async {
        let calendar = Calendar.current
        let targetDay = calendar.startOfDay(for: dayStart ?? selectedCalorieDay)
        let today = calendar.startOfDay(for: .now)

        if targetDay == today {
            calorieDayRequestID += 1
            isLoadingCalorieDay = false
            selectedCalorieSummary = todaySummary
            if isHealthDataAvailable, hasConnectedHealthKit {
                await refreshTodayCalories()
            }
            return
        }

        guard isHealthDataAvailable, hasConnectedHealthKit,
              let nextDayStart = calendar.date(byAdding: .day, value: 1, to: targetDay) else {
            if targetDay == selectedCalorieDay {
                selectedCalorieSummary = CalorieSummary(
                    dailyGoal: store.dailyGoal,
                    consumedCalories: 0,
                    exerciseCalories: 0
                )
            }
            return
        }

        calorieDayRequestID += 1
        let requestID = calorieDayRequestID
        isLoadingCalorieDay = true
        defer {
            if requestID == calorieDayRequestID {
                isLoadingCalorieDay = false
            }
        }

        do {
            async let consumed = fetchCumulativeSum(for: .dietaryEnergyConsumed, unit: .kilocalorie(), start: targetDay, end: nextDayStart)
            async let exercise = fetchCumulativeSum(for: .activeEnergyBurned, unit: .kilocalorie(), start: targetDay, end: nextDayStart)
            async let protein = fetchCumulativeSum(for: .dietaryProtein, unit: .gram(), start: targetDay, end: nextDayStart)
            async let carbs = fetchCumulativeSum(for: .dietaryCarbohydrates, unit: .gram(), start: targetDay, end: nextDayStart)
            async let fat = fetchCumulativeSum(for: .dietaryFatTotal, unit: .gram(), start: targetDay, end: nextDayStart)

            let (consumedValue, exerciseValue) = try await (consumed, exercise)
            let (proteinValue, carbsValue, fatValue) = try await (protein, carbs, fat)

            // Guard against stale async completions when rapidly stepping across days.
            guard requestID == calorieDayRequestID, targetDay == selectedCalorieDay else { return }

            selectedCalorieSummary = CalorieSummary(
                dailyGoal: store.dailyGoal,
                consumedCalories: consumedValue,
                exerciseCalories: exerciseValue,
                macros: MacroNutrients(
                    proteinGrams: proteinValue,
                    carbsGrams: carbsValue,
                    fatGrams: fatValue
                )
            )
        } catch let hkError as HKError where hkError.code == .errorDatabaseInaccessible {
            guard requestID == calorieDayRequestID, targetDay == selectedCalorieDay else { return }
            if let cached = calorieHistory.days.first(where: { calendar.isDate($0.dayStart, inSameDayAs: targetDay) }) {
                selectedCalorieSummary = CalorieSummary(
                    dailyGoal: store.dailyGoal,
                    consumedCalories: cached.consumedCalories,
                    exerciseCalories: cached.exerciseCalories
                )
            }
        } catch {
            guard requestID == calorieDayRequestID else { return }
            errorMessage = error.localizedDescription
        }
    }

    func refreshCalorieHistory(dayCount: Int = CalorieHistory.maxDayCount) async {
        let now = Date.now
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        guard isHealthDataAvailable, hasConnectedHealthKit,
              let start = calendar.date(byAdding: .day, value: -(max(1, dayCount) - 1), to: today) else {
            calorieHistory = store.cachedHistory(dayCount: dayCount, referenceDate: now, calendar: calendar)
            return
        }

        do {
            async let consumed = fetchDailySums(for: .dietaryEnergyConsumed, start: start, end: now, calendar: calendar)
            async let exercise = fetchDailySums(for: .activeEnergyBurned, start: start, end: now, calendar: calendar)
            let (consumedByDay, exerciseByDay) = try await (consumed, exercise)

            let history = CalorieHistory.build(
                dayCount: dayCount,
                dailyGoal: store.dailyGoal,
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
            calorieHistory = history
        } catch let hkError as HKError where hkError.code == .errorDatabaseInaccessible {
            calorieHistory = store.cachedHistory(dayCount: dayCount, referenceDate: now, calendar: calendar)
        } catch {
            calorieHistory = store.cachedHistory(dayCount: dayCount, referenceDate: now, calendar: calendar)
        }
    }

    func refreshSleepMonth(for monthStart: Date? = nil) async {
        let calendar = Calendar.current
        let targetMonth = Self.startOfMonth(for: monthStart ?? selectedSleepMonth, calendar: calendar)

        guard isHealthDataAvailable, hasConnectedHealthKit,
              let nextMonthStart = calendar.date(byAdding: .month, value: 1, to: targetMonth),
              let queryStart = calendar.date(byAdding: .hour, value: 12, to: targetMonth),
              let queryEnd = calendar.date(byAdding: .hour, value: 18, to: nextMonthStart) else {
            if targetMonth == selectedSleepMonth {
                monthlySleepRecords = [:]
            }
            return
        }

        isLoadingSleep = true
        defer { isLoadingSleep = false }

        do {
            let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: queryEnd, options: [])
            let samplePredicate = HKSamplePredicate.categorySample(
                type: HKCategoryType(.sleepAnalysis),
                predicate: predicate
            )
            let descriptor = HKSampleQueryDescriptor(
                predicates: [samplePredicate],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
            )
            let samples = try await descriptor.result(for: healthStore)
            let asleepValues = HKCategoryValueSleepAnalysis.allAsleepValues

            let intervals: [SleepSampleInterval] = samples.compactMap { sample in
                guard let category = HKCategoryValueSleepAnalysis(rawValue: sample.value) else {
                    return nil
                }
                if asleepValues.contains(category) {
                    return SleepSampleInterval(startDate: sample.startDate, endDate: sample.endDate, isAsleep: true)
                }
                if category == .inBed {
                    return SleepSampleInterval(startDate: sample.startDate, endDate: sample.endDate, isAsleep: false)
                }
                return nil
            }

            let extracted = MonthlySleepSummary.extractNightlyRecords(
                from: intervals,
                forMonthStarting: targetMonth,
                calendar: calendar
            )

            // Guard against stale async completions when the user rapidly steps between months.
            if targetMonth == selectedSleepMonth {
                monthlySleepRecords = extracted
            }
        } catch let hkError as HKError where hkError.code == .errorDatabaseInaccessible {
            // Keep existing records when device is locked.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Registers HealthKit observer queries synchronously so cold background launches from
    /// HealthKit Background Delivery immediately receive pending sample updates.
    func registerBackgroundObserversIfNeeded() {
        hasConnectedHealthKit = store.hasConnectedHealthKit
        guard isHealthDataAvailable, hasConnectedHealthKit, activeObserverQueries.isEmpty else { return }

        let sampleTypes: [HKQuantityType] = [
            HKQuantityType(.dietaryEnergyConsumed),
            HKQuantityType(.activeEnergyBurned)
        ]

        for sampleType in sampleTypes {
            let query = HKObserverQuery(sampleType: sampleType, predicate: nil) { _, completionHandler, error in
                guard error == nil else {
                    completionHandler()
                    return
                }

                Task { @MainActor in
                    await CalorieHealthManager.shared.refreshTodayCalories()
                    completionHandler()
                }
            }

            healthStore.execute(query)
            activeObserverQueries.append(query)

            Task {
                do {
                    try await healthStore.enableBackgroundDelivery(for: sampleType, frequency: .immediate)
                } catch {
                    // Background delivery is unavailable on Simulator; foreground and widget refreshes still operate.
                }
            }
        }
    }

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

    static func startOfMonth(for date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? calendar.startOfDay(for: date)
    }
}
