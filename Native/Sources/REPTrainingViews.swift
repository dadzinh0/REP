import SwiftUI

struct REPTrainingSettingsView: View {
    @ObservedObject var store: REPStore
    @Environment(\.dismiss) private var dismiss
    @State private var options: REPTrainingOptions
    @State private var unit: String
    @FocusState private var editing: Bool

    init(store: REPStore) {
        self.store = store
        _options = State(initialValue: store.backup.preferences.training)
        _unit = State(initialValue: store.unit)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Double progression", isOn: $options.progression)
                    Text("Increase the next session’s weight when every working set reaches the upper rep target at the same load. Set each exercise’s increment in its editor; edit any suggested weight during training.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Toggle("Suggest deloads", isOn: $options.deload)
                    if options.deload {
                        Stepper("After \(options.failureThreshold) missed sessions", value: $options.failureThreshold, in: 1...10)
                        Stepper("Reduce by \(Int(options.reductionPercent))%", value: $options.reductionPercent, in: 1...50, step: 1)
                        Text("A miss means fewer than the planned working sets, or reps below the lower target. Skipped exercises do not count. You confirm each deload before any weight changes.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Units") {
                    Picker("Weight", selection: $unit) { Text("kg").tag("kg"); Text("lb").tag("lb") }
                        .disabled(store.activeWorkout != nil)
                    Text(store.activeWorkout == nil ? "Past sessions keep their recorded units. Displays convert to your selected unit." : "Finish or discard the active workout before changing units.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Warm-ups") {
                    REPWarmupSettings(options: $options, unit: unit, focus: $editing)
                }
                Section("Barbell and plates") {
                    REPPlateSettings(options: $options, unit: unit, focus: $editing)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Training options").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.saveTrainingOptions(options); store.setUnit(unit); dismiss() }.disabled(!options.isValid)
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } }
            }
        }
    }
}

struct REPWarmupSettings: View {
    @Binding var options: REPTrainingOptions
    let unit: String
    let focus: FocusState<Bool>.Binding
    var body: some View {
        ForEach(options.warmupPercentages.indices, id: \.self) { index in
            HStack {
                TextField("Percent", value: $options.warmupPercentages[index], format: .number)
                    .keyboardType(.decimalPad).focused(focus).frame(width: 45)
                Text("%").foregroundStyle(.secondary)
                Stepper("\(options.warmupReps[index]) reps", value: $options.warmupReps[index], in: 1...30)
                Button { options.warmupPercentages.remove(at: index); options.warmupReps.remove(at: index) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).accessibilityLabel("Remove warm-up stage \(index + 1)")
            }
        }
        if options.warmupPercentages.count < 8 {
            Button("Add warm-up stage") { options.warmupPercentages.append(50); options.warmupReps.append(5) }
        }
        HStack {
            Text("Round down to")
            Spacer()
            if unit == "kg" { TextField("kg", value: $options.roundingKg, format: .number).multilineTextAlignment(.trailing).keyboardType(.decimalPad).focused(focus) }
            else { TextField("lb", value: $options.roundingLb, format: .number).multilineTextAlignment(.trailing).keyboardType(.decimalPad).focused(focus) }
            Text(unit).foregroundStyle(.secondary)
        }
    }
}

struct REPPlateSettings: View {
    @Binding var options: REPTrainingOptions
    let unit: String
    let focus: FocusState<Bool>.Binding
    private var bar: Binding<Double> { unit == "kg" ? $options.barKg : $options.barLb }
    private var plates: Binding<[REPPlate]> { unit == "kg" ? $options.platesKg : $options.platesLb }
    var body: some View {
        HStack {
            Text("Barbell")
            TextField("Weight", value: bar, format: .number).keyboardType(.decimalPad).focused(focus).multilineTextAlignment(.trailing)
            Text(unit).foregroundStyle(.secondary)
        }
        ForEach(plates.wrappedValue.indices, id: \.self) { index in
            HStack {
                TextField("Plate", value: plates[index].weight, format: .number).keyboardType(.decimalPad).focused(focus).frame(width: 55)
                Text(unit).foregroundStyle(.secondary)
                Stepper("\(plates.wrappedValue[index].pairs) pairs", value: plates[index].pairs, in: 0...20)
                Button { plates.wrappedValue.remove(at: index) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).accessibilityLabel("Remove plate size")
            }
        }
        if plates.wrappedValue.count < 15 {
            Button("Add plate size") {
                let existing = Set(plates.wrappedValue.map(\.weight))
                let next = (1...100).map { Double($0) / 4 }.first { !existing.contains($0) } ?? 0.5
                plates.wrappedValue.append(REPPlate(weight: next, pairs: 1))
            }
        }
        Text("One pair is one plate on each side. Configure kg and lb inventories separately by selecting the unit above.")
            .font(.footnote).foregroundStyle(.secondary)
    }
}

