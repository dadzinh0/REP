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
                    REPTrainingToggle(title: "Double progression", isOn: $options.progression, identifier: "settings.progression")
                    Text("Increase the next session’s weight when every working set reaches the upper rep target at the same load. Set each exercise’s increment in its editor; edit any suggested weight during training.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    REPTrainingToggle(title: "Suggest deloads", isOn: $options.deload, identifier: "settings.deload")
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
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false }.accessibilityIdentifier("keyboard.done") }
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
    @State private var increment: Double
    @State private var options: REPTrainingOptions
    @State private var plateResult: REPTraining.PlateResult?
    @State private var tool: String
    @State private var showRecords = false

    init(store: REPStore, exercise: REPWorkoutExercise, initialTool: String = "weight") {
        self.store = store; exerciseID = exercise.exerciseId
        let pending = exercise.sets.first { !$0.warmup && !$0.isLogged } ?? exercise.sets.first { !$0.warmup }
        _weight = State(initialValue: Double(pending?.weight ?? "") ?? 0)
        _increment = State(initialValue: exercise.increment)
        _options = State(initialValue: store.backup.preferences.training)
        _tool = State(initialValue: initialTool)
    }
    private var exercise: REPWorkoutExercise? { store.activeWorkout?.exercises.first { $0.exerciseId == exerciseID } }
    private var warmups: [REPSet] { REPTraining.warmups(weight: weight, unit: store.unit, options: options) }
    private func calculate() {
        plateResult = REPTraining.plates(target: weight, bar: store.unit == "kg" ? options.barKg : options.barLb,
            inventory: store.unit == "kg" ? options.platesKg : options.platesLb)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tool", selection: $tool) {
                        Text("Weight").tag("weight"); Text("Warm-up").tag("warmup")
                        Text("Plates").tag("plates"); Text("Progress").tag("progress")
                    }.pickerStyle(.segmented).accessibilityIdentifier("tools.section")
                }
                if tool != "progress" {
                    Section("Working weight") {
                        HStack {
                            Button { weight = max(0, weight - max(0.25, increment)); editing = false } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).accessibilityLabel("Decrease working weight")
                            TextField("Weight", value: $weight, format: .number).keyboardType(.decimalPad).focused($editing)
                                .multilineTextAlignment(.center).accessibilityIdentifier("tools.weight")
                            Text(store.unit).foregroundStyle(.secondary)
                            Button { weight += max(0.25, increment); editing = false } label: { Image(systemName: "plus.circle") }.buttonStyle(.borderless).accessibilityLabel("Increase working weight")
                        }
                        if tool == "weight" {
                            Button("Use for remaining sets") { store.setWorkingWeight(exerciseID: exerciseID, weight: weight); dismiss() }
                                .disabled(!weight.isFinite || weight < 0).accessibilityIdentifier("tools.applyWeight")
                            Text("Logged sets stay unchanged. Tap a weight in the workout to edit just that set.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if tool == "warmup" {
                    Section("Warm-up sets") {
                        if warmups.isEmpty { Text("Enter a working weight above zero to calculate warm-ups.").foregroundStyle(.secondary) }
                        ForEach(warmups) { set in Text("\(set.weight) \(store.unit) × \(set.reps)").monospacedDigit() }
                        Button("Add warm-ups to workout") {
                            store.saveTrainingOptions(options); store.addWarmups(exerciseID: exerciseID, sets: warmups); dismiss()
                        }.disabled(warmups.isEmpty).accessibilityIdentifier("tools.addWarmups")
                    }
                    Section {
                        DisclosureGroup("Customize warm-ups") { REPWarmupSettings(options: $options, unit: store.unit, focus: $editing) }
                    } footer: { Text("Unlogged warm-ups are replaced; logged ones stay. Warm-ups do not affect working-set totals, progression or records.") }
                }
                if tool == "plates" {
                    Section("Plates on each side") {
                        if let result = plateResult {
                            Text(result.perSide.isEmpty ? "Bar only" : result.perSide.map(REPTraining.number).joined(separator: " + ") + " " + store.unit)
                                .font(.headline).monospacedDigit().accessibilityIdentifier("tools.plateResult")
                            LabeledContent("Total including bar", value: REPTraining.number(result.actual) + " " + store.unit)
                            if result.remainder > 0.001 { Text("\(REPTraining.number(result.remainder)) \(store.unit) below target with this inventory.").font(.footnote).foregroundStyle(.secondary) }
                        } else { Text("Target must be at least the bar weight and no more than 2,000 units.").font(.footnote).foregroundStyle(.secondary) }
                        Button("Calculate plates") { editing = false; calculate() }.disabled(!options.isValid).accessibilityIdentifier("tools.calculate")
                    }
                    Section {
                        DisclosureGroup("Bar and available plates") { REPPlateSettings(options: $options, unit: store.unit, focus: $editing) }
                        Button("Save plate settings") { store.saveTrainingOptions(options); calculate() }.disabled(!options.isValid)
                    }
                }
                if tool == "progress" {
                    Section("Double progression") {
                        REPTrainingToggle(title: "Double progression", isOn: $options.progression, identifier: "progress.enabled")
                        if let exercise { Text(store.progressionSummary(for: exercise)).font(.subheadline).accessibilityIdentifier("progress.reason") }
                        HStack {
                            Text("Weight increment")
                            TextField("Increment", value: $increment, format: .number).keyboardType(.decimalPad).focused($editing)
                                .multilineTextAlignment(.trailing).accessibilityIdentifier("progress.increment")
                            Text(store.unit).foregroundStyle(.secondary)
                        }
                        Text("For this exercise: reach the upper rep target on all working sets at the same weight, then add the increment next session and restart at the lower rep target. Mixed weights or unlogged sets repeat the weight.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Deload suggestions") {
                        REPTrainingToggle(title: "Suggest deloads", isOn: $options.deload, identifier: "progress.deload")
                        if options.deload {
                            Stepper("After \(options.failureThreshold) missed sessions", value: $options.failureThreshold, in: 1...10)
                            Stepper("Reduce by \(Int(options.reductionPercent))%", value: $options.reductionPercent, in: 1...50)
                        }
                        Text("A miss is fewer than the planned sets or reps below the lower target. Reps within your range are not a failure. Deloads require confirmation; settings apply across exercises.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Section { Button("Records and graphs") { showRecords = true } }
                }
            }
            .task(id: tool) { if tool == "plates" { calculate() } }
            .onChange(of: weight) { _, _ in plateResult = nil }
            .onChange(of: options) { _, value in
                if tool == "progress", value.isValid { store.saveTrainingOptions(value) }
                plateResult = nil
            }
            .onChange(of: increment) { _, value in store.setIncrement(exerciseID: exerciseID, increment: value) }
            .onDisappear { store.flushPendingSave() }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(exercise?.name ?? "Exercise").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { store.flushPendingSave(); dismiss() }.accessibilityIdentifier("tools.done") }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false }.accessibilityIdentifier("keyboard.done") }
            }
            .sheet(isPresented: $showRecords) { REPInsightsView(store: store, initialExerciseID: exerciseID) }
        }
    }
}

private struct REPTrainingToggle: View {
    let title: String
    @Binding var isOn: Bool
    let identifier: String
    var body: some View {
        HStack {
            Button(title) { isOn.toggle() }.buttonStyle(.borderless).foregroundStyle(.primary)
            Spacer()
            Toggle(title, isOn: $isOn).labelsHidden().fixedSize().accessibilityIdentifier(identifier)
        }
    }
}
