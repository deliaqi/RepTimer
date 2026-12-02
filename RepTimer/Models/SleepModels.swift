import Foundation

/// Shared formatting for sleep durations in minutes.
enum SleepDurationFormatter {
    static func format(minutes: Int, compact: Bool = false) -> String {
        let clamped = max(0, minutes)
        let hours = clamped / 60
        let remainder = clamped % 60
        if hours == 0 {
            return "\(remainder)m"
        }
        if remainder == 0 {
            return "\(hours)h"
        }
        return compact ? "\(hours)h\(remainder)m" : "\(hours)h \(remainder)m"
    }
}

/// Target bedtime used to evaluate whether a night's sleep reached the goal (at or before this time).
struct SleepBedtimeGoal: Codable, Equatable, Sendable {
    let hour: Int
    let minute: Int

    static let defaultGoal = SleepBedtimeGoal(hour: 23, minute: 0)

    init(hour: Int, minute: Int) {
        self.hour = ((hour % 24) + 24) % 24
        self.minute = max(0, min(59, minute))
    }

    init(from date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: components.hour ?? 23, minute: components.minute ?? 0)
    }

    /// Monotonic minutes elapsed since 12:00 PM on a sleep night (12:00 PM = 0 ... 11:59 AM next day = 1439).
    /// Allows comparing bedtimes cleanly across midnight (e.g. 11:45 PM < 12:15 AM).
    var minutesSinceNoon: Int {
        Self.minutesSinceNoon(hour: hour, minute: minute)
    }

    static func minutesSinceNoon(hour: Int, minute: Int) -> Int {
        let normalizedHour = ((hour % 24) + 24) % 24
        let adjustedHour = normalizedHour >= 12 ? (normalizedHour - 12) : (normalizedHour + 12)
        return adjustedHour * 60 + max(0, min(59, minute))
    }

    static func hourAndMinute(fromMinutesSinceNoon minutes: Int) -> (hour: Int, minute: Int) {
        let wrapped = ((minutes % 1440) + 1440) % 1440
        let totalMinutesFromMidnight = (wrapped + 12 * 60) % 1440
        return (totalMinutesFromMidnight / 60, totalMinutesFromMidnight % 60)
    }

    func date(on referenceDate: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: referenceDate) ?? referenceDate
    }

    func formattedTime(calendar: Calendar = .current) -> String {
        date(calendar: calendar).formatted(date: .omitted, time: .shortened)
    }
}

/// Target nightly sleep duration used to evaluate whether a night met the duration goal.
struct SleepDurationGoal: Codable, Equatable, Sendable {
    static let minMinutes = 4 * 60
    static let maxMinutes = 12 * 60
    static let stepMinutes = 15
    static let defaultGoal = SleepDurationGoal(totalMinutes: 8 * 60)

    let totalMinutes: Int

    init(totalMinutes: Int) {
        self.totalMinutes = min(Self.maxMinutes, max(Self.minMinutes, totalMinutes))
    }

    var formattedDuration: String {
        SleepDurationFormatter.format(minutes: totalMinutes, compact: false)
    }
}

/// Raw interval extracted from HealthKit sleep analysis samples.
struct SleepSampleInterval: Sendable {
    let startDate: Date
    let endDate: Date
    let isAsleep: Bool
}

/// Summarized primary sleep session attributed to a single calendar night.
struct DailySleepRecord: Identifiable, Codable, Equatable, Sendable {
    /// Start of the calendar day representing the night the user went to bed.
    /// Sleep starting from 12:00 PM to 11:59 PM belongs to that day; sleep starting from 12:00 AM to 11:59 AM
    /// belongs to the previous calendar day.
    let nightDate: Date
    let bedtime: Date
    let wakeTime: Date
    let asleepDuration: TimeInterval
    let isInBedFallback: Bool

    var id: Date { nightDate }

    var roundedDurationMinutes: Int {
        max(0, Int((asleepDuration / 60).rounded()))
    }

