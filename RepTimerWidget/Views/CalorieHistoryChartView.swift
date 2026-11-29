import SwiftUI
import WidgetKit

/// Colors for the calorie history widget, matching the Daily Calories ring palette.
struct CalorieHistoryPalette {
    let colorScheme: ColorScheme
    let renderingMode: WidgetRenderingMode

    var isFullColor: Bool { renderingMode == .fullColor }
    private var isDark: Bool { colorScheme == .dark }

    var consumed: Color {
        guard isFullColor else { return .primary }
        return isDark ? Color(red: 0.11, green: 0.41, blue: 0.78) : Color(red: 0.13, green: 0.51, blue: 0.96)
    }

    var goal: Color {
        guard isFullColor else { return .primary.opacity(0.22) }
        return isDark ? Color(red: 0.20, green: 0.21, blue: 0.24) : Color(red: 0.89, green: 0.90, blue: 0.92)
    }

    var activity: Color {
        guard isFullColor else { return .primary.opacity(0.50) }
        return isDark ? Color(red: 0.78, green: 0.46, blue: 0.13) : Color(red: 0.96, green: 0.58, blue: 0.16)
    }

    var overStripeBase: Color {
        isDark ? Color(red: 0.04, green: 0.19, blue: 0.45) : Color(red: 0.05, green: 0.25, blue: 0.59)
    }

    var overStripeHighlight: Color {
        isDark ? Color(red: 0.46, green: 0.60, blue: 0.78) : Color(red: 0.65, green: 0.80, blue: 0.98)
    }

    var primaryText: Color {
        guard isFullColor else { return .primary }
        return isDark ? .white : Color(red: 0.05, green: 0.06, blue: 0.08)
    }

    var secondaryText: Color {
        guard isFullColor else { return .secondary }
        return isDark ? .white.opacity(0.78) : Color(red: 0.16, green: 0.18, blue: 0.21)
    }

    var baseline: Color {
        guard isFullColor else { return .primary.opacity(0.28) }
        return isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.14)
    }
}

/// Small (3 days) and medium (7 days) layouts for the calorie history widget.
struct CalorieHistoryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    let entry: CalorieHistoryEntry

    private var isMedium: Bool { family == .systemMedium }
    private var dayCount: Int { isMedium ? 7 : 3 }
    private var days: [CalorieHistoryDay] { entry.history.lastDays(dayCount) }

    private var palette: CalorieHistoryPalette {
        CalorieHistoryPalette(colorScheme: colorScheme, renderingMode: renderingMode)
    }

    var body: some View {
        Group {
            if entry.isConfigured {
                configuredView
            } else {
                setupView
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }

    private var configuredView: some View {
        VStack(alignment: .leading, spacing: 6) {
            header

            CalorieHistoryBarChart(
                days: days,
                todayStart: entry.history.todayStart,
                isCompact: !isMedium
            )
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(isMedium ? "Last 7 Days" : "Last 3 Days")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)

            Spacer(minLength: 4)

            Text("kcal")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.secondaryText)
        }
    }

    private var setupView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(palette.consumed)
                .widgetAccentable()

            Spacer(minLength: 0)

            Text("Calorie History")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text("Connect Apple Health in Tempo Settings.")
                .font(.system(size: 12))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var accessibilityDescription: String {
        guard entry.isConfigured else {
            return "Calorie History widget. Open Tempo Settings to connect Apple Health."
        }
        let descriptions = days.map { day in
            let weekday = day.dayStart.formatted(.dateTime.weekday(.wide))
            return "\(weekday): \(Int(day.consumedCalories.rounded())) of \(Int(day.budget.rounded())) calories"
        }
        return "Calorie history, consumed versus budget. \(descriptions.joined(separator: ". "))."
    }
}

