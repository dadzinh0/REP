import SwiftUI

struct REPWorkoutDetailView: View {
    @State private var controlFeedback = 0
    @ObservedObject var store: REPStore
    @State private var workout: REPWorkout
    private let original: REPWorkout
    @State private var editing = false
    @State private var confirmResume = false
    @FocusState private var field: String?
    @Environment(\.dismiss) private var dismiss

    init(store: REPStore, workout: REPWorkout) {
        self.store = store; original = workout; _workout = State(initialValue: workout)
    }
    private var unit: String { workout.weightUnit ?? store.unit }
    private var canEdit: Bool { store.activeWorkout?.id != workout.id }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Program", value: workout.programName)
                    LabeledContent("Date", value: repDate(workout.startedAt, style: .dateTime.weekday(.wide).month(.wide).day().year()))
                    if let duration = workout.durationMs { LabeledContent("Duration", value: "\(Int(duration / 60_000)) min") }
                    if !editing {
                        Button("Resume this workout") { confirmResume = true }.accessibilityIdentifier("history.resume").disabled(store.activeWorkout != nil)
                        if store.activeWorkout != nil { Text("Finish or discard your active workout before resuming a saved session.").font(.footnote).foregroundStyle(.secondary) }
                    }
                }
                ForEach(workout.exercises.indices, id: \.self) { e in
                    Section {
                        ForEach(workout.exercises[e].sets.indices, id: \.self) { s in
                            setRow(exercise: e, set: s)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    if editing { Button("Remove set", role: .destructive) { workout.exercises[e].sets.remove(at: s) } }
                                }
                        }
                        if editing && workout.exercises[e].sets.filter({ !$0.warmup }).count < 30 {
                            Button("Add set") {
                                workout.exercises[e].sets.append(REPSet(reps: REPTraining.repRange(workout.exercises[e].targetReps).map { String($0.lowerBound) } ?? "", status: .pending))
                            }
                        }
                    } header: { Text(workout.exercises[e].name) }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .sensoryFeedback(.selection, trigger: controlFeedback)
            .navigationTitle(workout.dayName).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if editing { Button("Cancel") { workout = original; editing = false; field = nil } }
                    else { Button("Edit") { editing = true }.accessibilityIdentifier("history.edit").disabled(!canEdit) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing ? "Save" : "Done") {
                        if editing {
                            for e in workout.exercises.indices { workout.exercises[e].targetSets = workout.exercises[e].sets.filter { !$0.warmup }.count }
                            if store.saveCompletedWorkout(workout) { dismiss() }
                        } else { dismiss() }
                    }.disabled(editing && !validEdits).accessibilityIdentifier(editing ? "history.save" : "history.done")
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { field = nil }.accessibilityIdentifier("keyboard.done") }
            }
            .interactiveDismissDisabled(editing)
            .confirmationDialog("Resume this session?", isPresented: $confirmResume, titleVisibility: .visible) {
                Button("Resume workout") { if store.resumeWorkout(workout.id) { dismiss() } }.accessibilityIdentifier("history.confirmResume")
            } message: { Text("Existing sets are kept. Finish replaces this history entry; discarding the resumed session keeps the saved original. Continue in Workout.") }
        }
    }
    private func adjustReps(_ e: Int, _ s: Int, _ delta: Int) {
        workout.exercises[e].sets[s].reps = String(max(0, min(1000, (Int(workout.exercises[e].sets[s].reps) ?? 0) + delta)))
    }
    private var validEdits: Bool {
        workout.exercises.allSatisfy { exercise in exercise.sets.filter { !$0.warmup }.count <= 30 && exercise.sets.allSatisfy { set in
            (set.weight.isEmpty || REPNumber.parse(set.weight).map { $0.isFinite && $0 >= 0 } == true) &&
            (set.reps.isEmpty || Int(set.reps).map { (0...1000).contains($0) } == true) &&
            (set.status != .completed || set.canComplete)
        } }
    }
    @ViewBuilder private func setRow(exercise e: Int, set s: Int) -> some View {
        let set = workout.exercises[e].sets[s]
        if editing {
            VStack(spacing: 8) {
                HStack {
                    Text(set.warmup ? "W" : "\(s + 1)").foregroundStyle(.secondary).frame(width: 26)
                    TextField("Weight", text: $workout.exercises[e].sets[s].weight).keyboardType(.decimalPad).accessibilityIdentifier("history.weight.\(e).\(s)")
                        .focused($field, equals: "w-\(e)-\(s)")
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                    Text("×")
                    Button { controlFeedback &+= 1; adjustReps(e, s, -1) } label: { Image(systemName: "minus").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.borderless).accessibilityLabel("Decrease recorded reps").accessibilityIdentifier("history.minus.\(e).\(s)")
                    TextField("Reps", text: $workout.exercises[e].sets[s].reps).keyboardType(.numberPad).accessibilityIdentifier("history.reps.\(e).\(s)")
                        .focused($field, equals: "r-\(e)-\(s)").frame(width: 36)
                    Button { controlFeedback &+= 1; adjustReps(e, s, 1) } label: { Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.borderless).accessibilityLabel("Increase recorded reps").accessibilityIdentifier("history.plus.\(e).\(s)")
                }.monospacedDigit()
                HStack {
                    Toggle("Warm-up", isOn: $workout.exercises[e].sets[s].warmup).font(.caption)
                    Picker("Status", selection: $workout.exercises[e].sets[s].status) {
                        Text("Done").tag(REPSetStatus.completed)
                        Text("Pending").tag(REPSetStatus.pending)
                        Text("Failed").tag(REPSetStatus.failed)
                        Text("Skipped").tag(REPSetStatus.skipped)
                    }.labelsHidden()
                }
            }
        } else {
            HStack {
                Text(set.warmup ? "Warm-up" : "Set \(workout.exercises[e].sets.prefix(s + 1).filter { !$0.warmup }.count)").foregroundStyle(.secondary)
                Spacer()
                Text("\(set.weight.isEmpty ? "—" : set.weight) \(unit) × \(set.reps.isEmpty ? "—" : set.reps)").monospacedDigit()
                if set.isLogged { Image(systemName: "checkmark.circle.fill").foregroundStyle(REPBrand.red) }
            }
        }
    }
}

