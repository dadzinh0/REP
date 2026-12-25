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
                Section("Smart suggestions") {
                    REPTrainingToggle(title: "Show suggestions", isOn: $options.smartSuggestions, identifier: "settings.smartSuggestions")
                    REPTrainingToggle(title: "Suggest a lighter return", isOn: $options.returnSuggestions, identifier: "settings.returnSuggestions")
                    if options.returnSuggestions {
                        Stepper("After \(options.returnAfterDays) days without logs", value: $options.returnAfterDays, in: 7...180)
                        Stepper("Consider \(Int(options.returnReductionPercent))% less load", value: $options.returnReductionPercent, in: 5...30)
                    }
                    Text("Suggestions are optional. Missing logs do not prove inactivity. Apply a suggestion to change remaining working sets, or keep your own weight.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    REPTrainingToggle(title: "Double progression", isOn: $options.progression, identifier: "settings.progression")
                    Text("Automatically prefill the next achievable load when every working set reaches the upper target at the same weight. This existing preference is independent of inline suggestions.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    REPTrainingToggle(title: "Suggest deloads", isOn: $options.deload, identifier: "settings.deload")
                    if options.deload {
                        Stepper("After \(options.failureThreshold) missed sessions", value: $options.failureThreshold, in: 1...10)
                        Stepper("Reduce by \(Int(options.reductionPercent))%", value: $options.reductionPercent, in: 1...50, step: 1)
                        Text("A miss requires a fully logged session below the lower rep target or an explicitly failed set. Unlogged and skipped sets are unknown. You confirm each deload before any weight changes.")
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
            .modifier(REPScreenStyle())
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
                Button { options.warmupPercentages.remove(at: index); options.warmupReps.remove(at: index) } label: { Image(systemName: "minus.circle").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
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
    var showBar = true
    private var bar: Binding<Double> { unit == "kg" ? $options.barKg : $options.barLb }
    private var plates: Binding<[REPPlate]> { unit == "kg" ? $options.platesKg : $options.platesLb }
    var body: some View {
        if showBar && unit == "kg" {
            HStack {
                Text("Bar presets")
                Spacer()
                Button { bar.wrappedValue = 17 } label: { Text("17 kg").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.borderless)
                Button { bar.wrappedValue = 20 } label: { Text("20 kg").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.borderless)
            }
        }
        if showBar { HStack {
            Text("Barbell")
            TextField("Weight", value: bar, format: .number).keyboardType(.decimalPad).focused(focus).multilineTextAlignment(.trailing)
            Text(unit).foregroundStyle(.secondary)
        }
        }
        ForEach(plates.wrappedValue.indices, id: \.self) { index in
            HStack {
                TextField("Plate", value: plates[index].weight, format: .number).keyboardType(.decimalPad).focused(focus).frame(width: 55)
                Text(unit).foregroundStyle(.secondary)
                Stepper("\(plates.wrappedValue[index].pairs) pairs", value: plates[index].pairs, in: 0...20)
                Button { plates.wrappedValue.remove(at: index) } label: { Image(systemName: "minus.circle").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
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
    @State private var controlFeedback = 0
    @State private var availableText: String = ""
    @State private var increment: Double
    @State private var options: REPTrainingOptions
    @State private var plateResult: REPTraining.PlateResult?
    @State private var tool: String
    @State private var showRecords = false
    @State private var equipment: REPEquipment
    @State private var customResistance: Bool
    @State private var resistance: Double

    init(store: REPStore, exercise: REPWorkoutExercise, initialTool: String = "weight") {
        self.store = store; exerciseID = exercise.exerciseId
        let pending = exercise.sets.first { !$0.warmup && !$0.isLogged } ?? exercise.sets.first { !$0.warmup }
        _weight = State(initialValue: REPNumber.parse(pending?.weight ?? "") ?? 0)
        _increment = State(initialValue: exercise.increment)
        _options = State(initialValue: store.backup.preferences.training)
        let inferred = store.equipment(for: exercise)
        _equipment = State(initialValue: inferred)
        let starting = store.startingResistance(for: exercise)
        _customResistance = State(initialValue: starting != nil)
        _resistance = State(initialValue: inferred.startingResistance(override: starting, barWeight: store.unit == "kg" ? store.backup.preferences.training.barKg : store.backup.preferences.training.barLb))
        _tool = State(initialValue: initialTool == "plates" && !inferred.usesPlates ? "weight" : initialTool)
    }
    private var exercise: REPWorkoutExercise? { store.activeWorkout?.exercises.first { $0.exerciseId == exerciseID } }
    private var loadRules: REPLoadRules {
        REPLoadRules(equipment: equipment, resistance: customResistance ? resistance : nil, increment: increment,
                     available: availableText.split(separator: ";").compactMap { REPNumber.parse(String($0).trimmingCharacters(in: .whitespaces)) }, unit: store.unit, options: options)
    }
    private var warmups: [REPSet] { REPTraining.warmups(weight: weight, unit: store.unit, options: options, rules: loadRules) }
    private var needsStartingResistance: Bool {
        equipment.usesPlates && equipment != .barbell && !customResistance
    }
    private var starting: Double { equipment.startingResistance(override: customResistance ? resistance : nil, barWeight: store.unit == "kg" ? options.barKg : options.barLb) }
    private var validResistance: Bool { !customResistance || (resistance.isFinite && (0...2000).contains(resistance)) }
    private func calculate() {
        guard equipment.usesPlates, validResistance, !needsStartingResistance else { plateResult = nil; return }
        plateResult = REPTraining.plates(target: weight, bar: starting,
            inventory: store.unit == "kg" ? options.platesKg : options.platesLb)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tool", selection: $tool) {
                        Text("Weight").tag("weight"); Text("Warm-up").tag("warmup")
                        if equipment.usesPlates { Text("Plates").tag("plates") }; Text("Progress").tag("progress")
                    }.pickerStyle(.segmented).accessibilityIdentifier("tools.section")
                }
                if tool != "progress" {
                    Section("Working weight") {
                        HStack {
                            Button { controlFeedback &+= 1; weight = loadRules.adjusted(weight, direction: -1); editing = false } label: { Image(systemName: "minus.circle").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.borderless).accessibilityLabel("Decrease working weight")
                            TextField("Weight", value: $weight, format: .number).keyboardType(.decimalPad).focused($editing)
                                .multilineTextAlignment(.center).accessibilityIdentifier("tools.weight")
                            Text(store.unit).foregroundStyle(.secondary)
                            Button { controlFeedback &+= 1; weight = loadRules.adjusted(weight, direction: 1); editing = false } label: { Image(systemName: "plus.circle").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.borderless).accessibilityLabel("Increase working weight")
                        }
                        if tool == "weight" {
                            Button("Use for remaining sets") {
                                store.saveEquipment(exerciseID: exerciseID, equipment: equipment, startingResistance: equipment.usesPlates && customResistance ? resistance : nil)
                                store.saveAvailableWeights(exerciseID: exerciseID, weights: availableText.split(separator: ";").compactMap { REPNumber.parse(String($0).trimmingCharacters(in: .whitespaces)) })
                                store.setWorkingWeight(exerciseID: exerciseID, weight: weight); dismiss()
                            }
                                .disabled(!validResistance || !loadRules.accepts(weight)).accessibilityIdentifier("tools.applyWeight")
                            if !loadRules.accepts(weight) {
                                Text("Choose an available weight of at least \(REPTraining.number(loadRules.minimum)) \(store.unit), including starting resistance.").font(.footnote)
                            }
                            Text("Logged sets stay unchanged. Tap a weight in the workout to edit just that set.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if tool == "plates" && equipment.usesPlates {
                    Section("Plates on each side") {
                        if let result = plateResult {
                            Text(result.perSide.isEmpty ? "Starting resistance only" : result.perSide.map(REPTraining.number).joined(separator: " + ") + " " + store.unit)
                                .font(.headline).monospacedDigit().accessibilityIdentifier("tools.plateResult")
                            LabeledContent("Total including starting resistance", value: REPTraining.number(result.actual) + " " + store.unit)
                            if result.remainder > 0.001 { Text("\(REPTraining.number(result.remainder)) \(store.unit) below target with this inventory.").font(.footnote).foregroundStyle(.secondary) }
                        } else { Text(needsStartingResistance ? "Set this equipment’s starting resistance in Weight before calculating plates." : "Target must be at least the starting resistance and no more than 2,000 units.").font(.footnote).foregroundStyle(.secondary) }
                        Button("Calculate plates") { editing = false; calculate() }.disabled(!options.isValid).accessibilityIdentifier("tools.calculate")
                    }
                    Section {
                        DisclosureGroup("Available plates") { REPPlateSettings(options: $options, unit: store.unit, focus: $editing, showBar: false) }
                        Button("Save plate settings") { store.saveTrainingOptions(options); calculate() }.disabled(!options.isValid)
                    }
                }
                if tool == "weight" || tool == "plates" {
                    Section("Equipment") {
                        REPEquipmentFields(equipment: $equipment, customResistance: $customResistance, resistance: $resistance, unit: store.unit, focus: $editing)
                        TextField("Available weights, separated by semicolons", text: $availableText)
                            .focused($editing).accessibilityIdentifier("equipment.availableWeights")
                        Text("Optional: 5; 7,5; 10. Quick buttons select the next available weight.").font(.footnote).foregroundStyle(.secondary)
                        if equipment == .fixedBarbell {
                            Text("List your fixed bars to enable load recommendations. Manual logging remains available without setup.").font(.footnote).foregroundStyle(.secondary)
                        }
                        HStack { Text("Quick weight increment"); TextField("Increment", value: $increment, format: .number).keyboardType(.decimalPad).focused($editing) }
                        Button("Use equipment default increment") { increment = REPTraining.convert(equipment.defaultIncrement, from: "kg", to: store.unit) }
                        Button("Save equipment") {
                            store.saveAvailableWeights(exerciseID: exerciseID, weights: availableText.split(separator: ";").compactMap { REPNumber.parse(String($0).trimmingCharacters(in: .whitespaces)) })
                            store.saveEquipment(exerciseID: exerciseID, equipment: equipment, startingResistance: equipment.usesPlates && customResistance ? resistance : nil)
                            editing = false
                        }.disabled(!validResistance).accessibilityIdentifier("equipment.save")
                    }
                }
                if tool == "warmup" {
                    Section("Warm-up sets") {
                        if warmups.isEmpty { Text(needsStartingResistance ? "Set this equipment’s starting resistance in Weight before generating warm-ups." : "Enter a working weight above the equipment minimum to calculate warm-ups.").foregroundStyle(.secondary) }
                        ForEach(warmups) { set in Text("\(set.weight) \(store.unit) × \(set.reps)").monospacedDigit() }
                        Button("Add warm-ups to workout") {
                            store.saveTrainingOptions(options); store.addWarmups(exerciseID: exerciseID, sets: warmups); dismiss()
                        }.disabled(warmups.isEmpty).accessibilityIdentifier("tools.addWarmups")
                    }
                    Section {
                        DisclosureGroup("Customize warm-ups") { REPWarmupSettings(options: $options, unit: store.unit, focus: $editing) }
                    } footer: { Text("Unlogged warm-ups are replaced; logged ones stay. Warm-ups do not affect working-set totals, progression or records.") }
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
                        Text("Only fully logged, comparable sessions below target count. Unlogged sets and skipped exercises do not count as failure. Apply a suggestion to confirm a reduction.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Section { Button("Records and graphs") { showRecords = true } }
                }
            }
            .task(id: tool) { if tool == "plates" { calculate() } }
            .sensoryFeedback(.selection, trigger: controlFeedback)
            .onChange(of: weight) { _, _ in plateResult = nil }
            .onAppear { availableText = (store.definition(for: exerciseID)?.availableWeights ?? exercise?.availableWeights ?? []).map { REPTraining.number($0) }.joined(separator: "; ") }
            .onChange(of: equipment) { _, value in plateResult = nil; if tool == "plates" && !value.usesPlates { tool = "weight" } }
            .onChange(of: resistance) { _, _ in plateResult = nil }
            .onChange(of: customResistance) { _, _ in plateResult = nil }
            .onChange(of: options) { _, value in
                if tool == "progress", value.isValid { store.saveTrainingOptions(value) }
                plateResult = nil
            }
            .onChange(of: increment) { _, value in store.setIncrement(exerciseID: exerciseID, increment: value) }
            .onDisappear { store.flushPendingSave() }
            .modifier(REPScreenStyle())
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
