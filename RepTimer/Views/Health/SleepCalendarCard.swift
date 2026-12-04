import SwiftUI

enum SleepCalendarMetric {
    case bedtime
    case duration
}

/// Calendar-month sleep history card showing nightly bedtimes or sleep durations, goal status, and monthly goal count.
struct SleepCalendarCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let metric: SleepCalendarMetric
    let summary: MonthlySleepSummary
    let isConfigured: Bool
    let isLoading: Bool
    let canAdvanceMonth: Bool
    let onPreviousMonth: () -> Void
    let onNextMonth: () -> Void
    let onCurrentMonth: () -> Void
    let onTapGoal: () -> Void

    @State private var selectedDay: Date?
    @State private var showsLoadingSpinner = false

    private var calendar: Calendar { Calendar.current }
    private var todayStart: Date { calendar.startOfDay(for: .now) }

    private var reachedAccent: Color {
        colorScheme == .dark
            ? Color(red: 0.35, green: 0.80, blue: 0.56)
            : Color(red: 0.14, green: 0.58, blue: 0.36)
    }

    private var reachedFill: Color {
        colorScheme == .dark
            ? Color(red: 0.16, green: 0.34, blue: 0.25)
            : Color(red: 0.86, green: 0.96, blue: 0.90)
    }

    private var missedAccent: Color {
        colorScheme == .dark
            ? Color(red: 0.95, green: 0.52, blue: 0.42)
            : Color(red: 0.80, green: 0.30, blue: 0.22)
    }

    private var missedFill: Color {
        colorScheme == .dark
            ? Color(red: 0.36, green: 0.19, blue: 0.17)
            : Color(red: 0.99, green: 0.90, blue: 0.88)
    }

    private var neutralCellFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.04)
            : Color.black.opacity(0.03)
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let firstIndex = max(0, min(symbols.count - 1, calendar.firstWeekday - 1))
        return Array(symbols[firstIndex...] + symbols[..<firstIndex])
    }

    private var calendarSlots: [Date?] {
        guard let dayRange = calendar.range(of: .day, in: .month, for: summary.monthStart) else {
            return []
        }

        let firstWeekdayOfMonth = calendar.component(.weekday, from: summary.monthStart)
        let leadingEmptyCount = (firstWeekdayOfMonth - calendar.firstWeekday + 7) % 7
        var slots: [Date?] = Array(repeating: nil, count: leadingEmptyCount)

        for day in dayRange {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: summary.monthStart) {
                slots.append(calendar.startOfDay(for: date))
            }
        }
        return slots
    }

    private var selectedRecord: DailySleepRecord? {
        guard let selectedDay else { return nil }
        return summary.recordsByDay[selectedDay]
    }

    private var reachedDaysCount: Int {
        switch metric {
        case .bedtime:
            return summary.daysReachingBedtimeGoal(calendar: calendar)
        case .duration:
            return summary.daysReachingDurationGoal()
        }
    }

    private var goalSubtitle: String {
        switch metric {
        case .bedtime:
            return "Reached goal by \(summary.bedtimeGoal.formattedTime(calendar: calendar))"
        case .duration:
            return "Slept at least \(summary.durationGoal.formattedDuration)"
        }
    }

    private var goalBadgeIcon: String {
        switch metric {
        case .bedtime: "bed.double.fill"
        case .duration: "moon.zzz.fill"
        }
    }

    private var goalBadgeText: String {
        switch metric {
        case .bedtime:
            return summary.bedtimeGoal.formattedTime(calendar: calendar)
        case .duration:
            return summary.durationGoal.formattedDuration
        }
    }

    private var goalBadgeAccessibilityLabel: String {
        switch metric {
        case .bedtime:
            return "Edit bedtime goal, currently \(summary.bedtimeGoal.formattedTime(calendar: calendar))"
        case .duration:
            return "Edit sleep duration goal, currently \(summary.durationGoal.formattedDuration)"
        }
    }

    private var formattedAverage: String? {
        switch metric {
        case .bedtime:
            return summary.formattedAverageBedtime(calendar: calendar)
        case .duration:
            return summary.formattedAverageDuration()
        }
    }

    private var unconfiguredIcon: String {
        switch metric {
        case .bedtime: "moon.stars.fill"
        case .duration: "moon.zzz.fill"
        }
    }

    private var unconfiguredCopy: String {
        switch metric {
        case .bedtime:
            return "Connect Apple Health to view your monthly sleep schedule and see how many nights you went to bed before your goal."
        case .duration:
            return "Connect Apple Health to view your monthly sleep duration and see how many nights reached your sleep goal."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            monthHeader
            goalSummaryStrip

            if isConfigured {
                calendarGrid
                if let record = selectedRecord {
                    selectedRecordDetail(record)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                legendRow
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: unconfiguredIcon)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(TempoPalette.teal)

                    Text(unconfiguredCopy)
                        .font(.system(size: 12))
                        .foregroundStyle(TempoPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 6)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TempoPalette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(TempoPalette.line.opacity(0.7), lineWidth: 1)
        )
        .onChange(of: summary.monthStart) { _, _ in
            selectedDay = nil
        }
        .animation(.easeInOut(duration: 0.18), value: selectedDay)
        .delayedLoadingIndicator(isLoading: isLoading, isPresented: $showsLoadingSpinner)
    }

    private var monthHeader: some View {
        HStack(spacing: 10) {
            Button(action: onPreviousMonth) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(TempoPalette.ink)
                    .frame(width: 32, height: 32)
                    .background(TempoPalette.softGreen.opacity(0.75), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous month")

            Spacer(minLength: 4)

            Button(action: onCurrentMonth) {
                HStack(spacing: 6) {
                    Text(summary.monthStart.formatted(.dateTime.month(.wide).year()))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(TempoPalette.ink)

                    if showsLoadingSpinner {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canAdvanceMonth)
            .accessibilityLabel(summary.monthStart.formatted(.dateTime.month(.wide).year()))
            .accessibilityHint(canAdvanceMonth ? "Returns to the current month" : "")

            Spacer(minLength: 4)

            Button(action: onNextMonth) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(canAdvanceMonth ? TempoPalette.ink : TempoPalette.muted.opacity(0.45))
                    .frame(width: 32, height: 32)
                    .background(TempoPalette.softGreen.opacity(canAdvanceMonth ? 0.75 : 0.35), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canAdvanceMonth)
            .accessibilityLabel("Next month")
        }
    }

    private var goalSummaryStrip: some View {
        let reachedCount = reachedDaysCount
        let trackedCount = summary.trackedDaysCount

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(reachedCount)")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(reachedCount > 0 ? reachedAccent : TempoPalette.ink)

                    if trackedCount > 0 {
                        Text("/ \(trackedCount) days")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(TempoPalette.muted)
                    } else {
                        Text(reachedCount == 1 ? "day" : "days")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(TempoPalette.muted)
                    }
                }

                Text(goalSubtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(TempoPalette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                Button(action: onTapGoal) {
                    HStack(spacing: 4) {
                        Image(systemName: goalBadgeIcon)
                            .font(.system(size: 10, weight: .semibold))
                        Text(goalBadgeText)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(TempoPalette.ink)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(TempoPalette.softGreen, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(goalBadgeAccessibilityLabel)

                if let formattedAverage {
                    Text("Avg \(formattedAverage)")
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(TempoPalette.muted)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(TempoPalette.canvas.opacity(0.75), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var calendarGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

        return VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(TempoPalette.muted)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(Array(calendarSlots.enumerated()), id: \.offset) { _, date in
                    if let date {
                        dayCell(for: date)
                    } else {
                        Color.clear
                            .frame(height: 46)
                    }
                }
            }
        }
    }

    private func dayCell(for date: Date) -> some View {
        let dayNumber = calendar.component(.day, from: date)
        let record = summary.recordsByDay[date]
        let isToday = calendar.isDate(date, inSameDayAs: todayStart)
        let isFuture = date > todayStart
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let reached = record.map(didReachGoal) ?? false

        let backgroundColor: Color = {
            guard record != nil else { return neutralCellFill }
            return reached ? reachedFill : missedFill
        }()

        let valueColor: Color = reached ? reachedAccent : missedAccent

        return Button {
            guard record != nil else { return }
            selectedDay = isSelected ? nil : date
        } label: {
            VStack(spacing: 3) {
                Text("\(dayNumber)")
                    .font(.system(size: 11, weight: isToday ? .black : .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        record != nil
                            ? TempoPalette.ink
                            : (isFuture ? TempoPalette.muted.opacity(0.45) : TempoPalette.muted)
                    )

                if let record {
                    Text(compactValueText(for: record))
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(valueColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                } else {
                    Text("–")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(TempoPalette.muted.opacity(isFuture ? 0.25 : 0.45))
                }
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(TempoPalette.ink.opacity(0.75), lineWidth: 1.5)
                } else if isToday {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(TempoPalette.teal.opacity(0.75), lineWidth: 1.2)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(record == nil)
        .accessibilityLabel(dayAccessibilityLabel(date: date, record: record))
    }

    private func selectedRecordDetail(_ record: DailySleepRecord) -> some View {
        let reached = didReachGoal(record)
        let deltaLabel = formatGoalDelta(for: record)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(record.nightDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(TempoPalette.ink)

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: reached ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                        .font(.system(size: 11, weight: .semibold))
                    Text(deltaLabel)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .foregroundStyle(reached ? reachedAccent : missedAccent)
            }

            HStack(spacing: 12) {
                switch metric {
                case .bedtime:
                    detailMetric(title: "BEDTIME", value: record.formattedBedtime)
                    Spacer(minLength: 4)
                    detailMetric(title: "WAKE", value: record.formattedWakeTime)
                    Spacer(minLength: 4)
                    detailMetric(
                        title: record.isInBedFallback ? "IN BED" : "ASLEEP",
                        value: record.formattedDuration
                    )
                case .duration:
                    detailMetric(
                        title: record.isInBedFallback ? "IN BED" : "ASLEEP",
                        value: record.formattedDuration
                    )
                    Spacer(minLength: 4)
                    detailMetric(title: "BEDTIME", value: record.formattedBedtime)
                    Spacer(minLength: 4)
                    detailMetric(title: "WAKE", value: record.formattedWakeTime)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(TempoPalette.canvas.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func detailMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(TempoPalette.muted)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(TempoPalette.ink)
        }
    }

    private var legendRow: some View {
        HStack(spacing: 14) {
            switch metric {
            case .bedtime:
                legendItem(color: reachedAccent, label: "Before goal")
                legendItem(color: missedAccent, label: "After goal")
            case .duration:
                legendItem(color: reachedAccent, label: "Met goal")
                legendItem(color: missedAccent, label: "Under goal")
            }
            legendItem(color: TempoPalette.muted.opacity(0.4), label: "No data")
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(TempoPalette.muted)
        }
    }

    private func didReachGoal(_ record: DailySleepRecord) -> Bool {
        switch metric {
        case .bedtime:
            return record.reachedGoal(summary.bedtimeGoal, calendar: calendar)
        case .duration:
            return record.reachedDurationGoal(summary.durationGoal)
        }
    }

    private func compactValueText(for record: DailySleepRecord) -> String {
        switch metric {
        case .bedtime:
            return record.compactBedtimeText(calendar: calendar)
        case .duration:
            return record.compactDurationText
        }
    }

    private func formatGoalDelta(for record: DailySleepRecord) -> String {
        switch metric {
        case .bedtime:
            let minutes = record.minutesRelativeToGoal(summary.bedtimeGoal, calendar: calendar)
            if minutes == 0 {
                return "Right on goal"
            }
            let durationText = SleepDurationFormatter.format(minutes: abs(minutes))
            return minutes < 0 ? "\(durationText) early" : "\(durationText) late"
        case .duration:
            let minutes = record.durationMinutesRelativeToGoal(summary.durationGoal)
            if minutes == 0 {
                return "Right on goal"
            }
            let durationText = SleepDurationFormatter.format(minutes: abs(minutes))
            return minutes > 0 ? "\(durationText) over" : "\(durationText) short"
        }
    }

    private func dayAccessibilityLabel(date: Date, record: DailySleepRecord?) -> String {
        let dateText = date.formatted(.dateTime.month(.wide).day())
        guard let record else {
            return "\(dateText), no sleep data"
        }
        switch metric {
        case .bedtime:
            let status = record.reachedGoal(summary.bedtimeGoal, calendar: calendar)
                ? "reached bedtime goal"
                : "after bedtime goal"
            return "\(dateText), bedtime \(record.formattedBedtime), \(status)"
        case .duration:
            let status = record.reachedDurationGoal(summary.durationGoal)
                ? "reached sleep duration goal"
                : "under sleep duration goal"
            return "\(dateText), slept \(record.formattedDuration), \(status)"
        }
    }
}
