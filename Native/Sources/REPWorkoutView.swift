import SwiftUI
import UIKit

struct REPWorkoutView: View {
    @ObservedObject var store: REPStore
    @FocusState private var focusedField: String?
    @Environment(\.dynamicTypeSize) private var dynamicType
    @ScaledMetric(relativeTo: .caption2) private var setColumn: CGFloat = 24
    @State private var notesExercise: REPWorkoutExercise?
    @State private var toolExercise: REPToolContext?
    @State private var deloadExercise: REPWorkoutExercise?
    @State private var deloadWeight = 0.0
    @State private var hapticTick = 0
    @State private var pendingDeleteID: String?
    @State private var showingDeleteAlert = false
    @State private var confirmFinish = false
    @State private var confirmDiscard = false

    var body: some View {
        VStack(spacing: 0) {
            if let workout = store.activeWorkout {
                activeWorkout(workout)
            } else {
                workoutPicker
            }
        }
        .sheet(item: $notesExercise) { REPExerciseNotesView(store: store, exerciseID: $0.exerciseId, name: $0.name, text: store.instructions(for: $0)) }
        .sheet(item: $toolExercise) { REPExerciseToolsView(store: store, exercise: $0.exercise, initialTool: $0.tool) }
        .confirmationDialog("Apply deload?", isPresented: Binding(get: { deloadExercise != nil }, set: { if !$0 { deloadExercise = nil } }), titleVisibility: .visible, presenting: deloadExercise) { exercise in
            Button("Use " + REPTraining.number(deloadWeight) + " " + store.unit) {
                // The native sheet can clear its presentation binding before
                // invoking the action. Use its captured context on every OS.
                store.setWorkingWeight(exerciseID: exercise.exerciseId, weight: deloadWeight)
                deloadExercise = nil
            }.accessibilityIdentifier("exercise.confirmDeload")
            Button("Keep current weight") { deloadExercise = nil }
        } message: { _ in Text("Only remaining working sets change. Completed sets and history are kept.") }
        .sensoryFeedback(.selection, trigger: hapticTick)
        .alert("Delete logged set?", isPresented: $showingDeleteAlert) {
            Button("Delete logged set", role: .destructive) {
                if let id = pendingDeleteID { removeSet(id) }
                pendingDeleteID = nil
            }.accessibilityIdentifier("set.confirmDelete")
            Button("Cancel", role: .cancel) { pendingDeleteID = nil }
        } message: { Text("This removes the recorded set from today’s workout only.") }
        .onChange(of: focusedField) { _, _ in store.flushPendingSave() }
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done", action: dismissKeyboard).accessibilityIdentifier("keyboard.done") }
            ToolbarItem(placement: .topBarTrailing) { REPThemeMenu(store: store) }
            if store.activeWorkout != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Discard workout", role: .destructive) { confirmDiscard = true }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("Workout options")
                }
            }
        }
        .confirmationDialog("Finish this workout?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finish and save") { store.finishWorkout() }.accessibilityIdentifier("workout.confirmFinish")
            Button("Keep working", role: .cancel) { }
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { store.discardWorkout() }
            Button("Keep working", role: .cancel) { }
        } message: {
            Text("This active session will be removed. Your saved history stays unchanged.")
        }
    }

    private var workoutPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let program = store.activeProgram {
                    HStack(spacing: 8) {
                        Circle().fill(REPBrand.red).frame(width: 8, height: 8)
                        Text(program.name.uppercased())
                            .font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                    }
                    if program.days.isEmpty {
                        REPEmptyState(title: "No training days", detail: "Add a day and a few exercises in Program.")
                    } else {
                        ForEach(program.days) { day in
                            Button { store.startWorkout(day: day) } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "play.fill").font(.body.weight(.semibold)).foregroundStyle(REPBrand.red)
                                    .frame(width: 44, height: 44)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(day.name).font(.headline).foregroundStyle(.primary)
                                        Text("\(day.exercises.count) exercises · \(day.exercises.reduce(0) { $0 + $1.sets }) sets")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, REPDesign.gap)
                            }
                            .accessibilityIdentifier("workout.start." + day.id)
                            .buttonStyle(REPQuietActionStyle())
                            .disabled(day.exercises.isEmpty)
                            .opacity(day.exercises.isEmpty ? 0.55 : 1)
                        }
                    }
                } else {
                    REPEmptyState(title: "Create a program", detail: "Your workouts will appear here.")
                }
            }
            .padding(.horizontal, REPDesign.inset)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .background(REPDesign.canvas)
    }

    private func activeWorkout(_ workout: REPWorkout) -> some View {
        List {
                VStack(alignment: .leading, spacing: 5) {
                    Text(workout.dayName).font(.title2.bold()).onTapGesture { dismissKeyboard() }.accessibilityIdentifier("workout.heading")
                    Text(workout.programName + " · " + repDate(workout.startedAt))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)



                let completed = workout.exercises.reduce(0) { $0 + $1.sets.filter { $0.isLogged && !$0.warmup }.count }
                let planned = workout.exercises.reduce(0) { $0 + $1.sets.filter { !$0.warmup }.count }
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(completed) of \(planned) sets").font(.headline).accessibilityIdentifier("workout.progress")
                    }
                    Spacer()
                    Button { confirmFinish = true } label: { Text("Finish").frame(minWidth: 44, minHeight: 44) }.buttonStyle(REPQuietActionStyle()).accessibilityIdentifier("workout.finish")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(REPBrand.red)
                }
                .padding(.vertical, 4)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                ForEach(workout.exercises.indices, id: \.self) { index in
                    exerciseCard(workout.exercises[index], index: index)
                }

                Button { confirmFinish = true } label: {
                    Text("Finish workout").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
                }
                .buttonStyle(.borderedProminent).tint(REPBrand.red)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(10)
        .contentMargins(.horizontal, 12, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(REPDesign.canvas)
        .background(REPOutsideInputTap(enabled: focusedField != nil) { dismissKeyboard() })

        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let timer = workout.timer { restTimer(timer).padding(.horizontal, 12).padding(.vertical, 6).background(REPDesign.canvas) }
        }
    }

    private func dismissKeyboard() {
        focusedField = nil
        // Text selection can retain UIKit's responder after SwiftUI clears its
        // focus binding. Done must dismiss that responder as well.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        store.flushPendingSave()
    }

    private func exerciseCard(_ exercise: REPWorkoutExercise, index: Int) -> some View {
        let previous = store.previous(for: exercise.exerciseId)
        return Section {
            VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name).font(.title3.weight(.semibold))
                    Text("\(exercise.targetSets) × \(exercise.targetReps)" + (exercise.muscle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || exercise.muscle.lowercased() == "other" ? "" : " · \(exercise.muscle)"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { focusedField = nil; toolExercise = REPToolContext(exercise: exercise, tool: "weight") } label: {
                    Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44)
                }.buttonStyle(REPQuietActionStyle()).foregroundStyle(.secondary).accessibilityLabel("Tools for " + exercise.name).accessibilityIdentifier("exercise.tools." + exercise.exerciseId)
            }
            if let previous {
                    Text("Last session  ·  " + previous.sets.filter { $0.status == .completed && !$0.warmup }.map { "\($0.weight.isEmpty ? "—" : $0.weight) × \($0.reps.isEmpty ? "—" : $0.reps)" }.joined(separator: "   "))
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if dynamicType.isAccessibilitySize {
                Text("Weight in \(store.unit) · Repetitions · Log set").font(.caption).foregroundStyle(.secondary)
            } else {
            HStack(spacing: 2) {
                Text("SET").frame(width: setColumn)
                Text(store.unit.uppercased()).frame(maxWidth: .infinity)
                Text("REPS").frame(width: 132)
                Text("DONE").frame(width: 44)
            }
            .font(.caption2.weight(.semibold)).tracking(0.8).foregroundStyle(.secondary)
            }

            }
            .listRowSeparator(.hidden)
            ForEach(exercise.sets) { set in
                let setIndex = exercise.sets.firstIndex(where: { $0.id == set.id }) ?? 0
                let layout = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 2))
                layout {
                    Text(set.warmup ? "W" : "\(exercise.sets.prefix(setIndex + 1).filter { !$0.warmup }.count)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(set.status == .completed ? REPBrand.red : .secondary)
                        .frame(width: dynamicType.isAccessibilitySize ? nil : setColumn)
                    HStack(spacing: 2) {
                    REPAdjustmentButton(symbol: "minus", label: "Decrease weight for set \(setIndex + 1)", identifier: "set.weightMinus." + exercise.exerciseId + ".\(setIndex)") {
                        hapticTick &+= 1; store.adjustWeight(exerciseIndex: index, setIndex: setIndex, direction: -1)
                    }.frame(width: 44, height: 44).disabled(store.equipment(for: exercise) == .bodyweight)
                    TextField("—", text: setBinding(exerciseIndex: index, setIndex: setIndex, field: .weight))
                        .accessibilityIdentifier("set.weight." + exercise.exerciseId + ".\(setIndex)")
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: "weight-\(index)-\(setIndex)")
                        .multilineTextAlignment(.center)
                        .accessibilityLabel("Weight for set \(setIndex + 1), \(store.unit)")
                        .font(REPDesign.number)
                        .padding(.vertical, 9)
                        .frame(minHeight: 44)
                        .background(REPDesign.field, in: RoundedRectangle(cornerRadius: REPDesign.radius))
                    REPAdjustmentButton(symbol: "plus", label: "Increase weight for set \(setIndex + 1)", identifier: "set.weightPlus." + exercise.exerciseId + ".\(setIndex)") {
                        hapticTick &+= 1; store.adjustWeight(exerciseIndex: index, setIndex: setIndex, direction: 1)
                    }.frame(width: 44, height: 44).disabled(store.equipment(for: exercise) == .bodyweight)
                    }
                    HStack(spacing: 2) {
                    HStack(spacing: 0) {
                        REPAdjustmentButton(symbol: "minus", label: "Decrease reps for set \(setIndex + 1)", identifier: "set.minus." + exercise.exerciseId + ".\(setIndex)") {
                        hapticTick &+= 1; store.adjustReps(exerciseIndex: index, setIndex: setIndex, by: -1)
                    }.frame(width: 44, height: 44)
                    TextField("\(exercise.targetReps)", text: setBinding(exerciseIndex: index, setIndex: setIndex, field: .reps))
                        .accessibilityIdentifier("set.reps." + exercise.exerciseId + ".\(setIndex)")
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: "reps-\(index)-\(setIndex)")
                        .multilineTextAlignment(.center)
                        .accessibilityLabel("Repetitions for set \(setIndex + 1)")
                        .font(REPDesign.number)
                        .frame(minWidth: 44)
                        .padding(.vertical, 9)
                        .frame(minHeight: 44)
                        .background(REPDesign.field, in: RoundedRectangle(cornerRadius: REPDesign.radius))
                        REPAdjustmentButton(symbol: "plus", label: "Increase reps for set \(setIndex + 1)", identifier: "set.plus." + exercise.exerciseId + ".\(setIndex)") {
                        hapticTick &+= 1; store.adjustReps(exerciseIndex: index, setIndex: setIndex, by: 1)
                    }.frame(width: 44, height: 44)
                    }.frame(width: dynamicType.isAccessibilitySize ? nil : 132)
                    Button { focusedField = nil; store.toggleSet(exerciseIndex: index, setIndex: setIndex) } label: {
                        Text(set.isLogged ? set.reps : "○")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(set.isLogged ? .white : REPBrand.red)
                            .frame(width: 44, height: 44)
                            .background(set.isLogged ? REPBrand.red : REPBrand.red.opacity(0.09), in: Circle())
                    }
                    .buttonStyle(REPQuietActionStyle())
                    .disabled(!set.canComplete)
                    .opacity(!set.canComplete ? 0.4 : 1)
                    .accessibilityLabel(set.isLogged ? "Set \(setIndex + 1), \(set.reps) reps. Tap to reduce reps." : "Log set \(setIndex + 1), \(set.reps) reps")
                    .accessibilityValue(set.isLogged ? "Logged " + set.reps : "Not logged")
                    .accessibilityIdentifier("set.log." + exercise.exerciseId + ".\(setIndex)")
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("set.row." + exercise.exerciseId + ".\(setIndex)")
                .listRowSeparator(.hidden)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button("Delete", role: set.isLogged ? nil : .destructive) { requestDelete(set.id) }.buttonStyle(.automatic).tint(.red).accessibilityIdentifier("set.swipeDelete")
                }
                .contextMenu {
                    Button("Clear set") { clearSet(set.id) }.accessibilityIdentifier("set.clear")
                    Button("Delete set", role: .destructive) { requestDelete(set.id) }.accessibilityIdentifier("set.delete")
                }
                if let message = store.weightValidation[set.id] {
                    Text(message).font(.footnote).foregroundStyle(.primary)
                        .accessibilityIdentifier("set.weightError." + set.id)
                        .listRowSeparator(.hidden)
                }
            }

            // Hints sit below the set grid: dismissing one after a manual edit
            // must never move adjustment controls during a rapid tap sequence.
            if let suggestion = store.recommendation(for: exercise), store.deloadWeight(for: exercise) == nil {
                recommendation(suggestion, exercise: exercise).listRowSeparator(.hidden)
            } else if let reduced = store.deloadWeight(for: exercise), !store.dismissedSuggestions.contains(exercise.exerciseId) {
                Button("Deload suggested · " + REPTraining.number(reduced) + " " + store.unit) {
                    deloadWeight = reduced; deloadExercise = exercise
                }.font(.caption.weight(.semibold)).foregroundStyle(REPBrand.red).accessibilityIdentifier("exercise.deload." + exercise.exerciseId)
                    .buttonStyle(REPQuietActionStyle())
                    .listRowSeparator(.hidden)
            }

            VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(REPDesign.rule).frame(height: 1)
            HStack {
                Button { store.addSet(exerciseIndex: index) } label: {
                    Label("Add set", systemImage: "plus").font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }.buttonStyle(REPQuietActionStyle()).accessibilityIdentifier("set.add." + exercise.exerciseId)
                Spacer()
                    Text("\(exercise.rest)s rest").font(.caption).foregroundStyle(REPDesign.secondaryText)
            }
            .foregroundStyle(REPBrand.red)
            ViewThatFits(in: .horizontal) {
            exerciseActions(exercise)
            VStack(alignment: .leading, spacing: 0) { exerciseActions(exercise, compact: true) }
            }
            }
            .listRowSeparator(.hidden)
        }
        .listRowBackground(REPDesign.canvas)
        .listRowInsets(EdgeInsets(top: 12, leading: 4, bottom: 12, trailing: 4))
    }

    private func exerciseActions(_ exercise: REPWorkoutExercise, compact: Bool = false) -> some View {
            HStack(spacing: compact ? 8 : 16) {
                if (exercise.loadType ?? "weighted") == "weighted" {
                    Button("Warm-up") { toolExercise = REPToolContext(exercise: exercise, tool: "warmup") }.accessibilityIdentifier("exercise.warmup." + exercise.exerciseId)
                }
                if store.equipment(for: exercise).usesPlates {
                    Button("Plates") { toolExercise = REPToolContext(exercise: exercise, tool: "plates") }.accessibilityIdentifier("exercise.plates." + exercise.exerciseId)
                }
                if store.equipment(for: exercise) == .other {
                    Button("Set equipment") { toolExercise = REPToolContext(exercise: exercise, tool: "weight") }
                }
                Button("Progress") { toolExercise = REPToolContext(exercise: exercise, tool: "progress") }.accessibilityIdentifier("exercise.progress." + exercise.exerciseId)
                Button("Notes") { notesExercise = exercise }.accessibilityIdentifier("exercise.notes." + exercise.exerciseId)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }.font(.caption.weight(.semibold)).buttonStyle(REPQuietActionStyle()).foregroundStyle(.secondary)
                .frame(minHeight: 44)
    }

    private func recommendation(_ suggestion: REPRecommendation, exercise: REPWorkoutExercise) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup {
                Text(suggestion.explanation).font(.footnote).foregroundStyle(.secondary)
            } label: {
                Text(suggestion.title + " · " + REPTraining.number(suggestion.weight) + " " + store.unit)
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("exercise.recommendation." + exercise.exerciseId)
            }.tint(.secondary).frame(minHeight: 44)
            if suggestion.kind != .maintain {
                HStack(spacing: 24) {
                    Button("Apply suggestion") { store.applyRecommendation(for: exercise) }
                        .foregroundStyle(REPBrand.red).frame(minHeight: 44)
                        .accessibilityIdentifier("exercise.applySuggestion." + exercise.exerciseId)
                    Button("Keep previous weight") { store.ignoreRecommendation(exerciseID: exercise.exerciseId) }
                        .foregroundStyle(.secondary).frame(minHeight: 44)
                        .accessibilityIdentifier("exercise.ignoreSuggestion." + exercise.exerciseId)
                }.font(.caption.weight(.semibold)).buttonStyle(REPQuietActionStyle())
            }
        }
    }

    private func location(_ id: String) -> (Int, Int)? {
        guard let workout = store.activeWorkout else { return nil }
        for e in workout.exercises.indices {
            if let s = workout.exercises[e].sets.firstIndex(where: { $0.id == id }) { return (e, s) }
        }
        return nil
    }
    private func clearSet(_ id: String) {
        guard let (e, s) = location(id) else { return }
        focusedField = nil
        store.clearSet(exerciseIndex: e, setIndex: s)
    }
    private func requestDelete(_ id: String) {
        guard let (e, s) = location(id), let workout = store.activeWorkout else { return }
        focusedField = nil
        if workout.exercises[e].sets[s].isLogged {
            pendingDeleteID = id
            showingDeleteAlert = true
        }
        else { removeSet(id) }
    }
    private func removeSet(_ id: String) {
        guard let (e, s) = location(id) else { return }
        store.removeSet(exerciseIndex: e, setIndex: s)
    }

    private enum SetField: Equatable { case weight, reps }

    private func setBinding(exerciseIndex: Int, setIndex: Int, field: SetField) -> Binding<String> {
        Binding(
            get: {
                guard let set = store.backup.activeWorkout?.exercises[safe: exerciseIndex]?.sets[safe: setIndex] else { return "" }
                return field == .weight ? set.weight : set.reps
            },
            set: { value in
                if field == .weight { store.updateSet(exerciseIndex: exerciseIndex, setIndex: setIndex, weight: value) }
                else { store.updateSet(exerciseIndex: exerciseIndex, setIndex: setIndex, reps: value) }
            }
        )
    }

    private func restTimer(_ timer: REPRestTimer) -> some View {
        REPRestTimerView(store: store, timer: timer)
    }
}

