import SwiftUI

/// Color palette matching the Daily Calories and Calorie History Home Screen widgets.
struct AppCaloriePalette {
    let colorScheme: ColorScheme

    private var isDark: Bool { colorScheme == .dark }

    var consumed: Color {
        isDark ? Color(red: 0.11, green: 0.41, blue: 0.78) : Color(red: 0.13, green: 0.51, blue: 0.96)
    }

    var footerConsumed: Color {
        isDark ? Color(red: 0.18, green: 0.54, blue: 0.92) : Color(red: 0.13, green: 0.51, blue: 0.96)
    }

    var activity: Color {
        isDark ? Color(red: 0.78, green: 0.46, blue: 0.13) : Color(red: 0.96, green: 0.58, blue: 0.16)
    }

    var footerActivity: Color {
        isDark ? Color(red: 0.90, green: 0.54, blue: 0.16) : Color(red: 0.96, green: 0.58, blue: 0.16)
    }

    var goal: Color {
        isDark ? Color(red: 0.24, green: 0.27, blue: 0.28) : Color(red: 0.89, green: 0.90, blue: 0.92)
    }

    var overStripeDark: Color {
        isDark ? Color(red: 0.04, green: 0.19, blue: 0.45) : Color(red: 0.05, green: 0.25, blue: 0.59)
    }

    var overStripeLight: Color {
        isDark ? Color(red: 0.46, green: 0.60, blue: 0.78) : Color(red: 0.65, green: 0.80, blue: 0.98)
    }

    var baseline: Color {
        isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.14)
    }

    var divider: Color {
        isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.16)
    }

    func macroFill(for kind: MacroKind) -> Color {
        switch kind {
        case .protein:
            return isDark ? Color(red: 0.86, green: 0.29, blue: 0.40) : Color(red: 0.93, green: 0.31, blue: 0.43)
        case .carbs:
            return isDark ? Color(red: 0.22, green: 0.66, blue: 0.43) : Color(red: 0.20, green: 0.72, blue: 0.46)
        case .fat:
            return isDark ? Color(red: 0.57, green: 0.39, blue: 0.87) : Color(red: 0.62, green: 0.41, blue: 0.95)
        }
    }
}

/// Clockwise ring segment starting at `startFraction` (0 = 12 o'clock) and ending at `endFraction`.
struct AppRingSegmentShape: Shape {
    let startFraction: CGFloat
    let endFraction: CGFloat
    let lineWidth: CGFloat
    let roundEnd: Bool

    func path(in rect: CGRect) -> Path {
        let clampedStart = max(0, min(1, startFraction))
        let clampedEnd = max(clampedStart, min(1, endFraction))
        let span = clampedEnd - clampedStart
        guard span > 0.0001 else { return Path() }

        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) / 2
        let innerRadius = max(0, outerRadius - lineWidth)
        let midRadius = (outerRadius + innerRadius) / 2

        if span >= 0.9999 {
            var path = Path()
            path.addEllipse(in: CGRect(
                x: center.x - outerRadius,
                y: center.y - outerRadius,
                width: outerRadius * 2,
                height: outerRadius * 2
            ))
            path.addEllipse(in: CGRect(
                x: center.x - innerRadius,
                y: center.y - innerRadius,
                width: innerRadius * 2,
                height: innerRadius * 2
            ))
            return path
        }

        let startRadians = -CGFloat.pi / 2 + clampedStart * 2 * .pi
        let endRadians = -CGFloat.pi / 2 + clampedEnd * 2 * .pi

        let outerStart = CGPoint(
            x: center.x + outerRadius * cos(startRadians),
            y: center.y + outerRadius * sin(startRadians)
        )

        var path = Path()
        path.move(to: outerStart)

        path.addArc(
            center: center,
            radius: outerRadius,
            startAngle: .radians(Double(startRadians)),
            endAngle: .radians(Double(endRadians)),
            clockwise: false
        )

        if roundEnd {
            let capCenter = CGPoint(
                x: center.x + midRadius * cos(endRadians),
                y: center.y + midRadius * sin(endRadians)
            )
            path.addArc(
                center: capCenter,
                radius: lineWidth / 2,
                startAngle: .radians(Double(endRadians)),
                endAngle: .radians(Double(endRadians + .pi)),
                clockwise: false
            )
        } else {
            let innerEnd = CGPoint(
                x: center.x + innerRadius * cos(endRadians),
                y: center.y + innerRadius * sin(endRadians)
            )
            path.addLine(to: innerEnd)
        }

