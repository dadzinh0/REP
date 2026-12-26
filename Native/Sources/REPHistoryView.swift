import SwiftUI

struct REPHistoryView: View {
    @ObservedObject var store: REPStore
    @State private var showInsights = false
    @State private var selectedWorkout: REPWorkout?

    var body: some View {
        List {
            Group {
                Button { showInsights = true } label: { Label("Records & volume", systemImage: "chart.xyaxis.line").foregroundStyle(REPDesign.text).frame(minHeight: 44) }
                    .accessibilityIdentifier("history.insights")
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
                                        .font(.caption2.weight(.semibold)).tracking(0.8).foregroundStyle(.secondary).textCase(.uppercase)
                                }
                                .frame(width: 52, height: 56)
                                .overlay(alignment: .trailing) {
                                    Rectangle().fill(REPDesign.rule).frame(width: 1, height: 36).offset(x: 5)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(workout.dayName).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                                    Text(workout.programName + " · " + summary(workout)).font(.footnote).foregroundStyle(REPDesign.secondaryText)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 16)


                        }
                        .accessibilityIdentifier("history.workout." + workout.id)
                        .buttonStyle(REPQuietActionStyle())
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) { Button("Delete", role: .destructive) { store.deleteWorkout(workout.id) } }
                    }
                }
            }

        }
        .listStyle(.plain)
        .modifier(REPScreenStyle())
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { REPThemeMenu(store: store) }
        }
        .sheet(isPresented: $showInsights) { REPInsightsView(store: store) }
        .sheet(item: $selectedWorkout, onDismiss: { if store.activeWorkout?.resumedAt != nil { store.selectedSection = .workout } }) { REPWorkoutDetailView(store: store, workout: $0) }
    }

    private func summary(_ workout: REPWorkout) -> String {
        let count = workout.exercises.reduce(0) { sum, exercise in sum + exercise.sets.filter { !$0.warmup && $0.isLogged }.count }
        let duration = Int((workout.durationMs ?? 0) / 60_000)
        return "\(count) sets · \(duration) min"
    }
}
