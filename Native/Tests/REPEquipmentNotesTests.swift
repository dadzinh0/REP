import XCTest
@testable import REP

final class REPEquipmentNotesTests: XCTestCase {
    @MainActor private func store() -> REPStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let store = REPStore(storageURL: folder.appendingPathComponent("data.json"))
        store.addProgram(name: "Plan", days: [REPDay(name: "A", exercises: [REPExercise(id: "lift", name: "Barbell Bench Press", rest: 0)])])
        return store
    }
    func testConservativeInferenceAndManualOverride() {
        let cases: [(String, REPEquipment)] = [("Barbell Bench Press", .barbell), ("Bench Press", .barbell), ("DB Incline Press", .dumbbell), ("Dumbbell Row", .dumbbell), ("Smith Squat", .smithMachine), ("Plate-loaded Chest Press", .plateLoadedMachine), ("Selectorized Row", .selectorizedMachine), ("Cable Fly", .cable), ("Lat Pulldown", .cable), ("Pull-ups", .bodyweight), ("Machine Press", .other), ("Leg Press", .other), ("Unrecognized lift", .other)]
        for (name, expected) in cases { XCTAssertEqual(REPEquipment.infer(name: name), expected, name) }
        let corrected = REPExercise(name: "Bench Press", equipment: .selectorizedMachine)
        XCTAssertEqual(corrected.resolvedEquipment, .selectorizedMachine)
        XCTAssertEqual(REPEquipment.allCases.filter(\.usesPlates), [.ezBar, .barbell, .smithMachine, .plateLoadedMachine])
    }
    @MainActor func testEquipmentPersistsAcrossReopeningAndConfirmedMigration() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("data.json")
        let store = REPStore(storageURL: url)
        store.addProgram(name: "Plan", days: [REPDay(name: "A", exercises: [REPExercise(id: "c", name: "Overhead Triceps Extension"), REPExercise(id: "manual", name: "Hammer Curl", equipment: .cable)])])
        store.flushPendingSave()
        let reopened = REPStore(storageURL: url)
        XCTAssertEqual(reopened.definition(for: "c")?.equipment, .cable)
        XCTAssertEqual(reopened.definition(for: "manual")?.equipment, .cable)
        reopened.saveAvailableWeights(exerciseID: "c", weights: [5, 7.5, 10])
        reopened.saveEquipment(exerciseID: "c", equipment: .fixedBarbell, startingResistance: nil)
        reopened.setIncrement(exerciseID: "c", increment: 1.25)
        reopened.flushPendingSave()
        let again = REPStore(storageURL: url)
        XCTAssertEqual(again.definition(for: "c")?.equipment, .fixedBarbell)
        XCTAssertEqual(again.definition(for: "c")?.increment, 1.25)
        XCTAssertEqual(again.definition(for: "c")?.availableWeights, [5, 7.5, 10])
    }
    func testNewEquipmentDefaultsAndDiscreteBackup() throws {
        XCTAssertEqual(REPEquipment.infer(name: "EZ-Bar Curl"), .ezBar)
        XCTAssertEqual(REPEquipment.infer(name: "Fixed barbell curl"), .fixedBarbell)
        XCTAssertFalse(REPEquipment.weightedBodyweight.usesPlates)
        XCTAssertFalse(REPEquipment.fixedBarbell.usesPlates)
        XCTAssertEqual(REPEquipment.dumbbell.defaultIncrement, 2)
        XCTAssertEqual(REPEquipment.selectorizedMachine.defaultIncrement, 5)
        XCTAssertEqual(REPEquipment.bodyweight.defaultIncrement, 0)
        var exercise = REPExercise(id: "e", name: "Curl", equipment: .fixedBarbell)
        exercise.availableWeights = [5, 7.5, 10]
        let decoded = try JSONDecoder().decode(REPExercise.self, from: JSONEncoder().encode(exercise))
        XCTAssertEqual(decoded.availableWeights, [5, 7.5, 10])
        XCTAssertEqual(decoded.id, "e")
    }
    @MainActor func testRapidWeightAdjustmentPreservesTimerAndCompletedSets() throws {
        let store = self.store()
        store.saveEquipment(exerciseID: "lift", equipment: .dumbbell, startingResistance: nil)
        store.startWorkout(day: store.activeProgram!.days[0])
        store.saveAvailableWeights(exerciseID: "lift", weights: [5, 7.5, 10])
        store.updateSet(exerciseIndex: 0, setIndex: 0, weight: "5")
        let before = try JSONEncoder().encode(store.activeWorkout!.timer)
        store.adjustWeight(exerciseIndex: 0, setIndex: 0, direction: 1)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].weight, "7.5")
        store.adjustWeight(exerciseIndex: 0, setIndex: 0, direction: 1)
        store.adjustWeight(exerciseIndex: 0, setIndex: 0, direction: 1)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].weight, "10")
        store.adjustWeight(exerciseIndex: 0, setIndex: 0, direction: -1)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].weight, "7.5")
        XCTAssertEqual(try JSONEncoder().encode(store.activeWorkout!.timer), before)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].status, .pending)
        store.update { $0.activeWorkout?.exercises[0].sets[0].status = .completed }
        let completed = store.activeWorkout!.exercises[0].sets[0]
        store.setWorkingWeight(exerciseID: "lift", weight: 10)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].id, completed.id)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[0].weight, completed.weight)
        XCTAssertEqual(store.activeWorkout!.exercises[0].sets[1].weight, "10")
        let restored = try REPBackupCodec.decode(store.backupData())
        XCTAssertEqual(restored.programs.flatMap(\.days).flatMap(\.exercises).first { $0.id == "lift" }?.availableWeights, [5, 7.5, 10])
    }
    func testZeroAndCustomStartingResistance() throws {
        XCTAssertEqual(REPEquipment.barbell.startingResistance(override: nil, barWeight: 20), 20)
        XCTAssertEqual(REPEquipment.smithMachine.startingResistance(override: nil, barWeight: 20), 0)
        XCTAssertEqual(REPEquipment.smithMachine.startingResistance(override: 10, barWeight: 20), 10)
        let inventory = [REPPlate(weight: 20, pairs: 2), REPPlate(weight: 10, pairs: 2)]
        XCTAssertEqual(try XCTUnwrap(REPTraining.plates(target: 50, bar: 10, inventory: inventory)).perSide, [20])
        XCTAssertEqual(try XCTUnwrap(REPTraining.plates(target: 40, bar: 0, inventory: inventory)).actual, 40)
        XCTAssertNil(REPTraining.plates(target: 5, bar: 10, inventory: inventory))
    }
    func testOldBackupsInferWithoutOverwritingSessionNotes() throws {
        let source = #"{"version":1,"programs":[{"id":"p","name":"Plan","days":[{"id":"d","name":"A","exercises":[{"id":"e","name":"Dumbbell Press","sets":3,"reps":"8–12"}]}]}],"activeProgramId":"p","preferences":{},"history":[{"id":"w","startedAt":1700000000000,"exercises":[{"exerciseId":"e","name":"Dumbbell Press","targetSets":3,"targetReps":"8–12","notes":"Old session note","sets":[]}]}]}"#
        let decoded = try REPBackupCodec.decode(Data(source.utf8))
        let exercise = decoded.programs[0].days[0].exercises[0]
        XCTAssertEqual(exercise.resolvedEquipment, .dumbbell)
        XCTAssertEqual(exercise.instructions, "")
        XCTAssertNil(exercise.startingResistance)
        XCTAssertEqual(decoded.history[0].exercises[0].notes, "Old session note")
        XCTAssertEqual(decoded.history[0].exercises[0].resolvedEquipment, .dumbbell)
    }
    @MainActor func testNotesAndEquipmentSurviveFutureWorkoutsAndBackupRestore() throws {
        let store = self.store()
        let notes = "Seat 5\nGrip: neutral\nBench 30° — contrôle"
        store.saveInstructions(exerciseID: "lift", text: notes)
        store.saveEquipment(exerciseID: "lift", equipment: .smithMachine, startingResistance: 10)
        store.startWorkout(day: store.activeProgram!.days[0])
        XCTAssertEqual(store.activeWorkout?.exercises[0].instructions, notes)
        XCTAssertEqual(store.activeWorkout?.exercises[0].equipment, .smithMachine)
        store.update { $0.activeWorkout?.exercises[0].notes = "Session-only note" }
        store.saveInstructions(exerciseID: "lift", text: notes + "\nSlow eccentric")
        XCTAssertEqual(store.activeWorkout?.exercises[0].notes, "Session-only note")
        store.finishWorkout()
        let historyID = store.history[0].id
        store.startWorkout(day: store.activeProgram!.days[0])
        XCTAssertTrue(store.activeWorkout!.exercises[0].instructions.hasSuffix("Slow eccentric"))
        let backup = try REPBackupCodec.decode(store.backupData())
        let restored = self.store(); restored.restore(backup)
        XCTAssertEqual(restored.activeWorkout?.exercises[0].startingResistance, 10)
        XCTAssertEqual(restored.activeProgram?.days[0].exercises[0].instructions, notes + "\nSlow eccentric")
        XCTAssertEqual(restored.history[0].id, historyID)
        XCTAssertEqual(restored.history[0].exercises[0].notes, "Session-only note")
        restored.saveInstructions(exerciseID: "lift", text: "")
        XCTAssertEqual(restored.activeWorkout?.exercises[0].instructions, "")
        XCTAssertEqual(restored.history[0].exercises[0].instructions, notes + "\nSlow eccentric")
    }
    @MainActor func testProgramEditsUpdateActiveMetadataAndUnitsConvertResistanceOnly() throws {
        let store = self.store(); store.startWorkout(day: store.activeProgram!.days[0])
        var exercise = store.activeProgram!.days[0].exercises[0]
        exercise.equipment = .plateLoadedMachine; exercise.startingResistance = 10; exercise.instructions = "Seat 5"
        store.saveExercise(exercise, programID: store.activeProgram!.id, dayID: store.activeProgram!.days[0].id)
        XCTAssertEqual(store.activeWorkout?.exercises[0].equipment, .plateLoadedMachine)
        XCTAssertEqual(store.activeWorkout?.exercises[0].instructions, "Seat 5")
        XCTAssertEqual(store.activeWorkout?.exercises[0].targetReps, "8–12")
        store.finishWorkout(); store.setUnit("lb")
        XCTAssertEqual(store.activeProgram!.days[0].exercises[0].startingResistance ?? 0, 22.046226218, accuracy: 0.001)
        XCTAssertEqual(store.activeProgram!.days[0].exercises[0].instructions, "Seat 5")
        XCTAssertTrue(store.resumeWorkout(store.history[0].id))
        XCTAssertEqual(store.activeWorkout!.exercises[0].startingResistance ?? 0, 22.046226218, accuracy: 0.001)
    }
    @MainActor func testNonPlateEquipmentDoesNotChangeWarmupOrProgressionRules() {
        let store = self.store(); store.saveEquipment(exerciseID: "lift", equipment: .dumbbell, startingResistance: nil)
        store.startWorkout(day: store.activeProgram!.days[0])
        store.update { data in for index in data.activeWorkout!.exercises[0].sets.indices { data.activeWorkout!.exercises[0].sets[index] = REPSet(weight: "20", reps: "12", status: .completed) } }
        let exercise = store.activeWorkout!.exercises[0]
        XCTAssertFalse(store.equipment(for: exercise).usesPlates)
        XCTAssertTrue(REPTraining.reachedUpper(exercise, planned: 3, target: "8–12"))
        XCTAssertFalse(REPTraining.warmups(weight: 20, unit: "kg", options: store.backup.preferences.training).isEmpty)
    }
}