        path.addArc(
            center: center,
            radius: innerRadius,
            startAngle: .radians(Double(endRadians)),
            endAngle: .radians(Double(startRadians)),
            clockwise: true
        )

        path.closeSubpath()
        return path
    }
}

/// 45-degree diagonal stripes used for over-budget and covered-active segments.
struct AppDiagonalStripesShape: Shape {
    let stripeWidth: CGFloat
    let spacing: CGFloat

    func path(in rect: CGRect) -> Path {
        let pitch = max(1, stripeWidth + spacing)
        let sqrt2 = CGFloat(2).squareRoot()
        let horizontalStep = pitch * sqrt2
        let horizontalBand = stripeWidth * sqrt2

        var path = Path()
        var x = -horizontalStep
        let maxX = rect.width + rect.height + horizontalStep

        while x <= maxX {
            path.move(to: CGPoint(x: rect.minX + x, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + x + horizontalBand, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + x + horizontalBand - rect.height, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + x - rect.height, y: rect.maxY))
            path.closeSubpath()
            x += horizontalStep
        }

        return path
    }
}

/// Full-color ring graphic mirroring `CalorieRingGraphic` from the Home Screen widget.
struct AppCalorieRingGraphic: View {
    @Environment(\.colorScheme) private var colorScheme

    let summary: CalorieSummary
    let isConfigured: Bool
    let lineWidth: CGFloat
    let gapWidth: CGFloat

    private var palette: AppCaloriePalette {
        AppCaloriePalette(colorScheme: colorScheme)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let radius = max(1, (size - lineWidth) / 2)
            let capClearance: CGFloat = lineWidth * 0.5 + gapWidth + 1.5
            let circumference: CGFloat = 2 * CGFloat.pi * radius
            let minSafeFraction = Double(capClearance / circumference)

            ZStack {
                if !isConfigured {
                    unconfiguredRing
                } else if summary.isOverBudget {
                    overBudgetRing(size: size, radius: radius, minSafeFraction: minSafeFraction)
                } else {
                    remainingRing(size: size, radius: radius, minSafeFraction: minSafeFraction)
                }
            }
            .frame(width: size, height: size)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private var unconfiguredRing: some View {
        Circle()
            .stroke(
                colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [lineWidth * 0.7, lineWidth * 0.9])
            )
            .padding(lineWidth / 2)
    }

    @ViewBuilder
    private func remainingRing(size: CGFloat, radius: CGFloat, minSafeFraction: Double) -> some View {
        let rawFraction = summary.consumedFraction
        let circumference = max(1, 2 * CGFloat.pi * radius)
        let minVisibleExerciseFraction = Double(max(1.5, lineWidth * 0.16) / circumference)
        let hasExerciseAllowance = summary.exerciseCalories >= 0.5 && summary.exerciseBudgetFraction > 0
        let activityFraction: CGFloat = hasExerciseAllowance
            ? CGFloat(max(minVisibleExerciseFraction, min(1, summary.exerciseBudgetFraction)))
            : 0
        let goalBoundary: CGFloat = max(0, min(1, 1 - activityFraction))
        let seamOverlap: CGFloat = 0.002

        if rawFraction <= 0.001 {
            if activityFraction >= 0.9999 {
                Circle()
                    .stroke(palette.activity, lineWidth: lineWidth)
                    .padding(lineWidth / 2)
            } else if activityFraction > 0.0001 {
                ZStack {
                    if goalBoundary > 0.0001 {
                        AppRingSegmentShape(
                            startFraction: 0,
                            endFraction: min(1, goalBoundary + seamOverlap),
                            lineWidth: lineWidth,
                            roundEnd: false
                        )
                        .fill(palette.goal, style: FillStyle(eoFill: true))
                    }

                    AppRingSegmentShape(
                        startFraction: goalBoundary,
                        endFraction: 1,
                        lineWidth: lineWidth,
                        roundEnd: false
                    )
                    .fill(palette.activity, style: FillStyle(eoFill: true))
                }
            } else {
                Circle()
                    .stroke(palette.goal, lineWidth: lineWidth)
                    .padding(lineWidth / 2)
            }
        } else if rawFraction >= 0.985 {
            Circle()
                .stroke(palette.consumed, lineWidth: lineWidth)
                .padding(lineWidth / 2)
        } else {
            let fraction = CGFloat(max(minSafeFraction, min(0.97, rawFraction)))
            let capPoint = pointOnMidline(fraction: fraction, size: size, radius: radius)
            let activityStart = max(fraction, goalBoundary)

            ZStack {
                if activityStart > fraction + 0.0001 {
                    let goalEnd = hasExerciseAllowance ? min(1, activityStart + seamOverlap) : 1
                    AppRingSegmentShape(
                        startFraction: fraction,
                        endFraction: goalEnd,
                        lineWidth: lineWidth,
                        roundEnd: false
                    )
                    .fill(palette.goal, style: FillStyle(eoFill: true))
                }

                if hasExerciseAllowance && activityStart < 0.9999 {
                    AppRingSegmentShape(
                        startFraction: activityStart,
                        endFraction: 1,
                        lineWidth: lineWidth,
                        roundEnd: false
                    )
                    .fill(palette.activity, style: FillStyle(eoFill: true))
                }

                Circle()
                    .frame(width: lineWidth + gapWidth * 2, height: lineWidth + gapWidth * 2)
                    .position(capPoint)
                    .blendMode(.destinationOut)
            }
            .compositingGroup()

            AppRingSegmentShape(
                startFraction: 0,
                endFraction: fraction,
                lineWidth: lineWidth,
                roundEnd: true
            )
            .fill(palette.consumed)
        }
    }

