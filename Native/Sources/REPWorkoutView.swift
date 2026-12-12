import SwiftUI

struct REPWorkoutView: View {
    @ObservedObject var store: REPStore
    @State private var confirmFinish = false
    @State private var confirmDiscard = false

    var body: some View {
        Group {
            if let workout = store.activeWorkout {
                activeWorkout(workout)
            } else {
                workoutPicker
            }
        }
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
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
            Button("Finish and save") { store.finishWorkout() }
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
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12).fill(REPBrand.red.opacity(0.10))
                                        Image(systemName: "play.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(REPBrand.red)
                                    }
                                    .frame(width: 44, height: 44)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(day.name).font(.headline).foregroundStyle(.primary)
                                        Text("\(day.exercises.count) exercises · \(day.exercises.reduce(0) { $0 + $1.sets }) sets")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                                }
                                .padding(14)
                                .background(.background, in: RoundedRectangle(cornerRadius: 18))
                                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.quaternary, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .disabled(day.exercises.isEmpty)
                            .opacity(day.exercises.isEmpty ? 0.55 : 1)
                        }
                    }
                } else {
                    REPEmptyState(title: "Create a program", detail: "Your workouts will appear here.")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func activeWorkout(_ workout: REPWorkout) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(workout.dayName).font(.largeTitle.bold())
                    Text(workout.programName + " · " + repDate(workout.startedAt))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let timer = workout.timer {
                    restTimer(timer)
                }

                let completed = workout.exercises.reduce(0) { $0 + $1.sets.filter { $0.status == .completed && !$0.warmup }.count }
                let planned = workout.exercises.reduce(0) { $0 + $1.sets.filter { !$0.warmup }.count }
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(completed) of \(planned) sets").font(.headline)
                        Text("Your session saves as you go.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Finish") { confirmFinish = true }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(REPBrand.red)
                }
                .padding(14)
                .background(.background, in: RoundedRectangle(cornerRadius: 16))

                ForEach(workout.exercises.indices, id: \.self) { index in
                    exerciseCard(workout.exercises[index], index: index)
                }

                Button { confirmFinish = true } label: {
                    Text("Finish workout").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
                }
                .buttonStyle(.borderedProminent).tint(REPBrand.red)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func exerciseCard(_ exercise: REPWorkoutExercise, index: Int) -> some View {
        let previous = store.previous(for: exercise.exerciseId)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name).font(.headline)
                    Text("\(exercise.targetSets) × \(exercise.targetReps) · \(exercise.muscle)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(exercise.rest)s")
                    .font(.caption.monospacedDigit().weight(.medium)).foregroundStyle(.secondary)
            }
            if let previous {
                Text("LAST  ·  " + previous.sets.filter { $0.status == .completed && !$0.warmup }.map { "\($0.weight.isEmpty ? "—" : $0.weight) × \($0.reps.isEmpty ? "—" : $0.reps)" }.joined(separator: "   "))
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 7) {
                Text("SET").frame(width: 28)
                Text(store.unit.uppercased()).frame(maxWidth: .infinity)
                Text("REPS").frame(width: 56)
                Text("DONE").frame(width: 48)
            }
            .font(.system(size: 9, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(.tertiary)

            ForEach(exercise.sets.indices, id: \.self) { setIndex in
                let set = exercise.sets[setIndex]
                HStack(spacing: 7) {
                    Text(set.warmup ? "W" : "\(setIndex + 1)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(set.status == .completed ? REPBrand.red : .secondary)
                        .frame(width: 28)
                    TextField("—", text: setBinding(exerciseIndex: index, setIndex: setIndex, field: .weight))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.body.monospacedDigit())
                        .padding(.vertical, 9)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 9))
                    Text("×").font(.caption.weight(.medium)).foregroundStyle(.tertiary)
                    TextField("\(exercise.targetReps)", text: setBinding(exerciseIndex: index, setIndex: setIndex, field: .reps))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.body.monospacedDigit())
                        .frame(width: 56)
                        .padding(.vertical, 9)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 9))
                    Button { store.toggleSet(exerciseIndex: index, setIndex: setIndex) } label: {
                        Image(systemName: set.status == .completed ? "checkmark" : "circle")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(set.status == .completed ? .white : REPBrand.red)
                            .frame(width: 42, height: 38)
                            .background(set.status == .completed ? REPBrand.red : REPBrand.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(set.status == .completed ? "Mark set \(setIndex + 1) incomplete" : "Complete set \(setIndex + 1)")
                }
            }

            Button { store.addSet(exerciseIndex: index) } label: {
                Label("Add set", systemImage: "plus").font(.subheadline.weight(.medium))
            }
            .foregroundStyle(REPBrand.red)
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.quaternary, lineWidth: 1))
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
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let timerMs = timer.paused ? timer.remainingMs : timer.endAt - context.date.timeIntervalSince1970 * 1000
            let remaining = max(0, Int(ceil(timerMs / 1000)))
            HStack(spacing: 12) {
                Image(systemName: remaining == 0 ? "checkmark.circle.fill" : "timer")
                    .font(.title3.weight(.semibold)).foregroundStyle(REPBrand.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text(timer.paused ? "REST PAUSED" : remaining == 0 ? "REST COMPLETE" : "REST · \(timer.exerciseName)")
                        .font(.caption.weight(.bold)).tracking(0.6).foregroundStyle(.secondary)
                    Text(remaining == 0 && !timer.paused ? "Ready for set \(timer.setNumber + 1)" : "\(remaining / 60):\(String(format: "%02d", remaining % 60))")
                        .font(.title2.weight(.bold).monospacedDigit())
                }
                Spacer()
                if remaining > 0 || timer.paused {
                    Button("+30") { store.adjustRest(by: 30) }
                        .font(.subheadline.weight(.semibold))
                    Button(timer.paused ? "Resume" : "Pause") { store.toggleRestPause() }
                        .font(.subheadline.weight(.semibold))
                    Button("Skip") { store.skipRest() }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(REPBrand.red)
                } else {
                    Button { store.skipRest() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .accessibilityLabel("Dismiss rest timer")
                }
            }
            .padding(14)
            .background(REPBrand.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}
