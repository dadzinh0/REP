import XCTest
@testable import REP

final class REPTests: XCTestCase {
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