    @ViewBuilder
    private func overBudgetRing(size: CGFloat, radius: CGFloat, minSafeFraction: Double) -> some View {
        let rawOverFraction = summary.overBudgetFraction

        if rawOverFraction >= 0.985 {
            stripedArc(startFraction: 0, endFraction: 1, roundEnd: false)
        } else {
            let fraction = CGFloat(max(minSafeFraction, min(0.97, rawOverFraction)))
            let capPoint = pointOnMidline(fraction: fraction, size: size, radius: radius)

            ZStack {
                AppRingSegmentShape(
                    startFraction: fraction,
                    endFraction: 1,
                    lineWidth: lineWidth,
                    roundEnd: false
                )
                .fill(palette.consumed, style: FillStyle(eoFill: true))

                Circle()
                    .frame(width: lineWidth + gapWidth * 2, height: lineWidth + gapWidth * 2)
                    .position(capPoint)
                    .blendMode(.destinationOut)
            }
            .compositingGroup()

            stripedArc(startFraction: 0, endFraction: fraction, roundEnd: true)
        }
    }

    private func stripedArc(
        startFraction: CGFloat,
        endFraction: CGFloat,
        roundEnd: Bool
    ) -> some View {
        let stripeWidth = max(1.6, lineWidth * 0.24)
        let stripeSpacing = max(2.2, lineWidth * 0.36)
        let segment = AppRingSegmentShape(
            startFraction: startFraction,
            endFraction: endFraction,
            lineWidth: lineWidth,
            roundEnd: roundEnd
        )

        return ZStack {
            segment
                .fill(palette.overStripeDark, style: FillStyle(eoFill: true))

            AppDiagonalStripesShape(stripeWidth: stripeWidth, spacing: stripeSpacing)
                .fill(palette.overStripeLight)
                .mask {
                    segment.fill(Color.black, style: FillStyle(eoFill: true))
                }
        }
    }

    private func pointOnMidline(fraction: CGFloat, size: CGFloat, radius: CGFloat) -> CGPoint {
        let angle = -CGFloat.pi / 2 + fraction * 2 * .pi
        return CGPoint(
            x: size / 2 + radius * cos(angle),
            y: size / 2 + radius * sin(angle)
        )
    }
}

