import SwiftUI
import Charts

struct REPWeightPoint: Identifiable {
    var id: String
    var date: Date
    var weight: Double
}
struct REPWeekVolume: Identifiable {
    var date: Date
    var volume = REPVolume()
    var id: Date { date }
}
struct REPVolumeGroup: Identifiable {
    var id: String
    var name: String
    var volume = REPVolume()
}
struct REPVolumeReport {
    var weeks: [REPWeekVolume]
    var exercises: [REPVolumeGroup]
    var muscles: [REPVolumeGroup]
    init(workouts: [REPWorkout], unit: String, legacyUnit: String, since: Date = .distantPast) {
        var weeks: [Date: REPVolume] = [:]
        var exercises: [String: REPVolumeGroup] = [:]
        var muscles: [String: REPVolume] = [:]
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        for workout in workouts {
            let date = Date(timeIntervalSince1970: workout.startedAt / 1000)
            guard date >= since, let week = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { continue }
            let sourceUnit = workout.weightUnit ?? legacyUnit
            for exercise in workout.exercises where !exercise.skipped {
                let weighted = (exercise.loadType ?? "weighted") == "weighted"
                let muscle = exercise.muscle.trimmingCharacters(in: .whitespacesAndNewlines)
                let group = muscle.isEmpty || muscle.lowercased() == "other" ? "Unassigned" : muscle
                for set in exercise.sets where !set.warmup && set.isLogged && Int(set.reps).map({ $0 >= 0 }) == true {
                    weeks[week, default: REPVolume()].add(set, unit: sourceUnit, displayUnit: unit, weighted: weighted)
                    var item = exercises[exercise.exerciseId] ?? REPVolumeGroup(id: exercise.exerciseId, name: exercise.name)
                    item.volume.add(set, unit: sourceUnit, displayUnit: unit, weighted: weighted)
                    exercises[exercise.exerciseId] = item
                    muscles[group, default: REPVolume()].add(set, unit: sourceUnit, displayUnit: unit, weighted: weighted)
                }
            }
        }
        self.weeks = weeks.map { REPWeekVolume(date: $0.key, volume: $0.value) }.sorted { $0.date < $1.date }
        self.exercises = exercises.values.filter { $0.volume.sets > 0 }.sorted { $0.name < $1.name }
        self.muscles = muscles.map { REPVolumeGroup(id: $0.key, name: $0.key, volume: $0.value) }.filter { $0.volume.sets > 0 }.sorted { $0.name < $1.name }
    }
}

struct REPInsightsView: View {
    // Immutable snapshot: charts and records do no work during countdown ticks or text entry.
    private let workouts: [REPWorkout]
    private let unit: String
    private let contextualExercise: REPWorkoutExercise?
    @State private var exerciseID: String
    @State private var days = 90
    @Environment(\.dismiss) private var dismiss

