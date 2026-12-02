import SwiftUI

/// Calendar-month sleep time card showing nightly bedtimes, bedtime goal status, and monthly goal count.
struct SleepCalendarCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let summary: MonthlySleepSummary
    let isConfigured: Bool
    let isLoading: Bool
    let canAdvanceMonth: Bool
    let onPreviousMonth: () -> Void
    let onNextMonth: () -> Void
    let onTapGoal: () -> Void

    @State private var selectedDay: Date?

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
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(TempoPalette.teal)

                    Text("Connect Apple Health to view your monthly sleep schedule and see how many nights you went to bed before your goal.")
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

            HStack(spacing: 6) {
                Text(summary.monthStart.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(TempoPalette.ink)

                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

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
        let reachedCount = summary.daysReachingGoal(calendar: calendar)
        let trackedCount = summary.trackedDaysCount
        let avgBedtime = summary.formattedAverageBedtime(calendar: calendar)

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

                Text("Reached goal by \(summary.goal.formattedTime(calendar: calendar))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(TempoPalette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 4) {
                Button(action: onTapGoal) {
                    HStack(spacing: 4) {
                        Image(systemName: "bed.double.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(summary.goal.formattedTime(calendar: calendar))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(TempoPalette.ink)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(TempoPalette.softGreen, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit bedtime goal, currently \(summary.goal.formattedTime(calendar: calendar))")

                if let avgBedtime {
                    Text("Avg \(avgBedtime)")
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
        let reached = record?.reachedGoal(summary.goal, calendar: calendar) ?? false

        let backgroundColor: Color = {
            guard record != nil else { return neutralCellFill }
            return reached ? reachedFill : missedFill
        }()

        let timeColor: Color = reached ? reachedAccent : missedAccent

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
                    Text(record.compactBedtimeText(calendar: calendar))
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(timeColor)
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
        let reached = record.reachedGoal(summary.goal, calendar: calendar)
        let delta = record.minutesRelativeToGoal(summary.goal, calendar: calendar)
        let deltaLabel = formatGoalDelta(delta)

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
                detailMetric(title: "BEDTIME", value: record.formattedBedtime)
                Spacer(minLength: 4)
                detailMetric(title: "WAKE", value: record.formattedWakeTime)
                Spacer(minLength: 4)
                detailMetric(
                    title: record.isInBedFallback ? "IN BED" : "ASLEEP",
                    value: record.formattedDuration
                )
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
            legendItem(color: reachedAccent, label: "Before goal")
            legendItem(color: missedAccent, label: "After goal")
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

    private func formatGoalDelta(_ minutes: Int) -> String {
        if minutes == 0 {
            return "Right on goal"
        }
        let absMinutes = abs(minutes)
        let hours = absMinutes / 60
        let remainder = absMinutes % 60
        let durationText: String
        if hours > 0 && remainder > 0 {
            durationText = "\(hours)h \(remainder)m"
        } else if hours > 0 {
            durationText = "\(hours)h"
        } else {
            durationText = "\(remainder)m"
        }
        return minutes < 0 ? "\(durationText) early" : "\(durationText) late"
    }

    private func dayAccessibilityLabel(date: Date, record: DailySleepRecord?) -> String {
        let dateText = date.formatted(.dateTime.month(.wide).day())
        guard let record else {
            return "\(dateText), no sleep data"
        }
        let status = record.reachedGoal(summary.goal, calendar: calendar) ? "reached bedtime goal" : "after bedtime goal"
        return "\(dateText), bedtime \(record.formattedBedtime), \(status)"
    }
}
