import SwiftUI

private enum HealthTab: String, CaseIterable, Identifiable {
    case calorie
    case sleep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calorie: "Calories"
        case .sleep: "Sleep"
        }
    }

    var systemImage: String {
        switch self {
        case .calorie: "flame.fill"
        case .sleep: "moon.zzz.fill"
        }
    }
}

struct HealthView: View {
    @AppStorage("tempo.appearance") private var appearanceModeRaw = AppearanceMode.automatic.rawValue
    @AppStorage("tempo.themeColor") private var themeColorRaw = TempoThemeColor.lime.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabSelectionNamespace
    @State private var calorieManager = CalorieHealthManager.shared
    @State private var selectedTab: HealthTab = .calorie
    @State private var isHealthSettingsPresented = false

    private var selectedAppearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceModeRaw) ?? .automatic
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [TempoPalette.canvasTop, TempoPalette.canvasBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(TempoPalette.lime.opacity(0.22))
                .frame(width: 240, height: 240)
                .blur(radius: 75)
                .offset(x: 170, y: -280)
                .allowsHitTesting(false)

            Circle()
                .fill(TempoPalette.teal.opacity(0.30))
                .frame(width: 260, height: 260)
                .blur(radius: 85)
                .offset(x: -180, y: 320)
                .allowsHitTesting(false)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    tabBar
                        .id(themeColorRaw)

                    if let errorMessage = calorieManager.errorMessage {
                        errorBanner(errorMessage)
                    }

                    switch selectedTab {
                    case .calorie:
                        todayCaloriesSection
                        calorieHistorySection
                    case .sleep:
                        sleepCalendarSection
                        sleepDurationSection
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .padding(.bottom, 30)
            }
            .refreshable {
                await calorieManager.refreshAllHealthData()
            }
        }
        .navigationTitle("Health")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isHealthSettingsPresented = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(TempoPalette.ink)
                }
                .accessibilityLabel("Health Settings")
            }
        }
        .sheet(isPresented: $isHealthSettingsPresented) {
            HealthSettingsView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(selectedAppearance.preferredColorScheme)
        }
        .task {
            if calorieManager.hasConnectedHealthKit {
                await calorieManager.refreshAllHealthData()
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(HealthTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 12, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(isSelected ? TempoPalette.accentInk : TempoPalette.ink.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(TempoPalette.lime)
                                .matchedGeometryEffect(id: "healthTabSelection", in: tabSelectionNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .tempoGlass(in: Capsule())
        .overlay(
            Capsule()
                .stroke(TempoPalette.line.opacity(0.7), lineWidth: 1)
        )
    }

    private var todayCaloriesSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionHeading(
                calorieManager.isSelectedCalorieDayToday ? "TODAY'S CALORIES" : "DAILY CALORIES",
                trailing: "GOAL \(Int(calorieManager.dailyGoal.rounded()).formatted()) KCAL"
            )

            AppCalorieSummaryCard(
                summary: calorieManager.selectedCalorieSummary,
                selectedDay: calorieManager.selectedCalorieDay,
                isConfigured: calorieManager.hasConnectedHealthKit,
                isLoading: calorieManager.isLoadingCalorieDay,
                canAdvanceDay: calorieManager.canAdvanceCalorieDay,
                onPreviousDay: {
                    Task {
                        await calorieManager.stepCalorieDay(by: -1)
                    }
                },
                onNextDay: {
                    Task {
                        await calorieManager.stepCalorieDay(by: 1)
                    }
                },
                onCurrentDay: {
                    Task {
                        await calorieManager.selectTodayCalories()
                    }
                },
                onTapSetup: {
                    Task {
                        await calorieManager.requestAuthorizationAndSync()
                    }
                }
            )
        }
    }

    private var calorieHistorySection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionHeading("CALORIE HISTORY", trailing: "7 DAYS")

            AppCalorieHistoryCard(
                history: calorieManager.calorieHistory,
                isConfigured: calorieManager.hasConnectedHealthKit
            )
        }
    }

    private var sleepCalendarSection: some View {
        let sleepSummary = calorieManager.monthlySleepSummary

        return VStack(alignment: .leading, spacing: 11) {
            sectionHeading(
                "SLEEP TIME",
                trailing: "GOAL \(sleepSummary.bedtimeGoal.formattedTime().uppercased())"
            )

            SleepCalendarCard(
                metric: .bedtime,
                summary: sleepSummary,
                isConfigured: calorieManager.hasConnectedHealthKit,
                isLoading: calorieManager.isLoadingSleep,
                canAdvanceMonth: calorieManager.canAdvanceSleepMonth,
                onPreviousMonth: {
                    Task {
                        await calorieManager.stepSleepMonth(by: -1)
                    }
                },
                onNextMonth: {
                    Task {
                        await calorieManager.stepSleepMonth(by: 1)
                    }
                },
                onCurrentMonth: {
                    Task {
                        await calorieManager.selectCurrentSleepMonth()
                    }
                },
                onTapGoal: {
                    isHealthSettingsPresented = true
                }
            )
        }
    }

    private var sleepDurationSection: some View {
        let sleepSummary = calorieManager.monthlySleepSummary

        return VStack(alignment: .leading, spacing: 11) {
            sectionHeading(
                "SLEEP DURATION",
                trailing: "GOAL \(sleepSummary.durationGoal.formattedDuration.uppercased())"
            )

            SleepCalendarCard(
                metric: .duration,
                summary: sleepSummary,
                isConfigured: calorieManager.hasConnectedHealthKit,
                isLoading: calorieManager.isLoadingSleep,
                canAdvanceMonth: calorieManager.canAdvanceSleepMonth,
                onPreviousMonth: {
                    Task {
                        await calorieManager.stepSleepMonth(by: -1)
                    }
                },
                onNextMonth: {
                    Task {
                        await calorieManager.stepSleepMonth(by: 1)
                    }
                },
                onCurrentMonth: {
                    Task {
                        await calorieManager.selectCurrentSleepMonth()
                    }
                },
                onTapGoal: {
                    isHealthSettingsPresented = true
                }
            )
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.red)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(TempoPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(TempoPalette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.red.opacity(0.35), lineWidth: 1)
        )
    }

    private func sectionHeading(_ title: String, trailing: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10, weight: .black, design: .rounded))
                .tracking(1.5)
                .foregroundStyle(TempoPalette.ink)
            Spacer()
            Text(trailing)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(TempoPalette.muted)
        }
    }
}