/// Horizontally arranged days, each shown as a single bar comparing calories consumed against that day's budget.
struct CalorieHistoryBarChart: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.displayScale) private var displayScale

    let days: [CalorieHistoryDay]
    let todayStart: Date?
    let isCompact: Bool

    private var palette: CalorieHistoryPalette {
        CalorieHistoryPalette(colorScheme: colorScheme, renderingMode: renderingMode)
    }

    var body: some View {
        GeometryReader { proxy in
            let metrics = ChartMetrics(size: proxy.size, dayCount: days.count, isCompact: isCompact)
            let maximum = CalorieHistory.chartMaximum(for: days)

            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: metrics.groupSpacing) {
                    ForEach(days) { day in
                        barGroup(for: day, maximum: maximum, metrics: metrics)
                            .frame(width: metrics.groupWidth)
                    }
                }
                .frame(height: metrics.plotHeight, alignment: .bottom)

                Rectangle()
                    .fill(palette.baseline)
                    .frame(height: 1)

                HStack(spacing: metrics.groupSpacing) {
                    ForEach(days) { day in
                        dayLabel(for: day, metrics: metrics)
                    }
                }
                .padding(.top, metrics.labelSpacing)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
    }

    private func barGroup(for day: CalorieHistoryDay, maximum: Double, metrics: ChartMetrics) -> some View {
        VStack(spacing: 2) {
            Spacer(minLength: 0)

            Text(valueText(for: day))
                .font(.system(size: metrics.valueFontSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(day.hasConsumedData ? palette.primaryText : palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: metrics.groupWidth, height: metrics.valueLabelHeight)

            dayBar(for: day, maximum: maximum, metrics: metrics)
        }
    }

    /// Single bar per day, stacked bottom → top:
    /// eaten (blue, up to the budget) → gap → remaining goal allowance (gray) → remaining active allowance (orange),
    /// or, when over budget, eaten up to the budget followed by the overage in diagonal stripes.
    /// Where eaten extends past the base goal into the active allowance, that span is striped blue and orange.
    private func dayBar(for day: CalorieHistoryDay, maximum: Double, metrics: ChartMetrics) -> some View {
        let budget = day.budget
        let consumed = max(0, day.consumedCalories)
        let goal = min(max(0, day.dailyGoal), budget)
        let height = { (value: Double) -> CGFloat in
            barHeight(value, maximum: maximum, metrics: metrics)
        }

        // Segment boundaries measured up from the baseline, snapped to whole device pixels so one color
        // never anti-aliases into its neighbor along a fractional edge. Logged intake stays at least 2pt tall.
        let eatenTop = snap(day.hasConsumedData ? max(2, height(min(consumed, budget))) : 0)
        let goalTop = max(eatenTop, snap(height(goal)))
        let budgetTop = max(goalTop, snap(height(budget)))
        let overTop = day.isOverBudget ? max(eatenTop, snap(height(consumed))) : eatenTop

        // A transparent gap separates what was eaten from the remaining allowance (like the ring's cutout).
        // Remaining slivers thinner than `minimumSegment` are dropped instead of showing as a hairline on top.
        let gap: CGFloat = 1.5
        let minimumSegment: CGFloat = 1
        let remainingStart = eatenTop > 0 ? eatenTop + snap(gap) : 0
        let goalRemaining = max(0, goalTop - remainingStart)
        let activityStart = max(remainingStart, goalTop)
        let activityRemaining = max(0, budgetTop - activityStart)
        let showsGoal = goalRemaining >= minimumSegment
        let showsActivity = activityRemaining >= minimumSegment
        let allowanceTop = showsActivity ? budgetTop : (showsGoal ? goalTop : eatenTop)
        let totalHeight = max(overTop, allowanceTop)

        // Active allowance that has already been eaten into (between the base-goal line and the top of
        // what was eaten, capped at the budget) stays visible as blue and orange diagonal stripes.
        let goalLine = snap(height(goal))
        let coveredActive = max(0, eatenTop - goalLine)
        let showsCoveredActive = consumed > goal && goal < budget && coveredActive >= minimumSegment

        return ZStack(alignment: .bottom) {
            if eatenTop > 0 {
                Rectangle()
                    .fill(palette.consumed)
                    .frame(height: eatenTop)
                    .widgetAccentable()
            }

            if showsCoveredActive {
                ZStack {
                    Rectangle()
                        .fill(palette.consumed)
                        .widgetAccentable()

                    DiagonalStripesShape(stripeWidth: 1.6, spacing: 2.2)
                        .fill(palette.activity)
                }
                .frame(height: coveredActive)
                .clipped()
                .offset(y: -goalLine)
            }

            if showsGoal {
                Rectangle()
                    .fill(palette.goal)
                    .frame(height: goalRemaining)
                    .offset(y: -remainingStart)
            }

            if showsActivity {
                Rectangle()
                    .fill(palette.activity)
                    .frame(height: activityRemaining)
                    .offset(y: -activityStart)
            }

            if overTop > eatenTop {
                OverBudgetStripes(palette: palette)
                    .frame(height: overTop - eatenTop)
                    .offset(y: -eatenTop)
                    .widgetAccentable()
            }
        }
        .frame(width: metrics.barWidth, height: totalHeight, alignment: .bottom)
        .clipShape(topRoundedShape(width: metrics.barWidth))
    }

    /// Rounds a length to the nearest whole device pixel.
    private func snap(_ value: CGFloat) -> CGFloat {
        let scale = max(1, displayScale)
        return (value * scale).rounded() / scale
    }

    private func dayLabel(for day: CalorieHistoryDay, metrics: ChartMetrics) -> some View {
        let isToday = todayStart.map { Calendar.current.isDate(day.dayStart, inSameDayAs: $0) } ?? false
        let title = isToday ? String(localized: "Today") : day.dayStart.formatted(.dateTime.weekday(.abbreviated))

        return Text(title)
            .font(.system(size: metrics.dayFontSize, weight: isToday ? .bold : .medium))
            .foregroundStyle(isToday ? palette.primaryText : palette.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: metrics.groupWidth, height: metrics.dayLabelHeight)
    }

    private func barHeight(_ value: Double, maximum: Double, metrics: ChartMetrics) -> CGFloat {
        CGFloat(max(0, value) / maximum) * metrics.barAreaHeight
    }

    private func topRoundedShape(width: CGFloat) -> UnevenRoundedRectangle {
        let radius = min(4, width * 0.35)
        return UnevenRoundedRectangle(
            topLeadingRadius: radius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: radius,
            style: .continuous
        )
    }

    private func valueText(for day: CalorieHistoryDay) -> String {
        guard day.hasConsumedData else { return "–" }
        let value = Int(day.consumedCalories.rounded())
        if value >= 10000 {
            let compact = Double(value) / 1000
            return "\(compact.formatted(.number.precision(.fractionLength(1))))k"
        }
        return value.formatted(.number.grouping(.automatic))
    }
}

/// Layout measurements for the bar chart, derived from the available size and number of days.
private struct ChartMetrics {
    let groupSpacing: CGFloat
    let groupWidth: CGFloat
    let barWidth: CGFloat
    let valueFontSize: CGFloat
    let dayFontSize: CGFloat
    let valueLabelHeight: CGFloat
    let dayLabelHeight: CGFloat
    let labelSpacing: CGFloat
    let plotHeight: CGFloat
    let barAreaHeight: CGFloat

    init(size: CGSize, dayCount: Int, isCompact: Bool) {
        let count = CGFloat(max(1, dayCount))
        let groupSpacing: CGFloat = isCompact ? 10 : 6
        let groupWidth = max(1, (size.width - groupSpacing * (count - 1)) / count)
        let valueFontSize: CGFloat = isCompact ? 11 : 9.5
        let dayFontSize: CGFloat = isCompact ? 11 : 10
        let valueLabelHeight = valueFontSize + 3
        let dayLabelHeight = dayFontSize + 3
        let labelSpacing: CGFloat = 4
        // Reserve room below the plot for the 1pt baseline, spacing, and day labels.
        let plotHeight = max(1, size.height - 1 - labelSpacing - dayLabelHeight)

        self.groupSpacing = groupSpacing
        self.groupWidth = groupWidth
        self.barWidth = max(4, min(isCompact ? 24 : 18, groupWidth * 0.6))
        self.valueFontSize = valueFontSize
        self.dayFontSize = dayFontSize
        self.valueLabelHeight = valueLabelHeight
        self.dayLabelHeight = dayLabelHeight
        self.labelSpacing = labelSpacing
        self.plotHeight = plotHeight
        // Leave space above the tallest bar for its value label.
        self.barAreaHeight = max(1, plotHeight - valueLabelHeight - 2)
    }
}

/// Diagonal-striped fill marking calories consumed beyond the day's budget.
private struct OverBudgetStripes: View {
    let palette: CalorieHistoryPalette

    var body: some View {
        if palette.isFullColor {
            ZStack {
                Rectangle()
                    .fill(palette.overStripeBase)

                DiagonalStripesShape(stripeWidth: 1.6, spacing: 2.2)
                    .fill(palette.overStripeHighlight)
            }
            .clipped()
        } else {
            // Punch hatches out of a solid fill so the overage stays distinct in tinted / vibrant modes.
            ZStack {
                Rectangle()
                    .fill(Color.primary)

                DiagonalStripesShape(stripeWidth: 1.6, spacing: 2.2)
                    .fill(Color.black.opacity(0.68))
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
            .clipped()
        }
    }
}