private struct REPRestTimerView: View {
    @ObservedObject var store: REPStore
    let timer: REPRestTimer
    @Environment(\.scenePhase) private var scenePhase
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    var body: some View {
        TimelineView(REPRestSchedule(end: Date(timeIntervalSince1970: timer.endAt / 1000), running: scenePhase == .active && !timer.paused, lowPower: lowPower)) { context in
            let timerMs = timer.paused ? timer.remainingMs : timer.endAt - context.date.timeIntervalSince1970 * 1000
            let remaining = max(0, Int(ceil(timerMs / 1000)))
            VStack(spacing: 5) {
                HStack(spacing: 8) {
                    Image(systemName: remaining == 0 ? "checkmark.circle.fill" : "timer").foregroundStyle(REPBrand.red)
                    Text(timer.exerciseName).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text("\(remaining / 60):\(String(format: "%02d", remaining % 60))").accessibilityIdentifier("timer.countdown")
                        .font(.title3.bold().monospacedDigit()).foregroundStyle(REPBrand.red)
                }
                HStack {
                    Text(remaining == 0 ? "Rest complete" : timer.paused ? "Paused" : "Rest").accessibilityIdentifier("timer.state")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button { store.adjustRest(by: -30) } label: { Text("−30").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }.accessibilityIdentifier("timer.minus").disabled(remaining == 0)
                    Button { store.adjustRest(by: 30) } label: { Text("+30").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }.accessibilityIdentifier("timer.plus")
                    if remaining > 0 {
                        Button { store.toggleRestPause() } label: { Text(timer.paused ? "Resume" : "Pause").frame(minHeight: 44) }.accessibilityIdentifier("timer.pause")
                    }
                    Button { store.skipRest() } label: { Text(remaining == 0 ? "Done" : "Skip").frame(minWidth: 44, minHeight: 44) }
                }
                .font(.subheadline.weight(.semibold)).buttonStyle(.borderless)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(REPDesign.field, in: RoundedRectangle(cornerRadius: REPDesign.radius))
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}

// Finite schedule: no recurring entries after completion, while paused, or inactive.
struct REPRestSchedule: TimelineSchedule {
    let end: Date
    let running: Bool
    let lowPower: Bool

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] {
        guard running, end > startDate else { return [startDate] }
        let step: TimeInterval = lowPower || mode == .lowFrequency ? 2 : 1
        let count = Int(ceil(end.timeIntervalSince(startDate) / step))
        return (0..<count).map { startDate.addingTimeInterval(Double($0) * step) } + [end]
    }
}

private struct REPToolContext: Identifiable {
    let exercise: REPWorkoutExercise
    let tool: String
    var id: String { exercise.exerciseId + ":" + tool }
}
