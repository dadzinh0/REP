import XCTest
@testable import REP

final class REPTrainingTests: XCTestCase {
    @MainActor private func makeStore() -> REPStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let store = REPStore(storageURL: folder.appendingPathComponent("data.json"))
        store.addProgram(name: "Plan", days: [REPDay(name: "A", exercises: [REPExercise(id: "lift", name: "Squat", sets: 2, reps: "6–8", rest: 0, increment: 2.5)])])
        store.saveEquipment(exerciseID: "lift", equipment: .other, startingResistance: nil)
        return store
    }
    @MainActor func testClearAndDeletionPreserveValuesProgramAndUnrelatedTimer() throws {
        let store = makeStore()
        store.startWorkout(day: store.activeProgram!.days[0])
        store.updateSet(exerciseIndex: 0, setIndex: 0, weight: "7,5", reps: "9")
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        let id = store.activeWorkout!.exercises[0].sets[0].id
        store.update { data in
            var timer = REPRestTimer(exerciseName: "Squat", setNumber: 1, duration: 90, endAt: Date().addingTimeInterval(90).timeIntervalSince1970 * 1000)
            timer.sourceSetID = id; data.activeWorkout?.timer = timer
        }
        store.clearSet(exerciseIndex: 0, setIndex: 0)
        let cleared = store.activeWorkout!.exercises[0].sets[0]
        XCTAssertEqual(cleared.id, id); XCTAssertEqual(cleared.weight, "7.5"); XCTAssertEqual(cleared.reps, "9")
        XCTAssertEqual(cleared.status, .pending); XCTAssertNil(store.activeWorkout!.timer)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets.filter(\.isLogged).count, 0)
        var volume = REPVolume()
        for set in store.activeWorkout!.exercises[0].sets { volume.add(set, unit: "kg", displayUnit: "kg", weighted: true) }
        XCTAssertEqual(volume.sets, 0); XCTAssertEqual(volume.reps, 0); XCTAssertEqual(volume.load, 0)
        XCTAssertFalse(REPTraining.reachedUpper(store.activeWorkout!.exercises[0], planned: 2, target: "6–8"))
        let decoded = try REPBackupCodec.decode(store.backupData())
        XCTAssertEqual(decoded.activeWorkout?.exercises[0].sets[0].status, .pending)
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertTrue(store.activeWorkout!.exercises[0].sets[0].isLogged)
        store.update { data in
            var timer = REPRestTimer(exerciseName: "Squat", setNumber: 1, duration: 90, endAt: Date().addingTimeInterval(90).timeIntervalSince1970 * 1000)
            timer.sourceSetID = id; data.activeWorkout?.timer = timer
        }
        let timerEncoder = JSONEncoder(); timerEncoder.outputFormatting = [.sortedKeys]
        let timerBefore = try timerEncoder.encode(store.activeWorkout!.timer)
        store.removeSet(exerciseIndex: 0, setIndex: 1)
        XCTAssertEqual(store.activeWorkout!.exercises[0].targetSets, 1)
        XCTAssertEqual(try timerEncoder.encode(store.activeWorkout!.timer), timerBefore)
        XCTAssertEqual(store.activeProgram!.days[0].exercises[0].sets, 2)
        store.removeSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertNil(store.activeWorkout!.timer)
        XCTAssertTrue(store.activeWorkout!.exercises[0].sets.isEmpty)
        XCTAssertEqual(store.activeWorkout!.exercises[0].targetSets, 0)
        XCTAssertEqual(store.activeProgram!.days[0].exercises[0].sets, 2)
    }
    @MainActor func testLegacyTimerOwnershipSurvivesRenumberingAndWarmupRemoval() {
        let store = makeStore(); store.startWorkout(day: store.activeProgram!.days[0])
        let secondID = store.activeWorkout!.exercises[0].sets[1].id
        store.update { data in data.activeWorkout?.timer = REPRestTimer(exerciseName: "Squat", setNumber: 2, duration: 90, endAt: 123456789, paused: true, remainingMs: 90000) }
        store.removeSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertEqual(store.activeWorkout!.timer?.sourceSetID, secondID)
        XCTAssertEqual(store.activeWorkout!.timer?.remainingMs, 90000)
        store.removeSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertNil(store.activeWorkout!.timer)
        store.discardWorkout(); store.startWorkout(day: store.activeProgram!.days[0])
        store.update { data in
            data.activeWorkout?.exercises[0].sets.insert(REPSet(weight: "20", reps: "5", status: .completed, warmup: true), at: 1)
            data.activeWorkout?.timer = REPRestTimer(exerciseName: "Squat", setNumber: 1, duration: 90, endAt: 123456789, paused: true, remainingMs: 90000)
        }
        store.clearSet(exerciseIndex: 0, setIndex: 1)
        XCTAssertNotNil(store.activeWorkout!.timer)
        store.removeSet(exerciseIndex: 0, setIndex: 1)
        XCTAssertNotNil(store.activeWorkout!.timer)
        XCTAssertEqual(store.activeWorkout!.exercises[0].targetSets, 2)
        XCTAssertEqual(store.activeWorkout!.timer?.sourceSetID, store.activeWorkout!.exercises[0].sets[0].id)
    }
    @MainActor func testRapidAdjustmentsKeepExactValuesAndDoNotLogSets() {
        let store = makeStore(); store.startWorkout(day: store.activeProgram!.days[0])
        store.updateSet(exerciseIndex: 0, setIndex: 0, weight: "7,5", reps: "8")
        for _ in 0..<20 { store.adjustWeight(exerciseIndex: 0, setIndex: 0, direction: 1); store.adjustReps(exerciseIndex: 0, setIndex: 0, by: 1) }
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].weight, "57.5")
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].reps, "28")
        for _ in 0..<20 { store.adjustWeight(exerciseIndex: 0, setIndex: 0, direction: -1); store.adjustReps(exerciseIndex: 0, setIndex: 0, by: -1) }
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].weight, "7.5")
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].reps, "8")
        XCTAssertFalse(store.activeWorkout!.exercises[0].sets[0].isLogged); XCTAssertNil(store.activeWorkout!.timer)
    }
    @MainActor private func record(_ store: REPStore, reps: String = "8", weight: String = "50") {
        store.startWorkout(day: store.activeProgram!.days[0])
        store.update { data in
            for s in data.activeWorkout!.exercises[0].sets.indices {
                data.activeWorkout!.exercises[0].sets[s].weight = weight
                data.activeWorkout!.exercises[0].sets[s].reps = reps
                data.activeWorkout!.exercises[0].sets[s].status = .completed
            }
        }
        store.finishWorkout()
    }
    @MainActor func testRepeatedSetTapsCorrectRepsWithoutRestartingTimer() {
        let store = makeStore()
        store.startWorkout(day: store.activeProgram!.days[0])
        store.updateSet(exerciseIndex: 0, setIndex: 0, reps: "2")
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        store.update { $0.activeWorkout?.timer = REPRestTimer(exerciseName: "Squat", setNumber: 1, duration: 90, endAt: 123456789) }
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].reps, "1")
        XCTAssertEqual(store.activeWorkout?.timer?.endAt, 123456789)
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].reps, "0")
        XCTAssertTrue(store.activeWorkout!.exercises[0].sets[0].isLogged)
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertFalse(store.activeWorkout!.exercises[0].sets[0].isLogged)
    }
    @MainActor func testEmptyLatestSessionDoesNotErasePreviousWorkingWeights() {
        let store = makeStore(); record(store)
        store.startWorkout(day: store.activeProgram!.days[0])
        store.update { $0.activeWorkout?.exercises[0].sets = [REPSet(), REPSet()] }
        store.finishWorkout()
        store.startWorkout(day: store.activeProgram!.days[0])
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].weight, "50")
    }
    func testFailedSetsCountTheirActualRepsAndLoad() {
        let exercise = REPWorkoutExercise(exerciseId: "e", name: "Lift", targetSets: 2, targetReps: "8–12", sets: [REPSet(weight: "50", reps: "6", status: .failed), REPSet(weight: "50", reps: "0", status: .failed)])
        var volume = REPVolume()
        for set in exercise.sets { volume.add(set, unit: "kg", displayUnit: "kg", weighted: true) }
        XCTAssertEqual(volume.sets, 2); XCTAssertEqual(volume.reps, 6); XCTAssertEqual(volume.load, 300)
        let records = REPRecords(performances: [REPPerformance(workoutID: "w", date: .now, exercise: exercise, unit: "kg")], displayUnit: "kg")
        XCTAssertEqual(records.maximumWeight, 50); XCTAssertEqual(records.maximumReps, 6)
    }
    func testProgressionRequiresAllWorkingSetsAndIgnoresWarmups() {
        var exercise = REPWorkoutExercise(exerciseId: "e", name: "Lift", targetSets: 2, targetReps: "6–8", sets: [REPSet(weight: "50", reps: "8", status: .completed), REPSet(weight: "50", reps: "8", status: .completed), REPSet(weight: "20", reps: "3", warmup: true)])
        XCTAssertTrue(REPTraining.reachedUpper(exercise, planned: 2, target: "6–8"))
        exercise.sets[1].reps = "7"
        XCTAssertFalse(REPTraining.reachedUpper(exercise, planned: 2, target: "6–8"))
        exercise.sets[1].reps = "8"; exercise.sets[1].status = .pending
        XCTAssertFalse(REPTraining.reachedUpper(exercise, planned: 2, target: "6–8"))
        exercise.sets[1].status = .completed; exercise.sets[1].weight = "45"
        XCTAssertFalse(REPTraining.reachedUpper(exercise, planned: 2, target: "6–8"))
    }
    @MainActor func testPrefillAndOptInProgressionAndManualOverride() {
        let store = makeStore()
        record(store)
        store.startWorkout(day: store.activeProgram!.days[0])
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].weight, "50")
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].reps, "8")
        store.adjustReps(exerciseIndex: 0, setIndex: 0, by: 1)
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].reps, "9")
        store.discardWorkout()
        var options = store.backup.preferences.training; options.progression = true
        store.saveTrainingOptions(options)
        store.startWorkout(day: store.activeProgram!.days[0])
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].weight, "52.5")
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].status, .completed)
        store.setWorkingWeight(exerciseID: "lift", weight: 47.5)
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].weight, "52.5")
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[1].weight, "47.5")
    }
    @MainActor func testDeloadIsDisabledUntilEnabledAndDoesNotApplyWithoutConfirmation() {
        let store = makeStore()
        for _ in 0..<3 { record(store, reps: "4") }
        store.startWorkout(day: store.activeProgram!.days[0])
        XCTAssertNil(store.deloadWeight(for: store.activeWorkout!.exercises[0]))
        var options = store.backup.preferences.training; options.deload = true
        store.saveTrainingOptions(options)
        XCTAssertEqual(store.deloadWeight(for: store.activeWorkout!.exercises[0]), 45)
        XCTAssertEqual(store.activeWorkout?.exercises[0].sets[0].weight, "50")
        store.setWorkingWeight(exerciseID: "lift", weight: 45)
        XCTAssertNil(store.deloadWeight(for: store.activeWorkout!.exercises[0]))
        XCTAssertEqual(store.history[0].exercises[0].sets[0].weight, "50")
    }
    func testWarmupsAndRecordsExcludeWarmupSets() {
        let options = REPTrainingOptions()
        let sets = REPTraining.warmups(weight: 100, unit: "kg", options: options)
        XCTAssertEqual(sets.map(\.weight), ["40", "60", "80"])
        XCTAssertTrue(sets.allSatisfy(\.warmup))
        let exercise = REPWorkoutExercise(exerciseId: "e", name: "Lift", targetSets: 1, targetReps: "8", sets: [REPSet(weight: "1000", reps: "20", status: .completed, warmup: true), REPSet(weight: "50", reps: "6", status: .completed)])
        let records = REPRecords(performances: [REPPerformance(workoutID: "w", date: .now, exercise: exercise, unit: "kg")], displayUnit: "kg")
        XCTAssertEqual(records.maximumWeight, 50)
        XCTAssertEqual(records.maximumReps, 6)
        XCTAssertEqual(records.estimatedMax ?? 0, 60, accuracy: 0.001)
        XCTAssertEqual(records.repsByWeight[50], 6)
    }
    func testPlateCalculatorUsesFinitePairsAndHandlesNonGreedyCases() throws {
        let result = try XCTUnwrap(REPTraining.plates(target: 32, bar: 20, inventory: [REPPlate(weight: 4, pairs: 1), REPPlate(weight: 3, pairs: 2)]))
        XCTAssertEqual(result.actual, 32)
        XCTAssertEqual(result.perSide, [3, 3])
        let limited = try XCTUnwrap(REPTraining.plates(target: 100, bar: 20, inventory: [REPPlate(weight: 20, pairs: 1)]))
        XCTAssertEqual(limited.actual, 60)
        XCTAssertEqual(limited.remainder, 40)
        XCTAssertNil(REPTraining.plates(target: 10, bar: 20, inventory: []))
        let pounds = try XCTUnwrap(REPTraining.plates(target: 135, bar: 45, inventory: [REPPlate(weight: 45, pairs: 1)]))
        XCTAssertEqual(pounds.actual, 135)
    }
    @MainActor func testHistoryEditResumeFinishAndDiscardPreserveIdentity() throws {
        let store = makeStore(); record(store)
        var workout = store.history[0]
        let id = workout.id
        workout.exercises[0].sets[0].weight = "60"
        workout.exercises[0].sets.append(REPSet(weight: "60", reps: "5", status: .completed))
        workout.exercises[0].targetSets = 3
        XCTAssertTrue(store.saveCompletedWorkout(workout))
        XCTAssertEqual(REPRecords(performances: store.performances(for: "lift"), displayUnit: "kg").maximumWeight, 60)
        XCTAssertTrue(store.resumeWorkout(id))
        XCTAssertFalse(store.resumeWorkout(id))
        XCTAssertFalse(store.saveCompletedWorkout(workout))
        store.discardWorkout()
        XCTAssertEqual(store.history.count, 1)
        XCTAssertEqual(store.history[0].exercises[0].sets.count, 3)
        XCTAssertTrue(store.resumeWorkout(id))
        store.updateSet(exerciseIndex: 0, setIndex: 0, reps: "10")
        store.finishWorkout()
        XCTAssertEqual(store.history.count, 1)
        XCTAssertEqual(store.history[0].id, id)
        XCTAssertEqual(store.history[0].exercises[0].sets[0].reps, "10")
        XCTAssertNil(store.history[0].resumedAt)
        let restored = try REPBackupCodec.decode(store.backupData())
        XCTAssertEqual(restored.history.count, 1)
        XCTAssertEqual(restored.history[0].exercises[0].sets.count, 3)
        store.deleteWorkout(id)
        XCTAssertNil(REPRecords(performances: store.performances(for: "lift"), displayUnit: "kg").maximumWeight)
    }
    @MainActor func testUnitsPreserveHistoryAndConvertPrefill() throws {
        let store = makeStore(); record(store)
        store.setUnit("lb")
        XCTAssertEqual(store.history[0].weightUnit, "kg")
        store.startWorkout(day: store.activeProgram!.days[0])
        XCTAssertEqual(Double(store.activeWorkout!.exercises[0].sets[0].weight) ?? 0, 110.231, accuracy: 0.001)
        store.setUnit("kg")
        XCTAssertEqual(store.unit, "lb", "Unit changes must not reinterpret an active session")
        store.discardWorkout()
        XCTAssertTrue(store.resumeWorkout(store.history[0].id))
        XCTAssertEqual(store.activeWorkout?.weightUnit, "lb")
        XCTAssertEqual(Double(store.activeWorkout!.exercises[0].sets[0].weight) ?? 0, 110.231, accuracy: 0.001)
    }
    @MainActor func testVolumeRecalculatesAfterEditsAndExcludesWarmups() {
        let store = makeStore(); record(store)
        var workout = store.history[0]
        workout.exercises[0].muscle = "Legs"
        workout.exercises[0].sets.append(REPSet(weight: "200", reps: "10", status: .completed, warmup: true))
        XCTAssertTrue(store.saveCompletedWorkout(workout))
        var report = REPVolumeReport(workouts: store.history, unit: "kg", legacyUnit: "kg")
        XCTAssertEqual(report.weeks[0].volume.sets, 2)
        XCTAssertEqual(report.weeks[0].volume.reps, 16)
        XCTAssertEqual(report.weeks[0].volume.load, 800)
        XCTAssertEqual(report.muscles[0].name, "Legs")
        workout.exercises[0].sets.remove(at: 0)
        XCTAssertTrue(store.saveCompletedWorkout(workout))
        report = REPVolumeReport(workouts: store.history, unit: "kg", legacyUnit: "kg")
        XCTAssertEqual(report.weeks[0].volume.sets, 1)
        XCTAssertEqual(report.weeks[0].volume.load, 400)
    }
    func testNewSettingsDefaultAndBackupValidation() throws {
        let options = try JSONDecoder().decode(REPTrainingOptions.self, from: Data("{}".utf8))
        XCTAssertFalse(options.progression); XCTAssertFalse(options.deload)
        var backup = REPBackup.initial
        backup.preferences.training.deload = true
        backup.preferences.training.reductionPercent = 15
        let roundtrip = try REPBackupCodec.decode(REPBackupCodec.encode(backup))
        XCTAssertTrue(roundtrip.preferences.training.deload)
        XCTAssertEqual(roundtrip.preferences.training.reductionPercent, 15)
        backup.preferences.training.failureThreshold = 0
        XCTAssertThrowsError(try backup.validated())
    }
}