/// Daily calorie ring, consumed/active breakdown, and macronutrient bars (matching the Daily Calories widgets).
struct AppCalorieSummaryCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let summary: CalorieSummary
    let selectedDay: Date
    let isConfigured: Bool
    let isLoading: Bool
    let canAdvanceDay: Bool
    let onPreviousDay: () -> Void
    let onNextDay: () -> Void
    let onCurrentDay: () -> Void
    let onTapSetup: () -> Void

    @State private var showsLoadingSpinner = false

    private var palette: AppCaloriePalette {
        AppCaloriePalette(colorScheme: colorScheme)
    }

    private var dayTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(selectedDay) {
            return "Today"
        }
        if calendar.isDateInYesterday(selectedDay) {
            return "Yesterday"
        }
        if calendar.isDate(selectedDay, equalTo: .now, toGranularity: .year) {
            return selectedDay.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return selectedDay.formatted(.dateTime.month(.abbreviated).day().year())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if isConfigured {
                dayHeader
            }

            HStack(alignment: .center, spacing: 18) {
                ringColumn
                    .frame(width: 136)

                if isConfigured {
                    macroColumn
                } else {
                    setupPrompt
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TempoPalette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(TempoPalette.line.opacity(0.7), lineWidth: 1)
        )
        .delayedLoadingIndicator(isLoading: isLoading, isPresented: $showsLoadingSpinner)
    }

    private var dayHeader: some View {
        HStack(spacing: 10) {
            Button(action: onPreviousDay) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(TempoPalette.ink)
                    .frame(width: 32, height: 32)
                    .background(TempoPalette.softGreen.opacity(0.75), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous day")

            Spacer(minLength: 4)

            Button(action: onCurrentDay) {
                HStack(spacing: 6) {
                    Text(dayTitle)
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
            .disabled(!canAdvanceDay)
            .accessibilityLabel(dayTitle)
            .accessibilityHint(canAdvanceDay ? "Returns to today" : "")

            Spacer(minLength: 4)

            Button(action: onNextDay) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(canAdvanceDay ? TempoPalette.ink : TempoPalette.muted.opacity(0.45))
                    .frame(width: 32, height: 32)
                    .background(TempoPalette.softGreen.opacity(canAdvanceDay ? 0.75 : 0.35), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canAdvanceDay)
            .accessibilityLabel("Next day")
        }
    }

    private var ringColumn: some View {
        let ringDiameter: CGFloat = 124
        let ringStroke: CGFloat = 10.5
        let gap: CGFloat = 2.6

        return VStack(spacing: 10) {
            ZStack {
                AppCalorieRingGraphic(
                    summary: summary,
                    isConfigured: isConfigured,
                    lineWidth: ringStroke,
                    gapWidth: gap
                )

                VStack(spacing: 1) {
                    if isConfigured {
                        Text(summary.displayValue.formatted(.number.grouping(.automatic)))
                            .font(.system(size: 27, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(TempoPalette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)

                        Text(summary.statusLabel)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(TempoPalette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    } else {
                        Image(systemName: "heart.text.square.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(palette.consumed)

                        Text("Set Up")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(TempoPalette.ink)
                    }
                }
                .padding(.horizontal, ringStroke + 8)
            }
            .frame(width: ringDiameter, height: ringDiameter)

            if isConfigured {
                breakdownFooter
            }
        }
    }

    private var breakdownFooter: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.footerConsumed)

                Text(Int(summary.consumedCalories.rounded()).formatted(.number.grouping(.automatic)))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(TempoPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 8)

            Rectangle()
                .fill(palette.divider)
                .frame(width: 1, height: 15)

            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.footerActivity)

                Text(Int(summary.exerciseCalories.rounded()).formatted(.number.grouping(.automatic)))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(TempoPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 8)
        }
    }

    private var macroColumn: some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(summary.macroProgress) { progress in
                macroRow(progress)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func macroRow(_ progress: MacroProgress) -> some View {
        let isOver = progress.fraction > 1.005
        let fillColor = palette.macroFill(for: progress.kind)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(progress.kind.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(TempoPalette.ink)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(Int(progress.consumedGrams.rounded()).formatted(.number.grouping(.automatic)))
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(TempoPalette.ink)
                    .lineLimit(1)

                Text(" / \(Int(progress.recommendedGrams.rounded()).formatted(.number.grouping(.automatic)))g")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(TempoPalette.muted)
                    .lineLimit(1)
            }
            .minimumScaleFactor(0.8)

            HStack(spacing: 8) {
                AppMacroProgressBar(
                    fraction: progress.fraction,
                    fillColor: fillColor,
                    trackColor: palette.goal
                )
                .frame(height: 6)

                Text("\(progress.percentage)%")
                    .font(.system(size: 11, weight: isOver ? .bold : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isOver ? fillColor : TempoPalette.muted)
                    .lineLimit(1)
                    .frame(minWidth: 34, alignment: .trailing)
            }
        }
    }

    private var setupPrompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Calories & Macros")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(TempoPalette.ink)

            Text("Connect Apple Health to track daily calories, active energy, and protein, carbs, and fat.")
                .font(.system(size: 12))
                .foregroundStyle(TempoPalette.muted)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onTapSetup) {
                Label("Connect Apple Health", systemImage: "heart.fill")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(TempoPalette.accentInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(TempoPalette.lime, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct AppMacroProgressBar: View {
    let fraction: Double
    let fillColor: Color
    let trackColor: Color

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(1, max(0, fraction))
            let fillWidth = clamped > 0 ? max(proxy.size.height, proxy.size.width * clamped) : 0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)

                Capsule()
                    .fill(fillColor)
                    .frame(width: fillWidth)
            }
        }
    }
}

/// 7-day calorie history bar chart matching `CalorieHistoryWidget`, with interactive day inspection.
struct AppCalorieHistoryCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    let history: CalorieHistory
    let isConfigured: Bool
    @State private var selectedDayID: Date?

    private var palette: AppCaloriePalette {
        AppCaloriePalette(colorScheme: colorScheme)
    }

    private var selectedDay: CalorieHistoryDay? {
        guard let selectedDayID else { return nil }
        return history.days.first { $0.id == selectedDayID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Last 7 Days")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(TempoPalette.ink)

                Spacer()

                Text("kcal")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(TempoPalette.muted)
            }

            if isConfigured {
                barChart
                    .frame(height: 158)

                if let selectedDay {
                    selectedDayDetail(selectedDay)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                legendRow
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "chart.bar.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(palette.consumed)

                    Text("Connect Apple Health to compare your daily intake against your calorie budget across the past 7 days.")
                        .font(.system(size: 12))
                        .foregroundStyle(TempoPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TempoPalette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(TempoPalette.line.opacity(0.7), lineWidth: 1)
        )
        .animation(.easeInOut(duration: 0.18), value: selectedDayID)
    }

    private var barChart: some View {
        GeometryReader { proxy in
            let dayCount = max(1, history.days.count)
            let groupSpacing: CGFloat = 6
            let groupWidth = max(1, (proxy.size.width - groupSpacing * CGFloat(dayCount - 1)) / CGFloat(dayCount))
            let barWidth = max(10, min(22, groupWidth * 0.56))
            let valueLabelHeight: CGFloat = 14
            let dayLabelHeight: CGFloat = 16
            let labelSpacing: CGFloat = 5
            let plotHeight = max(1, proxy.size.height - 1 - labelSpacing - dayLabelHeight)
            let barAreaHeight = max(1, plotHeight - valueLabelHeight - 3)
            let maximum = CalorieHistory.chartMaximum(for: history.days)

            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: groupSpacing) {
                    ForEach(history.days) { day in
                        let isSelected = selectedDayID == day.id
                        Button {
                            selectedDayID = isSelected ? nil : day.id
                        } label: {
                            VStack(spacing: 3) {
                                Spacer(minLength: 0)

                                Text(valueText(for: day))
                                    .font(.system(size: 10, weight: isSelected ? .bold : .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(day.hasConsumedData ? TempoPalette.ink : TempoPalette.muted)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .frame(width: groupWidth, height: valueLabelHeight)

                                dayBar(
                                    for: day,
                                    maximum: maximum,
                                    barWidth: barWidth,
                                    barAreaHeight: barAreaHeight,
                                    isSelected: isSelected
                                )
                            }
                            .frame(width: groupWidth, height: plotHeight, alignment: .bottom)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(height: plotHeight, alignment: .bottom)

                Rectangle()
                    .fill(palette.baseline)
                    .frame(height: 1)

                HStack(spacing: groupSpacing) {
                    ForEach(history.days) { day in
                        dayLabel(for: day, width: groupWidth, height: dayLabelHeight)
                    }
                }
                .padding(.top, labelSpacing)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
    }

    private func dayBar(
        for day: CalorieHistoryDay,
        maximum: Double,
        barWidth: CGFloat,
        barAreaHeight: CGFloat,
        isSelected: Bool
    ) -> some View {
        let budget = day.budget
        let consumed = max(0, day.consumedCalories)
        let goal = min(max(0, day.dailyGoal), budget)
        let height = { (value: Double) -> CGFloat in
            CGFloat(max(0, value) / maximum) * barAreaHeight
        }

        let eatenTop = snap(day.hasConsumedData ? max(2, height(min(consumed, budget))) : 0)
        let goalTop = max(eatenTop, snap(height(goal)))
        let budgetTop = max(goalTop, snap(height(budget)))
        let overTop = day.isOverBudget ? max(eatenTop, snap(height(consumed))) : eatenTop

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

        let goalLine = snap(height(goal))
        let coveredActive = max(0, eatenTop - goalLine)
        let showsCoveredActive = consumed > goal && goal < budget && coveredActive >= minimumSegment

        return ZStack(alignment: .bottom) {
            if eatenTop > 0 {
                Rectangle()
                    .fill(palette.consumed)
                    .frame(height: eatenTop)
            }

            if showsCoveredActive {
                ZStack {
                    Rectangle()
                        .fill(palette.consumed)

                    AppDiagonalStripesShape(stripeWidth: 1.6, spacing: 2.2)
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
                ZStack {
                    Rectangle()
                        .fill(palette.overStripeDark)

                    AppDiagonalStripesShape(stripeWidth: 1.6, spacing: 2.2)
                        .fill(palette.overStripeLight)
                }
                .clipped()
                .frame(height: overTop - eatenTop)
                .offset(y: -eatenTop)
            }
        }
        .frame(width: barWidth, height: totalHeight, alignment: .bottom)
        .clipShape(topRoundedShape(width: barWidth))
        .overlay {
            if isSelected {
                topRoundedShape(width: barWidth)
                    .stroke(TempoPalette.ink.opacity(0.65), lineWidth: 1.5)
            }
        }
    }

    private func dayLabel(for day: CalorieHistoryDay, width: CGFloat, height: CGFloat) -> some View {
        let isToday = history.todayStart.map { Calendar.current.isDate(day.dayStart, inSameDayAs: $0) } ?? false
        let isSelected = selectedDayID == day.id
        let title = isToday ? "Today" : day.dayStart.formatted(.dateTime.weekday(.abbreviated))

        return Text(title)
            .font(.system(size: 10.5, weight: (isToday || isSelected) ? .bold : .medium))
            .foregroundStyle((isToday || isSelected) ? TempoPalette.ink : TempoPalette.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: width, height: height)
    }

    private func selectedDayDetail(_ day: CalorieHistoryDay) -> some View {
        let isToday = history.todayStart.map { Calendar.current.isDate(day.dayStart, inSameDayAs: $0) } ?? false
        let dateLabel = isToday
            ? "Today"
            : day.dayStart.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        let remaining = Int(abs(day.remainingCalories).rounded())
        let statusText = day.isOverBudget
            ? "\(remaining.formatted()) over"
            : "\(remaining.formatted()) left"

        return HStack(spacing: 10) {
            Text(dateLabel)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(TempoPalette.ink)

            Spacer(minLength: 4)

            Text("\(Int(day.consumedCalories.rounded()).formatted()) in")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.footerConsumed)

            Text("+\(Int(day.exerciseCalories.rounded()).formatted()) act")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.footerActivity)

            Text(statusText)
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(day.isOverBudget ? palette.overStripeDark : TempoPalette.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(TempoPalette.canvas.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var legendRow: some View {
        HStack(spacing: 14) {
            legendItem(color: palette.consumed, label: "Consumed")
            legendItem(color: palette.goal, label: "Goal")
            legendItem(color: palette.activity, label: "Active")
            HStack(spacing: 5) {
                ZStack {
                    Rectangle().fill(palette.overStripeDark)
                    AppDiagonalStripesShape(stripeWidth: 1.4, spacing: 1.8)
                        .fill(palette.overStripeLight)
                }
                .frame(width: 9, height: 9)
                .clipShape(Circle())
                Text("Over")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(TempoPalette.muted)
            }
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

    private func snap(_ value: CGFloat) -> CGFloat {
        let scale = max(1, displayScale)
        return (value * scale).rounded() / scale
    }

    private func topRoundedShape(width: CGFloat) -> UnevenRoundedRectangle {
        let radius = min(4.5, width * 0.35)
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