    func bedtimeMinutesSinceNoon(calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: bedtime)
        return SleepBedtimeGoal.minutesSinceNoon(
            hour: components.hour ?? 0,
            minute: components.minute ?? 0
        )
    }

    /// True when the user went to bed at or earlier than the bedtime goal.
    func reachedGoal(_ goal: SleepBedtimeGoal, calendar: Calendar = .current) -> Bool {
        bedtimeMinutesSinceNoon(calendar: calendar) <= goal.minutesSinceNoon
    }

    /// Signed difference in minutes relative to the bedtime goal.
    /// Negative values mean earlier than the goal; positive values mean later than the goal.
    func minutesRelativeToGoal(_ goal: SleepBedtimeGoal, calendar: Calendar = .current) -> Int {
        bedtimeMinutesSinceNoon(calendar: calendar) - goal.minutesSinceNoon
    }

    /// True when the user slept at least as long as the duration goal.
    func reachedDurationGoal(_ goal: SleepDurationGoal) -> Bool {
        roundedDurationMinutes >= goal.totalMinutes
    }

    /// Signed difference in minutes relative to the duration goal.
    /// Positive values mean longer than the goal; negative values mean shorter than the goal.
    func durationMinutesRelativeToGoal(_ goal: SleepDurationGoal) -> Int {
        roundedDurationMinutes - goal.totalMinutes
    }

    /// Compact bedtime string sized to fit comfortably inside a 7-column monthly calendar cell.
    func compactBedtimeText(calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.hour, .minute], from: bedtime)
        let hour24 = components.hour ?? 0
        let minute = components.minute ?? 0

        if Self.uses24HourClock() {
            return String(format: "%02d:%02d", hour24, minute)
        }

        let suffix = hour24 >= 12 ? "p" : "a"
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        return String(format: "%d:%02d%@", hour12, minute, suffix)
    }

    /// Compact duration string sized to fit comfortably inside a 7-column monthly calendar cell.
    var compactDurationText: String {
        SleepDurationFormatter.format(minutes: roundedDurationMinutes, compact: true)
    }

    var formattedBedtime: String {
        bedtime.formatted(date: .omitted, time: .shortened)
    }

    var formattedWakeTime: String {
        wakeTime.formatted(date: .omitted, time: .shortened)
    }

    var formattedDuration: String {
        SleepDurationFormatter.format(minutes: roundedDurationMinutes, compact: false)
    }

    private static func uses24HourClock() -> Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
        return !format.contains("a")
    }
}

/// Aggregates nightly sleep records for a calendar month and evaluates bedtime and duration goal attainment.
struct MonthlySleepSummary: Equatable, Sendable {
    let monthStart: Date
    let recordsByDay: [Date: DailySleepRecord]
    let bedtimeGoal: SleepBedtimeGoal
    let durationGoal: SleepDurationGoal

    var trackedDaysCount: Int {
        recordsByDay.count
    }

    func daysReachingBedtimeGoal(calendar: Calendar = .current) -> Int {
        recordsByDay.values.filter { $0.reachedGoal(bedtimeGoal, calendar: calendar) }.count
    }

    func daysReachingDurationGoal() -> Int {
        recordsByDay.values.filter { $0.reachedDurationGoal(durationGoal) }.count
    }

    func formattedAverageBedtime(calendar: Calendar = .current) -> String? {
        guard !recordsByDay.isEmpty else { return nil }
        let totalMinutes = recordsByDay.values.reduce(0) { partial, record in
            partial + record.bedtimeMinutesSinceNoon(calendar: calendar)
        }
        let averageMinutes = Int((Double(totalMinutes) / Double(recordsByDay.count)).rounded())
        let (hour, minute) = SleepBedtimeGoal.hourAndMinute(fromMinutesSinceNoon: averageMinutes)
        return SleepBedtimeGoal(hour: hour, minute: minute).formattedTime(calendar: calendar)
    }

    func formattedAverageDuration() -> String? {
        guard !recordsByDay.isEmpty else { return nil }
        let totalMinutes = recordsByDay.values.reduce(0) { partial, record in
            partial + record.roundedDurationMinutes
        }
        let averageMinutes = Int((Double(totalMinutes) / Double(recordsByDay.count)).rounded())
        return SleepDurationFormatter.format(minutes: averageMinutes, compact: false)
    }

