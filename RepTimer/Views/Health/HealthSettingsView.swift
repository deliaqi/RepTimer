import SwiftUI

struct HealthSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var calorieManager = CalorieHealthManager.shared
    @State private var goalText = ""
    @State private var showsSyncSpinner = false
    @FocusState private var isGoalFieldFocused: Bool

    private var isSyncLoading: Bool {
        calorieManager.hasConnectedHealthKit
            ? (calorieManager.isSyncing || calorieManager.isLoadingSleep)
            : calorieManager.isSyncing
    }

    private var bedtimeGoalBinding: Binding<Date> {
        Binding(
            get: { calorieManager.sleepBedtimeGoal.date() },
            set: { newDate in
                calorieManager.updateSleepBedtimeGoal(SleepBedtimeGoal(from: newDate))
            }
        )
    }

    private var durationGoalMinutesBinding: Binding<Int> {
        Binding(
            get: { calorieManager.sleepDurationGoal.totalMinutes },
            set: { newMinutes in
                calorieManager.updateSleepDurationGoal(SleepDurationGoal(totalMinutes: newMinutes))
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("CALORIES") {
                    HStack(spacing: 10) {
                        Text("Daily Goal")
                            .foregroundStyle(TempoPalette.ink)

                        Spacer()

                        TextField("2000", text: $goalText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(width: 72)
                            .focused($isGoalFieldFocused)
                            .onChange(of: goalText) { _, newValue in
                                let filtered = newValue.filter(\.isNumber)
                                if filtered != newValue {
                                    goalText = filtered
                                }
                                if let parsed = Double(filtered), parsed >= CalorieSharedConfig.minDailyGoal {
                                    calorieManager.updateDailyGoal(parsed)
                                }
                            }

                        Text("kcal")
                            .font(.subheadline)
                            .foregroundStyle(TempoPalette.muted)

                        Stepper(
                            "",
                            value: Binding(
                                get: { calorieManager.dailyGoal },
                                set: { newGoal in
                                    calorieManager.updateDailyGoal(newGoal)
                                    goalText = "\(Int(calorieManager.dailyGoal))"
                                }
                            ),
                            in: CalorieSharedConfig.minDailyGoal...CalorieSharedConfig.maxDailyGoal,
                            step: 50
                        )
                        .labelsHidden()
                    }

                    Text("Remaining calories are calculated as Daily Goal − Consumed + Active Exercise from Apple Health, and shared with the Home Screen and Lock Screen widgets.")
                        .font(.footnote)
                        .foregroundStyle(TempoPalette.muted)
                }

                Section("SLEEP") {
                    DatePicker(
                        "Bedtime Goal",
                        selection: bedtimeGoalBinding,
                        displayedComponents: .hourAndMinute
                    )
                    .foregroundStyle(TempoPalette.ink)

                    HStack(spacing: 10) {
                        Text("Duration Goal")
                            .foregroundStyle(TempoPalette.ink)

                        Spacer()

                        Text(calorieManager.sleepDurationGoal.formattedDuration)
                            .monospacedDigit()
                            .foregroundStyle(TempoPalette.ink)

                        Stepper(
                            "",
                            value: durationGoalMinutesBinding,
                            in: SleepDurationGoal.minMinutes...SleepDurationGoal.maxMinutes,
                            step: SleepDurationGoal.stepMinutes
                        )
                        .labelsHidden()
                    }

                    Text("Nights when you go to bed at or before your bedtime goal, or sleep at least your duration goal, count toward your monthly goals.")
                        .font(.footnote)
                        .foregroundStyle(TempoPalette.muted)
                }

                Section("APPLE HEALTH") {
                    if calorieManager.hasConnectedHealthKit {
                        if let lastUpdated = calorieManager.lastUpdated {
                            HStack {
                                Text("Last Synced")
                                    .foregroundStyle(TempoPalette.muted)
                                Spacer()
                                Text(lastUpdated.formatted(date: .omitted, time: .shortened))
                                    .monospacedDigit()
                                    .foregroundStyle(TempoPalette.ink)
                            }
                        }

                        Button {
                            Task {
                                await calorieManager.refreshAllHealthData()
                            }
                        } label: {
                            HStack {
                                Label("Sync Apple Health", systemImage: "arrow.triangle.2.circlepath")
                                Spacer()
                                if showsSyncSpinner {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                            }
                        }
                        .disabled(calorieManager.isSyncing || calorieManager.isLoadingSleep)
                    } else {
                        Button {
                            Task {
                                await calorieManager.requestAuthorizationAndSync()
                            }
                        } label: {
                            HStack {
                                Label("Connect Apple Health", systemImage: "heart.fill")
                                Spacer()
                                if showsSyncSpinner {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                            }
                        }
                        .disabled(calorieManager.isSyncing || !calorieManager.isHealthDataAvailable)
                    }

                    if let errorMessage = calorieManager.errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(TempoPalette.canvas)
            .navigationTitle("Health Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        commitGoalText()
                        dismiss()
                    }
                }
            }
            .onAppear {
                goalText = "\(Int(calorieManager.dailyGoal))"
            }
            .onChange(of: isGoalFieldFocused) { _, focused in
                if !focused {
                    commitGoalText()
                }
            }
            .delayedLoadingIndicator(isLoading: isSyncLoading, isPresented: $showsSyncSpinner)
        }
        .presentationBackground(TempoPalette.canvas)
    }

    private func commitGoalText() {
        if let parsed = Double(goalText) {
            calorieManager.updateDailyGoal(parsed)
        }
        goalText = "\(Int(calorieManager.dailyGoal))"
    }
}
