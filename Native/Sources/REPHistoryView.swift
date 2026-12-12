import SwiftUI

struct REPHistoryView: View {
    @ObservedObject var store: REPStore
    @State private var selectedWorkout: REPWorkout?

    var body: some View {
        List {
            Group {
                if store.history.isEmpty {
                    REPEmptyState(title: "No workouts yet", detail: "Finished sessions will be saved here.")
                } else {
                    ForEach(store.history) { workout in
                        Button { selectedWorkout = workout } label: {
                            HStack(spacing: 13) {
                                VStack(spacing: 1) {
                                    Text(Date(timeIntervalSince1970: workout.startedAt / 1000).formatted(.dateTime.day()))
                                        .font(.title3.bold().monospacedDigit())
                                    Text(Date(timeIntervalSince1970: workout.startedAt / 1000).formatted(.dateTime.month(.abbreviated)))
                                        .font(.system(size: 9, weight: .bold)).tracking(0.8).foregroundStyle(.secondary).textCase(.uppercase)
                                }
                                .frame(width: 45, height: 48)
                                .background(REPBrand.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(workout.dayName).font(.headline).foregroundStyle(.primary)
                                    Text(workout.programName).font(.caption).foregroundStyle(.secondary)
                                    Text(summary(workout)).font(.caption).foregroundStyle(.tertiary)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                            }
                            .padding(13)
                            .background(.background, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.quaternary, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) { Button("Delete", role: .destructive) { store.deleteWorkout(workout.id) } }
                    }
                }
            }

        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { REPThemeMenu(store: store) } }
        .sheet(item: $selectedWorkout) { REPWorkoutDetailView(workout: $0, unit: store.unit) }
    }

    private func summary(_ workout: REPWorkout) -> String {
        let count = workout.exercises.reduce(0) { sum, exercise in sum + exercise.sets.filter { !$0.warmup && $0.status == .completed }.count }
        let duration = Int((workout.durationMs ?? 0) / 60_000)
        return "\(count) sets · \(duration) min"
    }
}

private struct REPWorkoutDetailView: View {
    let workout: REPWorkout
    let unit: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Program", value: workout.programName)
                    LabeledContent("Date", value: repDate(workout.startedAt, style: .dateTime.weekday(.wide).month(.wide).day().year()))
                    if let duration = workout.durationMs {
                        LabeledContent("Duration", value: "\(Int(duration / 60_000)) min")
                    }
                }
                ForEach(workout.exercises) { exercise in
                    Section {
                        ForEach(exercise.sets.indices, id: \.self) { index in
                            let set = exercise.sets[index]
                            HStack {
                                Text(set.warmup ? "Warm-up" : "Set \(index + 1)")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(set.weight.isEmpty ? "—" : set.weight) \(unit) × \(set.reps.isEmpty ? "—" : set.reps)")
                                    .font(.body.monospacedDigit())
                                if set.status == .completed {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(REPBrand.red)
                                }
                            }
                        }
                    } header: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(exercise.name)
                            Text("Target \(exercise.targetSets) × \(exercise.targetReps)").font(.caption).textCase(nil)
                        }
                    }
                }
            }
            .navigationTitle(workout.dayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
