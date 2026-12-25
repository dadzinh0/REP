import XCTest
@testable import REP

final class REPSmartProgressionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func exercise(_ reps: [String] = ["10", "10", "10"], status: REPSetStatus = .completed) -> REPWorkoutExercise {
        REPWorkoutExercise(exerciseId: "bench", name: "Bench Press", targetSets: 3, targetReps: "8–10",
            sets: reps.map { REPSet(weight: "40", reps: $0, status: status) })
    }
    private func rules(_ equipment: REPEquipment = .barbell, minimum: Double? = nil, weights: [Double] = [], unit: String = "kg", increment: Double = 2.5) -> REPLoadRules {
        REPLoadRules(equipment: equipment, resistance: minimum, increment: increment, available: weights, unit: unit, options: REPTrainingOptions())
    }
    private func performance(_ exercise: REPWorkoutExercise, days: Double = 1) -> REPPerformance {
        REPPerformance(workoutID: UUID().uuidString, date: now.addingTimeInterval(-days * 86400), exercise: exercise, unit: "kg")
    }
    private func suggest(_ history: [REPPerformance], options: REPTrainingOptions = REPTrainingOptions(), pending: REPWorkoutExercise? = nil) -> REPRecommendation? {
        REPSmartProgression.recommendation(exercise: pending ?? exercise(status: .pending), history: history, unit: "kg", options: options, rules: rules(), now: now)
    }
    func testProgressAndMaintainUseWorkingSetsAndRIR() {
        XCTAssertEqual(suggest([performance(exercise())])?.weight, 42.5)
        XCTAssertEqual(suggest([performance(exercise(["10", "9", "8"]))])?.kind, .maintain)
        var prior = exercise(); prior.sets.append(REPSet(weight: "20", reps: "3", warmup: true))
        XCTAssertEqual(suggest([performance(prior)])?.kind, .progress)
        prior.sets[0].rir = "0"
        XCTAssertEqual(suggest([performance(prior)])?.kind, .maintain)
        prior.sets[0].rir = "2"
        XCTAssertEqual(suggest([performance(prior)])?.kind, .progress)
        prior.sets[1].weight = "37.5"
        XCTAssertNil(suggest([performance(prior)]))
    }
    func testPartialSkippedAndMissingSetsNeverMeanFailure() {
        var partial = exercise(["6", "6", "6"])
        partial.sets[2].status = .pending
        XCTAssertFalse(REPTraining.failed(partial, planned: 3, target: "8–10"))
        XCTAssertNil(suggest([performance(partial)]))
        partial.sets[2].status = .skipped
        XCTAssertFalse(REPTraining.failed(partial, planned: 3, target: "8–10"))
        partial.sets.removeLast()
        XCTAssertFalse(REPTraining.failed(partial, planned: 3, target: "8–10"))
        partial.skipped = true
        XCTAssertFalse(REPTraining.failed(partial, planned: 3, target: "8–10"))
        XCTAssertTrue(REPTraining.failed(exercise(["0", "0", "0"], status: .failed), planned: 3, target: "8–10"))
    }
    func testComparableUnderperformanceAndLoggingGaps() {
        let misses = (1...3).map { performance(exercise(["7", "6", "6"]), days: Double($0)) }
        XCTAssertEqual(suggest(misses)?.kind, .deload)
        XCTAssertEqual(suggest(misses)?.weight, 35)
        let returning = suggest([performance(exercise(), days: 35)])
        XCTAssertEqual(returning?.kind, .returning)
        XCTAssertEqual(returning?.weight, 32.5)
        XCTAssertTrue(returning?.explanation.contains("without logging") == true)
        var options = REPTrainingOptions(); options.returnSuggestions = false
        XCTAssertEqual(suggest([performance(exercise(), days: 35)], options: options)?.kind, .progress)
        options.smartSuggestions = false
        XCTAssertNil(suggest(misses, options: options))
        var manual = exercise(status: .pending); manual.sets[0].weight = "45"
        XCTAssertNil(suggest(misses, pending: manual))
        var changed = exercise(["6", "6", "6"]); changed.targetReps = "5–7"
        XCTAssertEqual(suggest([performance(changed, days: 4), misses[0], misses[1]])?.kind, .maintain)
    }
    func testEquipmentMinimumsInventoryAndWarmups() {
        for minimum in [17.0, 20.0] {
            let rule = rules(minimum: minimum)
            XCTAssertFalse(rule.accepts(minimum - 1))
            XCTAssertEqual(rule.adjusted(minimum, direction: -1), minimum)
            XCTAssertEqual(rule.adjusted(minimum, direction: 1), minimum + 2.5)
            XCTAssertEqual(rule.atOrBelow(5), minimum)
            let sets = REPTraining.warmups(weight: 40, unit: "kg", options: REPTrainingOptions(), rules: rule)
            XCTAssertTrue(sets.allSatisfy { rule.accepts(REPNumber.parse($0.weight)!) })
            XCTAssertEqual(Set(sets.map(\.weight)).count, sets.count)
        }
        XCTAssertEqual(rules(.smithMachine, minimum: 7).minimum, 7)
        XCTAssertEqual(rules(.ezBar, minimum: 8).adjusted(8, direction: -1), 8)
        XCTAssertEqual(rules(.dumbbell).minimum, 0)
        XCTAssertEqual(rules(.cable).minimum, 0)
        XCTAssertEqual(rules(.smithMachine).minimum, 0)
        XCTAssertEqual(rules(increment: 5).adjusted(40, direction: 1), 45)
        XCTAssertEqual(rules(increment: 5).adjusted(40, direction: -1), 35)
        XCTAssertEqual(rules(increment: 0).adjusted(40, direction: 1), 40)
        XCTAssertTrue(rules(.cable).accepts(2500))
        XCTAssertEqual(rules(.cable).adjusted(2499, direction: 1), 2501.5)
        XCTAssertNil(rules(.fixedBarbell, weights: [20, 60]).increased(20))
        XCTAssertNil(rules(.smithMachine).increased(40))
        XCTAssertNil(rules(.ezBar).atOrBelow(30))
        XCTAssertEqual(rules(.smithMachine, weights: [10, 20], increment: 10).increased(10), 20)
        let fixed = rules(.fixedBarbell, weights: [10, 15, 20])
        XCTAssertNil(rules(.fixedBarbell).increased(10))
        XCTAssertNil(rules(.fixedBarbell).atOrBelow(10))
        XCTAssertNil(rules(.fixedBarbell, weights: [10, 50]).reduced(50, percent: 10))
        XCTAssertNil(rules(.cable).reduced(2.5, percent: 10))
        XCTAssertEqual(fixed.increased(10), 15); XCTAssertNil(fixed.increased(20)); XCTAssertFalse(fixed.accepts(17.5))
        XCTAssertEqual(rules(unit: "lb").minimum, 45)
        XCTAssertEqual(REPTraining.convert(17, from: "kg", to: "lb"), 37.4785845706, accuracy: 0.0001)
        XCTAssertEqual(REPNumber.parse("7,5"), 7.5)
    }
    @MainActor func testConfirmedSuggestionPreservesHistoryAndManualEntry() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("data.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = REPStore(storageURL: url)
        let day = REPDay(name: "A", exercises: [REPExercise(id: "bench", name: "Bench Press", sets: 3, reps: "8–10", rest: 0)])
        store.addProgram(name: "Plan", days: [day])
        for _ in 0..<3 {
            store.startWorkout(day: day)
            store.update { $0.activeWorkout?.exercises[0].sets = self.exercise(["6", "6", "6"]).sets }
            store.finishWorkout()
        }
        store.startWorkout(day: day)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let originalHistory = try encoder.encode(store.backup.history)
        let active = store.activeWorkout!.exercises[0]
        XCTAssertEqual(store.recommendation(for: active)?.kind, .deload)
        XCTAssertEqual(active.sets[0].weight, "40")
        store.applyRecommendation(for: active)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].weight, "35")
        XCTAssertNil(store.recommendation(for: store.activeWorkout!.exercises[0]))
        let restored = try REPBackupCodec.decode(store.backupData())
        XCTAssertEqual(try encoder.encode(restored.history), originalHistory)
        store.updateSet(exerciseIndex: 0, setIndex: 0, weight: "15")
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertFalse(store.activeWorkout!.exercises[0].sets[0].isLogged)
        XCTAssertNotNil(store.weightValidation[store.activeWorkout!.exercises[0].sets[0].id])
        store.updateSet(exerciseIndex: 0, setIndex: 0, weight: "22,5")
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertTrue(store.activeWorkout!.exercises[0].sets[0].isLogged)
        store.setIncrement(exerciseID: "bench", increment: 5)
        store.adjustWeight(exerciseIndex: 0, setIndex: 1, direction: 1)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[1].weight, "40")
    }
    @MainActor func testTabsPreserveExactActiveWorkoutAndRestDeadline() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("data.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = REPStore(storageURL: url)
        store.startWorkout(day: store.activeProgram!.days[0])
        store.update { $0.activeWorkout?.timer = REPRestTimer(exerciseName: "Lift", setNumber: 1, duration: 90, endAt: 123456789) }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let before = try encoder.encode(store.activeWorkout)
        for _ in 0..<20 { store.selectedSection = .program; store.selectedSection = .history; store.selectedSection = .workout }
        XCTAssertEqual(try encoder.encode(store.activeWorkout), before)
        XCTAssertEqual(REPDesign.tabDuration(reduceMotion: true), 0)
        XCTAssertEqual(REPDesign.launchDuration(reduceMotion: true, restoring: false), 0)
        XCTAssertEqual(REPDesign.launchDuration(reduceMotion: false, restoring: true), 0)
        XCTAssertEqual(REPDesign.launchDuration(reduceMotion: false, restoring: false), 0.55)
    }
    func testAdditiveSettingsDecodeAndRoundTripPreserveOldFlags() throws {
        let old = try JSONDecoder().decode(REPTrainingOptions.self, from: Data("{\"progression\":true,\"deload\":false}".utf8))
        XCTAssertTrue(old.progression); XCTAssertFalse(old.deload); XCTAssertTrue(old.smartSuggestions)
        var backup = REPBackup.initial; backup.preferences.training = old
        backup.preferences.training.returnAfterDays = 42
        XCTAssertEqual(try REPBackupCodec.decode(REPBackupCodec.encode(backup)).preferences.training.returnAfterDays, 42)
        backup.preferences.training.returnAfterDays = 0
        XCTAssertThrowsError(try backup.validated())
    }
}
