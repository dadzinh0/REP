import SwiftUI

struct REPHistoryView: View {
    @ObservedObject var store: REPStore
    @State private var showInsights = false
    @State private var selectedWorkout: REPWorkout?

    var body: some View {
        List {
            Group {
                Button { showInsights = true } label: { Label("Records & volume", systemImage: "chart.xyaxis.line") }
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
                        .accessibilityIdentifier("history.workout." + workout.id)
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) { Button("Delete", role: .destructive) { store.deleteWorkout(workout.id) } }
                    }
                }
            }

        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showInsights = true } label: { Image(systemName: "chart.xyaxis.line") }.accessibilityLabel("Records and training volume")
            }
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
