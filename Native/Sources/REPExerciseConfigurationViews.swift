import SwiftUI

struct REPEquipmentFields: View {
    @Binding var equipment: REPEquipment
    @Binding var customResistance: Bool
    @Binding var resistance: Double
    let unit: String
    let focus: FocusState<Bool>.Binding
    var body: some View {
        Picker("Equipment", selection: $equipment) {
            ForEach(REPEquipment.allCases) { item in Text(item.title).tag(item) }
        }.pickerStyle(.menu).accessibilityIdentifier("equipment.type")
        if equipment.usesPlates {
            HStack { Text("Custom starting resistance"); Spacer(); Toggle("Custom starting resistance", isOn: $customResistance).labelsHidden().fixedSize().accessibilityIdentifier("equipment.customResistance") }
            if customResistance {
                HStack {
                    Text("Starting resistance")
                    TextField("Resistance", value: $resistance, format: .number).keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing).focused(focus).accessibilityIdentifier("equipment.resistance")
                    Text(unit).foregroundStyle(.secondary)
                }
            }
            Text(equipment == .barbell ? "Without an override, use the bar weight from Training options. Enter total weight including the bar." : "Enter total working resistance including the machine’s starting resistance. Without an override, starting resistance is 0; check the machine’s label.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct REPExerciseNotesView: View {
    @ObservedObject var store: REPStore
    let exerciseID: String
    let name: String
    private let original: String
    @State private var text: String
    @FocusState private var editing: Bool
    @Environment(\.dismiss) private var dismiss
    init(store: REPStore, exerciseID: String, name: String, text: String) {
        self.store = store; self.exerciseID = exerciseID; self.name = name; original = text
        _text = State(initialValue: text)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text).font(.body).frame(minHeight: 180).focused($editing)
                        .accessibilityLabel("Exercise instructions").accessibilityIdentifier("notes.text")
                } header: { Text(name) } footer: { Text("Machine settings, seat height, bench angle, grip or technique. Saved notes carry into future workouts.") }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Exercise notes").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("notes.cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.saveInstructions(exerciseID: exerciseID, text: text); dismiss() }.accessibilityIdentifier("notes.save")
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false }.accessibilityIdentifier("keyboard.done") }
            }
            .interactiveDismissDisabled(text != original)
        }
    }
}
