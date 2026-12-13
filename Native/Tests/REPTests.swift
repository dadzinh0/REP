import XCTest
import SwiftUI
@testable import REP

final class REPTests: XCTestCase {
    func testLocaleIndependentDecimalParsingAndSafeIncompleteInput() {
        XCTAssertEqual(REPNumber.parse("7,5"), 7.5)
        XCTAssertEqual(REPNumber.normalized("7,5"), "7.5")
        XCTAssertEqual(REPNumber.parse("7.5"), 7.5)
        for incomplete in ["", "7,", "7.", "-", ".", ","] {
            if incomplete.isEmpty { XCTAssertNil(REPNumber.parse(incomplete)) }
            else { XCTAssertTrue(REPNumber.normalized(incomplete) == incomplete) }
        }
        var backup = REPBackup.initial
        backup.history = [REPWorkout(startedAt: 1, exercises: [REPWorkoutExercise(exerciseId: "e", name: "Lift", targetSets: 1, targetReps: "8–12", sets: [REPSet(weight: "7,", reps: "8", status: .completed)])])]
        XCTAssertNoThrow(try backup.validated(), "An in-progress decimal must not lock out the entire save")
    }

    @MainActor func testCommaDecimalSaveRecoversWithoutChangingIdentityOrHistory() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("rep.data.v1.json")
        let workout = REPWorkout(id: "history-id", startedAt: 1, programId: "p", programName: "Plan", dayId: "d", dayName: "Day", exercises: [REPWorkoutExercise(exerciseId: "ex-id", name: "Overhead Triceps Extension", targetSets: 1, targetReps: "8–12", sets: [REPSet(id: "set-id", weight: "7,5", reps: "10", status: .completed)])], completedAt: 2)
        let backup = REPBackup(programs: [REPProgram(id: "p", name: "Plan", days: [REPDay(id: "d", name: "Day", exercises: [REPExercise(id: "ex-id", name: "Overhead Triceps Extension")])])], activeProgramId: "p", history: [workout], preferences: REPPreferences())
        let original = try REPBackupCodec.encode(backup); try original.write(to: url)
        let loaded = REPStore(storageURL: url)
        XCTAssertNil(loaded.recoveryDiagnostic)
        XCTAssertEqual(loaded.history.first?.id, "history-id")
        XCTAssertEqual(loaded.history.first?.exercises.first?.exerciseId, "ex-id")
        XCTAssertEqual(loaded.history.first?.exercises.first?.sets.first?.id, "set-id")
        XCTAssertEqual(REPNumber.parse(loaded.history.first!.exercises[0].sets[0].weight), 7.5)
        let migrated = try REPBackupCodec.decode(Data(contentsOf: url))
        XCTAssertEqual(migrated.history[0].exercises[0].sets[0].weight, "7.5")
        XCTAssertEqual(migrated.preferences.weightUnit, backup.preferences.weightUnit)
    }
    @MainActor
    func testRecoveryPreservesAndExportsMalformedOriginalBytes() throws {
        for raw in [Data("{not-json".utf8), Data(#"{"version":1,"programs":[],"activeProgramId":"x","preferences":{},"history":[]}"#.utf8)] {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let url = folder.appendingPathComponent("rep.data.v1.json")
            try raw.write(to: url)
            let store = REPStore(storageURL: url)
            XCTAssertEqual(store.recoveryData, raw)
            XCTAssertNotNil(store.recoveryDiagnostic)
            let exported = RawJSONDocument(data: try XCTUnwrap(store.recoveryData))
            XCTAssertEqual(exported.data, raw, "The recovery document must export the exact source bytes")
            XCTAssertEqual(try Data(contentsOf: url), raw, "Recovery must not alter the source save")
        }
    }

    @MainActor func testRecoveryDiagnosticIdentifiesCommaDecimalField() throws {
        let raw = #"{"version":1,"programs":[{"id":"p","name":"P","days":[]}],"activeProgramId":"p","preferences":{},"history":[{"id":"w","startedAt":1,"programId":"p","programName":"P","dayId":"d","dayName":"D","exercises":[{"exerciseId":"e","name":"Row","targetSets":1,"targetReps":"8–12","rest":90,"increment":2.5,"sets":[{"weight":"52,5","reps":"8","status":"completed"}]}]}]}"#
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("rep.data.v1.json")
        let bytes = Data(raw.utf8); try bytes.write(to: url)
        let store = REPStore(storageURL: url)
        XCTAssertTrue(try XCTUnwrap(store.recoveryDiagnostic).contains("history[0].exercises[0].sets[0].weight"))
        XCTAssertTrue(try XCTUnwrap(store.recoveryDiagnostic).contains("52,5"))
        XCTAssertEqual(store.recoveryData, bytes)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }
    func testCountdownScheduleStopsAndHonorsLowPower() {
        let start = Date(timeIntervalSince1970: 1000)
        let end = start.addingTimeInterval(5)
        XCTAssertEqual(REPRestSchedule(end: end, running: false, lowPower: false).entries(from: start, mode: .normal), [start])
        XCTAssertEqual(REPRestSchedule(end: start, running: true, lowPower: false).entries(from: start, mode: .normal), [start])
        let normal = REPRestSchedule(end: end, running: true, lowPower: false).entries(from: start, mode: .normal)
        let low = REPRestSchedule(end: end, running: true, lowPower: true).entries(from: start, mode: .normal)
        XCTAssertEqual(normal.last, end)
        XCTAssertEqual(low.last, end)
        XCTAssertLessThan(low.count, normal.count)
        XCTAssertTrue(normal.allSatisfy { $0 <= end })
    }

    @MainActor
    func testTextWritesDebounceAndCriticalActionsFlush() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = folder.appendingPathComponent("data.json")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = REPStore(storageURL: url)
        store.addProgram(name: "Test", days: [REPDay(name: "A", exercises: [REPExercise(name: "Squat", rest: 0)])])
        store.startWorkout(day: try XCTUnwrap(store.activeProgram?.days.first))
        let before = try Data(contentsOf: url)
        store.updateSet(exerciseIndex: 0, setIndex: 0, weight: "50", reps: "5")
        XCTAssertEqual(try Data(contentsOf: url), before)
        store.toggleSet(exerciseIndex: 0, setIndex: 0)
        var saved = try REPBackupCodec.decode(Data(contentsOf: url))
        XCTAssertEqual(saved.activeWorkout?.exercises[0].sets[0].reps, "5")
        XCTAssertEqual(saved.activeWorkout?.exercises[0].sets[0].status, .completed)
        store.updateSet(exerciseIndex: 0, setIndex: 0, weight: "55")
        store.flushPendingSave()
        saved = try REPBackupCodec.decode(Data(contentsOf: url))
        XCTAssertEqual(saved.activeWorkout?.exercises[0].sets[0].weight, "55")
        store.finishWorkout()
        XCTAssertEqual(REPStore(storageURL: url).history.count, 1)
    }

    func testCompletionRequiresEnteredReps() {
        XCTAssertFalse(REPSet(reps: "").canComplete)
        XCTAssertFalse(REPSet(reps: "  ").canComplete)
        XCTAssertTrue(REPSet(reps: "6").canComplete)
    }

    func testAppHasNativeLaunchScreen() {
        XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen"))
    }
    func testImportsAndReexportsPWAData() throws {
        let source = #"""
        {
          "version":1,
          "programs":[{"id":"program-v3","name":"Strength","days":[{"id":"push","name":"PUSH","exercises":[{"id":"bench","name":"Bench Press","sets":3,"reps":"4–6","muscle":"Chest","rest":180,"kind":"compound","increment":2.5}]}]}],
          "activeProgramId":"program-v3",
          "activeWorkout":null,
          "history":[{"id":"workout-1","startedAt":1700000000000,"programId":"program-v3","programName":"Strength","dayId":"push","dayName":"PUSH","returnMode":false,"exercises":[{"exerciseId":"bench","name":"Bench Press","muscle":"Chest","targetSets":3,"targetReps":"4–6","rest":180,"increment":2.5,"skipped":false,"notes":"","rirEnabled":false,"sets":[{"id":"set-1","weight":"40","reps":"6","status":"completed","warmup":false}]}],"notes":"","timer":null,"completedAt":1700001800000,"durationMs":1800000}],
          "preferences":{"theme":"dark","restCompound":150,"restIsolation":90,"weightUnit":"kg","sessionsPerWeek":4,"returnEnabled":false,"returnWeek":1,"returnExercises":[],"exerciseSettings":{}}
        }
        """#
        let imported = try REPBackupCodec.decode(Data(source.utf8))
        XCTAssertEqual(imported.programs.first?.days.first?.exercises.first?.id, "bench")
        XCTAssertEqual(imported.history.first?.exercises.first?.sets.first?.weight, "40")
        XCTAssertEqual(imported.preferences.theme, "dark")

        let exported = try REPBackupCodec.encode(imported)
        let restored = try REPBackupCodec.decode(exported)
        XCTAssertEqual(restored.activeProgramId, "program-v3")
        XCTAssertEqual(restored.history.first?.exercises.first?.sets.first?.reps, "6")
    }

    func testAcceptsOptionalFieldsAndNumericSetValuesFromOlderPwaBackups() throws {
        let source = #"""
        {"version":1,"programs":[{"id":"p","name":"Plan","days":[{"id":"d","name":"Day","exercises":[{"id":"e","name":"Lift","sets":3,"reps":"8–12"}]}]}],"activeProgramId":"p","history":[{"id":"w","startedAt":1700000000000,"exercises":[{"exerciseId":"e","name":"Lift","targetSets":3,"targetReps":"8–12","sets":[{"status":"completed","weight":40,"reps":8}]}]}],"preferences":{}}
        """#
        let imported = try REPBackupCodec.decode(Data(source.utf8))
        XCTAssertEqual(imported.programs[0].days[0].exercises[0].muscle, "Other")
        XCTAssertEqual(imported.history[0].exercises[0].sets[0].weight, "40.0")
        XCTAssertEqual(imported.history[0].exercises[0].sets[0].reps, "8")
        XCTAssertEqual(imported.preferences.weightUnit, "kg")
    }

    func testPlainTextImportCreatesNamedDaysAndExerciseTargets() throws {
        let text = """
        Program: Upper Lower
        Day: Upper
        Bench Press | 3 x 6–8 | 150
        Row | 4 x 8-12 | 120s
        Day: Lower
        Squat | 3 × 5 | 180 sec
        """
        let program = try REPProgramTextParser.parse(text)
        XCTAssertEqual(program.name, "Upper Lower")
        XCTAssertEqual(program.days.map(\.name), ["Upper", "Lower"])
        let exercises = program.days[0].exercises
        XCTAssertEqual(exercises[0].name, "Bench Press")
        XCTAssertEqual(exercises[0].sets, 3)
        XCTAssertEqual(exercises[0].reps, "6–8")
        XCTAssertEqual(exercises[0].rest, 150)
        XCTAssertEqual(exercises[1].reps, "8–12")
        XCTAssertEqual(exercises[1].rest, 120)
    }

    func testPlainTextImportRejectsInputWithoutExercises() {
        XCTAssertThrowsError(try REPProgramTextParser.parse("Program: Empty\nDay: A"))
    }
}