    /// Clusters raw HealthKit sleep samples into nightly primary sleep sessions for the target month.
    static func extractNightlyRecords(
        from samples: [SleepSampleInterval],
        forMonthStarting monthStart: Date,
        calendar: Calendar = .current
    ) -> [Date: DailySleepRecord] {
        guard let normalizedMonthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: monthStart)
        ),
        let nextMonthStart = calendar.date(byAdding: .month, value: 1, to: normalizedMonthStart) else {
            return [:]
        }

        let asleepSessions = buildNightlyRecords(
            from: samples.filter(\.isAsleep),
            isInBedFallback: false,
            monthStart: normalizedMonthStart,
            nextMonthStart: nextMonthStart,
            calendar: calendar
        )
        let inBedSessions = buildNightlyRecords(
            from: samples.filter { !$0.isAsleep },
            isInBedFallback: true,
            monthStart: normalizedMonthStart,
            nextMonthStart: nextMonthStart,
            calendar: calendar
        )

        var merged = asleepSessions
        for (night, record) in inBedSessions where merged[night] == nil {
            merged[night] = record
        }
        return merged
    }

    private static func buildNightlyRecords(
        from samples: [SleepSampleInterval],
        isInBedFallback: Bool,
        monthStart: Date,
        nextMonthStart: Date,
        calendar: Calendar
    ) -> [Date: DailySleepRecord] {
        let validSamples = samples
            .filter { $0.endDate > $0.startDate }
            .sorted { $0.startDate < $1.startDate }

        guard !validSamples.isEmpty else { return [:] }

        // Group consecutive samples separated by up to 2 hours into a single sleep session
        // so brief nighttime awakenings don't split one night into two sessions.
        let maxIntraSessionGap: TimeInterval = 2 * 3600
        var clusters: [[SleepSampleInterval]] = []
        var currentCluster: [SleepSampleInterval] = [validSamples[0]]
        var currentClusterEnd = validSamples[0].endDate

        for sample in validSamples.dropFirst() {
            if sample.startDate <= currentClusterEnd.addingTimeInterval(maxIntraSessionGap) {
                currentCluster.append(sample)
                currentClusterEnd = max(currentClusterEnd, sample.endDate)
            } else {
                clusters.append(currentCluster)
                currentCluster = [sample]
                currentClusterEnd = sample.endDate
            }
        }
        clusters.append(currentCluster)

        var bestByNight: [Date: DailySleepRecord] = [:]

        for cluster in clusters {
            guard let firstSample = cluster.first else { continue }
            let bedtime = firstSample.startDate
            let wakeTime = cluster.map(\.endDate).max() ?? firstSample.endDate
            let duration = unionDuration(of: cluster)

            // Ignore brief daytime naps (12:00 PM - 5:59 PM under 3 hours) so they aren't mistaken for bedtime.
            let startHour = calendar.component(.hour, from: bedtime)
            if (12..<18).contains(startHour), duration < 3 * 3600 {
                continue
            }

            let startDay = calendar.startOfDay(for: bedtime)
            let nightDate: Date
            if startHour >= 12 {
                nightDate = startDay
            } else if let previousDay = calendar.date(byAdding: .day, value: -1, to: startDay) {
                nightDate = previousDay
            } else {
                continue
            }

            guard nightDate >= monthStart, nightDate < nextMonthStart else { continue }

            let candidate = DailySleepRecord(
                nightDate: nightDate,
                bedtime: bedtime,
                wakeTime: wakeTime,
                asleepDuration: duration,
                isInBedFallback: isInBedFallback
            )

            if let existing = bestByNight[nightDate] {
                if candidate.asleepDuration > existing.asleepDuration {
                    bestByNight[nightDate] = candidate
                }
            } else {
                bestByNight[nightDate] = candidate
            }
        }

        return bestByNight
    }

    private static func unionDuration(of sortedSamples: [SleepSampleInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var activeStart: Date?
        var activeEnd: Date?

        for sample in sortedSamples {
            if let currentStart = activeStart, let currentEnd = activeEnd {
                if sample.startDate <= currentEnd {
                    activeEnd = max(currentEnd, sample.endDate)
                } else {
                    total += currentEnd.timeIntervalSince(currentStart)
                    activeStart = sample.startDate
                    activeEnd = sample.endDate
                }
            } else {
                activeStart = sample.startDate
                activeEnd = sample.endDate
            }
        }

        if let currentStart = activeStart, let currentEnd = activeEnd {
            total += currentEnd.timeIntervalSince(currentStart)
        }

        return total
    }
}