    init(store: REPStore, initialExerciseID: String = "") {
        workouts = store.backup.history
        contextualExercise = store.activeWorkout?.exercises.first { $0.exerciseId == initialExerciseID }
        unit = store.unit
        let first = store.backup.history.flatMap(\.exercises).first?.exerciseId ?? ""
        _exerciseID = State(initialValue: initialExerciseID.isEmpty ? first : initialExerciseID)
    }
    private var exercises: [(id: String, name: String)] {
        var names: [String: String] = [:]
        for exercise in workouts.flatMap(\.exercises) { names[exercise.exerciseId] = exercise.name }
        if let exercise = contextualExercise { names[exercise.exerciseId] = exercise.name }
        return names.map { (id: $0.key, name: $0.value) }.sorted { $0.name < $1.name }
    }
    private var since: Date { days == 0 ? .distantPast : Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast }
    private var performances: [REPPerformance] {
        workouts.flatMap { workout in
            workout.exercises.filter { $0.exerciseId == exerciseID && !$0.skipped }.map {
                REPPerformance(workoutID: workout.id, date: Date(timeIntervalSince1970: workout.startedAt / 1000), exercise: $0, unit: workout.weightUnit ?? unit)
            }
        }.sorted { $0.date < $1.date }
    }
    private func points(_ performances: [REPPerformance]) -> [REPWeightPoint] {
        performances.filter { $0.date >= since && ($0.exercise.loadType ?? "weighted") == "weighted" }.compactMap { performance in
            let weights = performance.exercise.sets.filter { !$0.warmup && $0.isLogged && (Int($0.reps) ?? 0) > 0 }.compactMap { REPNumber.parse($0.weight) }.filter { $0 > 0 && $0.isFinite }
            guard let maximum = weights.max() else { return nil }
            return REPWeightPoint(id: performance.id, date: performance.date, weight: REPTraining.convert(maximum, from: performance.unit, to: unit))
        }
    }
    var body: some View {
        let selected = performances
        let records = REPRecords(performances: selected, displayUnit: unit)
        let graphPoints = points(selected)
        let volume = REPVolumeReport(workouts: workouts, unit: unit, legacyUnit: unit, since: since)
        NavigationStack {
            List {
                if exercises.isEmpty {
                    REPEmptyState(title: "No records yet", detail: "Finish a workout to see your training history here.")
                } else {
                    Section {
                        Picker("Exercise", selection: $exerciseID) {
                            ForEach(exercises, id: \.id) { item in Text(item.name).tag(item.id) }
                        }
                    }
                    Section("Personal records · all time") {
                        if let weight = records.maximumWeight { LabeledContent("Maximum weight", value: REPTraining.number(weight) + " " + unit).accessibilityIdentifier("records.weight") }
                        if let reps = records.maximumReps { LabeledContent("Most repetitions", value: String(reps)).accessibilityIdentifier("records.reps") }
                        if let estimate = records.estimatedMax { LabeledContent("Estimated 1RM", value: REPTraining.number(estimate) + " " + unit) }
                        Text("Estimates use Epley for sets of 2–12 reps; singles use the logged weight. Warm-ups and assisted/bodyweight loads are excluded from weight records and estimates.")
                            .font(.footnote).foregroundStyle(.secondary)
                        DisclosureGroup("Repetition records by weight") {
                            ForEach(records.repsByWeight.keys.sorted(), id: \.self) { weight in
                                LabeledContent(REPTraining.number(weight) + " " + unit, value: "\(records.repsByWeight[weight] ?? 0) reps")
                            }
                        }
                    }
                    Section {
                        Picker("Range", selection: $days) {
                            Text("1M").tag(30); Text("3M").tag(90); Text("1Y").tag(365); Text("All").tag(0)
                        }.pickerStyle(.segmented).accessibilityIdentifier("insights.range")
                    }
                    Section("Working weight · " + unit) {
                        if graphPoints.isEmpty { Text("No weighted working sets in this range.").foregroundStyle(.secondary) }
                        else {
                            Chart(graphPoints) { point in
                                LineMark(x: .value("Date", point.date), y: .value(unit, point.weight)).foregroundStyle(REPBrand.red)
                                PointMark(x: .value("Date", point.date), y: .value(unit, point.weight)).foregroundStyle(REPBrand.red)
                            }.frame(height: 190).accessibilityIdentifier("chart.weight").accessibilityLabel("Maximum completed working weight per session in " + unit)
                        }
                    }
                    Section("Weekly working sets · all exercises") {
                        if volume.weeks.isEmpty { Text("No completed working sets in this range.").foregroundStyle(.secondary) }
                        else {
                            Chart(volume.weeks) { week in
                                BarMark(x: .value("Week", week.date, unit: .weekOfYear), y: .value("Sets", week.volume.sets)).foregroundStyle(REPBrand.red)
                            }.frame(height: 150)
                            ForEach(volume.weeks.reversed()) { week in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Week of " + week.date.formatted(.dateTime.month(.abbreviated).day())).font(.subheadline.weight(.semibold))
                                    volumeText(week.volume)
                                }
                            }
                        }
                    }
                    Section {
                        DisclosureGroup("Volume by exercise") { ForEach(volume.exercises) { item in volumeRow(item) } }
                        DisclosureGroup("Volume by muscle group") { ForEach(volume.muscles) { item in volumeRow(item) } }
                    } footer: {
                        Text("Only completed working sets count. Volume load = recorded external weight × reps; missing weights and assisted/bodyweight loads are excluded. Muscle groups use your assigned labels. Weeks start Monday; range boundaries may show partial weeks. Historical entries without units use the original backup unit.")
                    }
                }
            }
            .navigationTitle("Records & volume").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("insights.done") } }
        }
    }
    private func volumeText(_ value: REPVolume) -> some View {
        let load = value.loadedSets == 0 ? "load unavailable" : REPTraining.number(value.load) + " " + unit + "·reps" + (value.loadedSets < value.sets ? " (known loads)" : "")
        return Text("\(value.sets) sets · \(value.reps) reps · " + load)
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
    }
    private func volumeRow(_ item: REPVolumeGroup) -> some View {
        VStack(alignment: .leading, spacing: 3) { Text(item.name).font(.subheadline); volumeText(item.volume) }
    }
}