struct REPExerciseToolsView: View {
    @ObservedObject var store: REPStore
    let exerciseID: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    @State private var weight: Double
    @State private var options: REPTrainingOptions
    @State private var plateResult: REPTraining.PlateResult?
    @State private var confirmWarmups = false
    @State private var confirmWeight = false
    @State private var showRecords = false

    init(store: REPStore, exercise: REPWorkoutExercise) {
        self.store = store; exerciseID = exercise.exerciseId
        _weight = State(initialValue: Double(exercise.sets.first(where: { !$0.warmup })?.weight ?? "") ?? 0)
        _options = State(initialValue: store.backup.preferences.training)
    }
    private var exercise: REPWorkoutExercise? { store.activeWorkout?.exercises.first { $0.exerciseId == exerciseID } }
    private var warmups: [REPSet] { REPTraining.warmups(weight: weight, unit: store.unit, options: options) }
    var body: some View {
        NavigationStack {
            Form {
                Section("Working weight") {
                    HStack {
                        TextField("Weight", value: $weight, format: .number).keyboardType(.decimalPad).focused($editing)
                        Text(store.unit).foregroundStyle(.secondary)
                    }
                    Button("Apply to remaining working sets") { confirmWeight = true }.disabled(!weight.isFinite || weight < 0)
                    Text("Logged sets keep their original values. You can also edit any individual set.").font(.footnote).foregroundStyle(.secondary)
                }
                if (exercise?.loadType ?? "weighted") == "weighted" {
                    Section {
                        DisclosureGroup("Warm-up calculator") {
                            REPWarmupSettings(options: $options, unit: store.unit, focus: $editing)
                            ForEach(warmups) { set in Text("\(set.weight) \(store.unit) × \(set.reps)").monospacedDigit() }
                            Button("Add warm-ups to today") { confirmWarmups = true }.disabled(warmups.isEmpty)
                            Text("Warm-ups are excluded from progression, records, and working-set totals. Loads are percentages rounded down, not a plate-loading prescription.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        DisclosureGroup("Plate calculator") {
                            REPPlateSettings(options: $options, unit: store.unit, focus: $editing)
                            Button("Calculate plates") {
                                editing = false
                                plateResult = REPTraining.plates(target: weight, bar: store.unit == "kg" ? options.barKg : options.barLb, inventory: store.unit == "kg" ? options.platesKg : options.platesLb)
                            }.disabled(!options.isValid)
                            if let result = plateResult {
                                LabeledContent("Achievable total", value: REPTraining.number(result.actual) + " " + store.unit)
                                Text(result.perSide.isEmpty ? "Bar only" : "Each side: " + result.perSide.map(REPTraining.number).joined(separator: " + ") + " " + store.unit)
                                    .font(.subheadline).monospacedDigit()
                                if result.remainder > 0.001 { Text("\(REPTraining.number(result.remainder)) \(store.unit) below target with this inventory.").font(.footnote).foregroundStyle(.secondary) }
                            } else { Text("Enter a target at least as heavy as the bar, up to 2,000 units, and a valid inventory.").font(.footnote).foregroundStyle(.secondary) }
                            Button("Save calculator settings") { store.saveTrainingOptions(options) }.disabled(!options.isValid)
                        }
                    }
                }
                Section { Button("Records and progression") { showRecords = true } }
            }
            .onChange(of: weight) { _, _ in plateResult = nil }
            .onChange(of: options) { _, _ in plateResult = nil }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(exercise?.name ?? "Exercise").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { store.flushPendingSave(); dismiss() } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } }
            }
            .confirmationDialog("Apply this working weight?", isPresented: $confirmWeight, titleVisibility: .visible) {
                Button("Apply \(REPTraining.number(weight)) \(store.unit)") { store.setWorkingWeight(exerciseID: exerciseID, weight: weight) }
            }
            .confirmationDialog("Add these warm-up sets?", isPresented: $confirmWarmups, titleVisibility: .visible) {
                Button("Add warm-ups") { store.addWarmups(exerciseID: exerciseID, sets: warmups) }
            } message: { Text("Unlogged warm-ups are replaced. Completed warm-ups are kept.") }
            .sheet(isPresented: $showRecords) { REPInsightsView(store: store, initialExerciseID: exerciseID) }
        }
    }
}
