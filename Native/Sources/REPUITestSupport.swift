#if DEBUG && targetEnvironment(simulator)
import Foundation

// Compiled only in Debug simulator builds. UI tests never use the user's data path.
enum REPUITestSupport {
    static func storageURL(normal: URL) -> URL {
        guard ProcessInfo.processInfo.arguments.contains("-rep-ui-testing") else { return normal }
        let folder = normal.deletingLastPathComponent().appendingPathComponent("UITests")
        let url = folder.appendingPathComponent("fixture.json")
        if ProcessInfo.processInfo.environment["REP_UI_KEEP"] != "1" {
            let scenario = ProcessInfo.processInfo.environment["REP_UI_SCENARIO"] ?? "ready"
            let exercise = REPExercise(id: "bench", name: "Bench Press", sets: 3, reps: "8–12", muscle: "Chest", rest: 90, increment: 2.5, loadType: "weighted")
            let exercises = scenario == "multi" ? [exercise, REPExercise(id: "row", name: "Seated Cable Row", sets: 3, reps: "8–12", muscle: "Back", rest: 90)] : [exercise]
            let day = REPDay(id: "upper", name: "Upper", exercises: exercises)
            let program = REPProgram(id: "ui-plan", name: "Hypertrophy", days: [day])
            var backup = REPBackup(programs: [program], activeProgramId: program.id)
            backup.preferences.theme = ProcessInfo.processInfo.environment["REP_UI_THEME"] ?? "system"
            backup.preferences.training.progression = scenario == "progression"
            backup.preferences.training.deload = scenario == "deload"
            let reps = scenario == "deload" ? "6" : ["progression", "smart"].contains(scenario) ? "12" : "10"
            let count = scenario == "deload" ? 3 : 1
            for index in 0..<count {
                var workout = REPWorkout(id: "saved-\(index)", startedAt: Date().addingTimeInterval(Double(index - count) * 86400).timeIntervalSince1970 * 1000,
                    programId: program.id, programName: program.name, dayId: day.id, dayName: "Saved Upper",
                    exercises: [REPWorkoutExercise(exerciseId: "bench", name: "Bench Press", muscle: "Chest", targetSets: 3, targetReps: "8–12", rest: 90, increment: 2.5,
                        sets: (0..<3).map { REPSet(id: "previous-\($0)", weight: "50", reps: reps, status: .completed) })], completedAt: Date().timeIntervalSince1970 * 1000, durationMs: 1800000)
                workout.weightUnit = "kg"
                if scenario == "returning" { workout.startedAt = Date().addingTimeInterval(-35 * 86400).timeIntervalSince1970 * 1000 }
                backup.history.append(workout)
            }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let data = try? REPBackupCodec.encode(backup) { try? data.write(to: url, options: .atomic) }
        }
        return url
    }
}
#endif
