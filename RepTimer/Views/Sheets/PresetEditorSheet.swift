import SwiftUI
import UIKit

struct PresetEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var workText: String
    @State private var restText: String
    @State private var roundsText: String
    @State private var preparationText: String
    @State private var cooldownText: String
    @State private var selectedSymbol: String

    private let symbols = [
        "timer", "dumbbell.fill", "figure.climbing", "figure.run",
        "figure.strengthtraining.traditional", "flame.fill", "heart.fill", "figure.cooldown"
    ]

    let preset: TimerPreset
    let isNew: Bool
    let onSave: (TimerPreset) -> Void

    init(preset: TimerPreset, isNew: Bool, onSave: @escaping (TimerPreset) -> Void) {
        self.preset = preset
        self.isNew = isNew
        self.onSave = onSave
        _name = State(initialValue: preset.name)
        _workText = State(initialValue: String(preset.work))
        _restText = State(initialValue: String(preset.rest))
        _roundsText = State(initialValue: String(preset.rounds))
        _preparationText = State(initialValue: String(preset.preparationSeconds))
        _cooldownText = State(initialValue: String(preset.cooldownSeconds))
        _selectedSymbol = State(initialValue: preset.symbol)
    }

    private var work: Int? { integer(workText, range: 1...86_399) }
    private var rest: Int? { integer(restText, range: 1...86_399) }
    private var rounds: Int? { integer(roundsText, range: 1...20) }
    private var preparation: Int? { integer(preparationText, range: 0...86_399) }
    private var cooldown: Int? { integer(cooldownText, range: 0...86_399) }
    private var cleanedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool {
        !cleanedName.isEmpty
            && work != nil
            && rest != nil
            && rounds != nil
            && preparation != nil
            && cooldown != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("NAME") {
                    TextField("Preset name", text: $name)
                        .textInputAutocapitalization(.words)
                }

                Section("ICON") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                        ForEach(symbols, id: \.self) { symbol in
                            Button {
                                selectedSymbol = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(selectedSymbol == symbol ? TempoPalette.accentInk : TempoPalette.muted)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 42)
                                    .background(
                                        selectedSymbol == symbol ? TempoPalette.lime.opacity(0.45) : TempoPalette.card,
                                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    )
                                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(selectedSymbol == symbol ? TempoPalette.forest : TempoPalette.line, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Preset icon \(symbol)")
                            .accessibilityAddTraits(selectedSymbol == symbol ? .isSelected : [])
                        }
                    }
                }

                Section("PREPARATION · SECONDS") {
                    numberField("0 for off", text: $preparationText)
                }

                Section("WORK · SECONDS") {
                    numberField("Seconds", text: $workText)
                }

                Section("REST · SECONDS") {
                    numberField("Seconds", text: $restText)
                }

                Section("COOLDOWN · SECONDS") {
                    numberField("0 for off", text: $cooldownText)
                }

                Section("ROUNDS") {
                    numberField("Rounds", text: $roundsText)
                }

                Section {
                    Text("Work and rest use 1 to 86,399 seconds. Set preparation or cooldown to 0 to turn them off. Rounds can be 1 to 20.")
                        .font(.footnote)
                        .foregroundStyle(TempoPalette.muted)
                }
            }
            .scrollContentBackground(.hidden)
            .background(TempoPalette.canvas)
            .navigationTitle(isNew ? "New Preset" : "Edit Preset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save", action: save)
                        .fontWeight(.bold)
                        .disabled(!isValid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { dismissKeyboard() }
                }
            }
        }
        .presentationBackground(TempoPalette.canvas)
    }

    private func numberField(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .keyboardType(.numberPad)
    }

    private func integer(_ text: String, range: ClosedRange<Int>) -> Int? {
        guard let value = Int(text), range.contains(value) else { return nil }
        return value
    }

    private func save() {
        guard isValid, let work, let rest, let rounds, let preparation, let cooldown else { return }
        onSave(TimerPreset(
            id: preset.id,
            name: cleanedName,
            detail: "Custom",
            work: work,
            rest: rest,
            rounds: rounds,
            symbol: selectedSymbol,
            preparationSeconds: preparation,
            cooldownSeconds: cooldown
        ))
        dismiss()
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
