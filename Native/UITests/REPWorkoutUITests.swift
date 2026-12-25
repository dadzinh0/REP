import XCTest

final class REPWorkoutUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
    }
    private func launch(_ scenario: String = "ready", keep: Bool = false, theme: String = "system") {
        app = XCUIApplication()
        app.launchArguments = ["-rep-ui-testing"]
        app.launchEnvironment["REP_UI_SCENARIO"] = scenario
        app.launchEnvironment["REP_UI_THEME"] = theme
        if keep { app.launchEnvironment["REP_UI_KEEP"] = "1" }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Workout"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Appearance"].waitForExistence(timeout: 5))
        addUIInterruptionMonitor(withDescription: "Notification permission") { alert in
            if alert.buttons["Allow"].exists { alert.buttons["Allow"].tap(); return true }
            return false
        }
    }
    private func allowNotifications() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
    }
    private func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<6 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable, "Missing or unreachable control: \(element)", file: file, line: line)
    }
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func start() {
        app.buttons["workout.start.upper"].tap()
        XCTAssertTrue(app.buttons["set.log.bench.0"].waitForExistence(timeout: 5))
    }
    func testV24VisualEvidenceAndNativeTabContinuity() {
        for theme in ["dark", "light"] {
            launch("multi", theme: theme)
            screenshot("v24-workout-" + theme)
            start()
            screenshot("v24-active-" + theme)
            reveal(app.buttons["set.log.row.0"])
            screenshot("v24-active-multiple-exercises-" + theme)
            for _ in 0..<6 {
                if app.buttons["set.plus.bench.0"].isHittable { break }
                app.swipeDown()
            }
            for identifier in ["set.weightMinus.bench.0", "set.weightPlus.bench.0", "set.minus.bench.0", "set.plus.bench.0", "set.log.bench.0"] {
                let button = app.buttons[identifier]
                XCTAssertGreaterThanOrEqual(button.frame.width, 44)
                XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            }
            let plus = app.buttons["set.plus.bench.0"]
            for _ in 0..<10 { plus.tap() }
            XCTAssertEqual(app.textFields["set.reps.bench.0"].value as? String, "20")
            app.buttons["set.log.bench.0"].tap(); allowNotifications()
            let before = app.staticTexts["timer.countdown"].label
            app.tabBars.buttons["Program"].tap()
            screenshot("v24-program-" + theme)
            app.tabBars.buttons["History"].tap()
            screenshot("v24-history-" + theme)
            app.tabBars.buttons["Workout"].tap()
            logged(0, 20)
            XCTAssertEqual(app.tabBars.buttons.count, 3)
            XCTAssertTrue(app.staticTexts["timer.countdown"].exists)
            XCTAssertNotEqual(app.staticTexts["timer.countdown"].label, before)
            app.terminate()
        }
    }
    func testV24SuggestionsAndEquipmentEvidence() {
        for scenario in ["smart", "returning"] {
            launch(scenario, theme: "dark"); start()
            let suggestion = app.staticTexts["exercise.recommendation.bench"]
            XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
            screenshot("v24-" + scenario + "-recommendation")
            app.buttons["exercise.applySuggestion.bench"].tap()
            XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, scenario == "smart" ? "52.5" : "42.5")
            XCTAssertFalse(suggestion.exists)
            app.terminate()
        }
        launch(theme: "dark"); start()
        app.buttons["exercise.tools.bench"].tap()
        let custom = app.switches["equipment.customResistance"]
        reveal(custom); custom.tap()
        for bar in [17, 20] {
            let preset = app.buttons["equipment.bar\(bar)"]
            reveal(preset); preset.tap()
            XCTAssertEqual(app.textFields["equipment.resistance"].value as? String, String(bar))
            screenshot("v24-equipment-\(bar)kg")
        }
        let save = app.buttons["equipment.save"]; reveal(save); save.tap()
        app.buttons["tools.done"].tap()
    }
    private func finish() {
        let finish = app.buttons["workout.finish"]
        if !finish.isHittable { app.swipeDown() }
        finish.tap()
        app.buttons["workout.confirmFinish"].firstMatch.tap()
        XCTAssertTrue(app.buttons["workout.start.upper"].waitForExistence(timeout: 5))
    }
    private func replace(_ field: XCUIElement, with text: String) {
        reveal(field)
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        // The keyboard can scroll a Form after the first tap. Select the number
        // at its settled position instead of assuming the caret is at its end
        // (a trailing single zero otherwise survives backward deletion).
        field.doubleTap()
        let selectAll = app.menuItems["Select All"].firstMatch
        let selectAllButton = app.buttons["Select All"].firstMatch
        if selectAll.exists { selectAll.tap() }
        else if selectAllButton.exists { selectAllButton.tap() }
        let count = (field.value as? String)?.count ?? 0
        // Send through the active keyboard without refocusing the field between
        // deletion and insertion as the Form updates its layout.
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count + 2) + text)
        XCTAssertEqual(field.value as? String, text)

    }
    private func logged(_ index: Int, _ reps: Int) {
        let button = app.buttons["set.log.bench.\(index)"]
        XCTAssertEqual(button.value as? String, "Logged \(reps)")
    }

    func testNavigationMenuWorksAfterActiveWorkoutRelaunch() {
        launch(); start(); app.terminate(); launch(keep: true)
        // Menu's nested accessibility button may report isHittable=false;
        // use a real touch and verify the resulting native menu.
        app.buttons["Appearance"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["System"].waitForExistence(timeout: 3))
        app.buttons["System"].tap()
        XCTAssertTrue(app.buttons["workout.finish"].exists)
    }
    private func menuAction(_ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 3)); button.tap()
    }
    func testActualContextMenuClearsAndRelogsWithoutLosingValues() {
        launch(); start()
        app.buttons["set.log.bench.0"].tap(); allowNotifications()
        logged(0, 10)
        app.textFields["set.weight.bench.0"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.buttons["set.log.bench.0"].press(forDuration: 1.1)
        menuAction("Clear set")
        XCTAssertEqual(app.buttons["set.log.bench.0"].value as? String, "Not logged")
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "50")
        XCTAssertEqual(app.textFields["set.reps.bench.0"].value as? String, "10")
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "0 of 3 sets")
        XCTAssertFalse(app.buttons["timer.pause"].exists)
        app.terminate(); launch(keep: true)
        XCTAssertEqual(app.buttons["set.log.bench.0"].value as? String, "Not logged")
        app.buttons["set.log.bench.0"].tap(); logged(0, 10)
        XCTAssertTrue(app.buttons["timer.pause"].exists)
        app.buttons["set.log.bench.1"].tap()
        app.buttons["timer.pause"].tap()
        let countdown = app.staticTexts["timer.countdown"].label
        app.buttons["set.log.bench.0"].press(forDuration: 1.1); menuAction("Clear set")
        XCTAssertEqual(app.staticTexts["timer.countdown"].label, countdown)
        XCTAssertEqual(app.staticTexts["timer.state"].label, "Paused")
        screenshot("v231-clear-context-menu")
    }
    func testActualSwipeAndContextDeletionProtectLoggedSets() {
        launch(); start()
        let add = app.buttons["set.add.bench"]; reveal(add); add.tap()
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "0 of 4 sets")
        let last = app.buttons["set.log.bench.3"]; reveal(last)
        last.press(forDuration: 1.1); menuAction("Delete set")
        XCTAssertFalse(app.buttons["set.log.bench.3"].exists)
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "0 of 3 sets")
        let row = app.cells.containing(.button, identifier: "set.log.bench.2").firstMatch
        let from = row.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        menuAction("Delete")
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "0 of 2 sets")
        app.buttons["set.log.bench.0"].tap(); allowNotifications()
        let loggedRow = app.cells.containing(.button, identifier: "set.log.bench.0").firstMatch
        loggedRow.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).press(forDuration: 0.05, thenDragTo: loggedRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        menuAction("Delete")
        XCTAssertTrue(app.alerts.buttons["Delete logged set"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap(); logged(0, 10)
        XCTAssertTrue(app.buttons["timer.pause"].exists)
        app.buttons["set.log.bench.0"].press(forDuration: 1.1); menuAction("Delete set")
        app.alerts.buttons["Delete logged set"].firstMatch.tap()
        let deleted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "0 of 1 sets"), object: app.staticTexts["workout.progress"])
        XCTAssertEqual(XCTWaiter.wait(for: [deleted], timeout: 5), .completed)
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "0 of 1 sets")
        XCTAssertFalse(app.buttons["timer.pause"].exists)
        app.terminate(); launch(keep: true)
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "0 of 1 sets")
        XCTAssertFalse(app.buttons["set.log.bench.1"].exists)
        // Deleting an older set must retain the newer set and its timer.
        app.buttons["set.log.bench.0"].tap(); allowNotifications()
        let addAgain = app.buttons["set.add.bench"]; reveal(addAgain); addAgain.tap()
        let second = app.buttons["set.log.bench.1"]; reveal(second); second.tap()
        logged(1, 10)
        app.buttons["set.log.bench.0"].press(forDuration: 1.1); menuAction("Delete set")
        app.alerts.buttons["Delete logged set"].firstMatch.tap()
        let retained = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "1 of 1 sets"), object: app.staticTexts["workout.progress"])
        XCTAssertEqual(XCTWaiter.wait(for: [retained], timeout: 5), .completed)
        logged(0, 8)
        XCTAssertTrue(app.buttons["timer.pause"].exists)
        app.terminate(); launch(keep: true)
        logged(0, 8)
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "1 of 1 sets")
        XCTAssertTrue(app.buttons["timer.pause"].exists)
        screenshot("v231-delete-set")
    }
    func testAdjustmentTouchTargetsAndRapidEdgeTaps() {
        launch(); start()
        let identifiers = ["set.weightMinus.bench.0", "set.weightPlus.bench.0", "set.minus.bench.0", "set.plus.bench.0"]
        for id in identifiers {
            let control = app.buttons[id]
            XCTAssertGreaterThanOrEqual(control.frame.width, 44)
            XCTAssertGreaterThanOrEqual(control.frame.height, 44)
            XCTAssertTrue(control.isHittable)
        }
        let weightPlus = app.buttons["set.weightPlus.bench.0"]
        let frameBefore = weightPlus.frame
        weightPlus.tap(withNumberOfTaps: 4, numberOfTouches: 1)
        XCTAssertEqual(weightPlus.frame, frameBefore, "A dismissed hint must not move active touch targets")
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "60")
        let repsPlus = app.buttons["set.plus.bench.0"]
        for _ in 0..<4 { repsPlus.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap() }
        XCTAssertEqual(app.textFields["set.reps.bench.0"].value as? String, "14")
        for _ in 0..<4 { app.buttons["set.minus.bench.0"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.9)).tap() }
        XCTAssertEqual(app.textFields["set.reps.bench.0"].value as? String, "10")
        XCTAssertEqual(app.buttons["set.log.bench.0"].value as? String, "Not logged")
        XCTAssertEqual(app.keyboards.count, 0)
        app.terminate(); launch(keep: true)
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "60")
        screenshot("v231-touch-targets")
    }
    func testQuickWeightControlsPreserveLoggingTimerAndRelaunch() {
        launch(); start()
        let weight = app.textFields["set.weight.bench.0"]
        let initial = weight.value as! String
        for _ in 0..<4 { app.buttons["set.weightPlus.bench.0"].tap() }
        for _ in 0..<4 { app.buttons["set.weightMinus.bench.0"].tap() }
        XCTAssertEqual(weight.value as? String, initial)
        XCTAssertEqual(app.keyboards.count, 0)
        XCTAssertFalse(app.buttons["timer.pause"].exists)
        app.buttons["set.log.bench.0"].tap(); allowNotifications()
        app.buttons["timer.pause"].tap()
        let paused = app.staticTexts["timer.countdown"].label
        app.buttons["set.weightPlus.bench.1"].tap()
        let changed = app.textFields["set.weight.bench.1"].value as! String
        XCTAssertEqual(app.staticTexts["timer.countdown"].label, paused)
        logged(0, 10)
        app.terminate(); launch(keep: true)
        XCTAssertEqual(app.textFields["set.weight.bench.1"].value as? String, changed)
        XCTAssertEqual(app.staticTexts["timer.countdown"].label, paused)
        screenshot("v23-quick-weights")
    }
    func testOneTapLoggingKeyboardTimerAndRelaunch() {
        launch(); start()
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "50")
        XCTAssertEqual(app.textFields["set.reps.bench.0"].value as? String, "10")
        app.buttons["set.log.bench.0"].tap(); allowNotifications()
        logged(0, 10)
        XCTAssertEqual(app.keyboards.count, 0)
        XCTAssertTrue(app.buttons["timer.pause"].exists)
        let deadlineBefore = app.staticTexts["timer.countdown"].label
        app.buttons["set.log.bench.0"].tap()
        logged(0, 9)
        XCTAssertNotEqual(app.buttons["set.log.bench.0"].value as? String, "Not logged")
        app.buttons["set.plus.bench.0"].tap(); logged(0, 10)
        XCTAssertEqual(app.keyboards.count, 0)
        app.buttons["timer.pause"].tap()
        XCTAssertEqual(app.staticTexts["timer.state"].label, "Paused")
        let paused = app.staticTexts["timer.countdown"].label
        app.buttons["timer.plus"].tap()
        XCTAssertNotEqual(app.staticTexts["timer.countdown"].label, paused)
        app.buttons["timer.minus"].tap()
        XCTAssertEqual(app.staticTexts["timer.countdown"].label, paused)
        screenshot("01-iphone11-logging-and-paused-timer")
        replace(app.textFields["set.weight.bench.1"], with: "55")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        screenshot("02-iphone11-keyboard-and-sticky-timer")
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Done must dismiss the keyboard")
        XCTAssertEqual(app.textFields["set.weight.bench.1"].value as? String, "55")
        app.textFields["set.weight.bench.0"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.staticTexts["workout.heading"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "An outside tap must dismiss the keyboard")
        app.textFields["set.weight.bench.0"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        let scroll = app.collectionViews.firstMatch
        let dragStart = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let dragEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Interactive scrolling must dismiss the keyboard")
        app.swipeDown()
        // Background and restart prove that both logging and pending text survive lifecycle transitions.
        XCUIDevice.shared.press(.home)
        app.terminate(); launch(keep: true)
        logged(0, 10)
        XCTAssertEqual(app.textFields["set.weight.bench.1"].value as? String, "55")
        XCTAssertEqual(app.staticTexts["timer.state"].label, "Paused")
        XCTAssertEqual(app.staticTexts["timer.countdown"].label, paused)
        XCTAssertFalse(deadlineBefore.isEmpty)
        app.buttons["timer.pause"].tap()
        XCTAssertEqual(app.staticTexts["timer.state"].label, "Rest")
        // Exhaust the remaining timer through its public controls, not by injecting state.
        for _ in 0..<4 { if app.buttons["timer.minus"].isEnabled { app.buttons["timer.minus"].tap() } }
        XCTAssertEqual(app.staticTexts["timer.state"].label, "Rest complete")
        XCTAssertFalse(app.buttons["timer.pause"].exists)
    }

    func testCalculatorsAndProgressionAreReachable() {
        launch("progression"); start()
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "52.5")
        XCTAssertEqual(app.textFields["set.reps.bench.0"].value as? String, "8")
        let plates = app.buttons["exercise.plates.bench"]; reveal(plates); plates.tap()
        XCTAssertTrue(app.staticTexts["tools.plateResult"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["tools.plateResult"].label.contains("10"))
        screenshot("03-iphone11-plate-calculator")
        app.buttons["tools.done"].tap()
        let warmup = app.buttons["exercise.warmup.bench"]; reveal(warmup); warmup.tap()
        let addWarmups = app.buttons["tools.addWarmups"]; reveal(addWarmups)
        XCTAssertTrue(addWarmups.isEnabled)
        screenshot("04-iphone11-warmup-preview")
        addWarmups.tap()
        XCTAssertTrue(app.staticTexts["W"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["workout.progress"].label, "0 of 3 sets")
        let progress = app.buttons["exercise.progress.bench"]; reveal(progress); progress.tap()
        XCTAssertTrue(app.switches["progress.enabled"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["progress.enabled"].value as? String, "1")
        XCTAssertTrue(app.staticTexts["progress.reason"].label.contains("12"))
        screenshot("05-iphone11-progression-settings")
        app.switches["progress.enabled"].tap()
        XCTAssertEqual(app.switches["progress.enabled"].value as? String, "0")
        app.switches["progress.enabled"].tap()
        replace(app.textFields["progress.increment"], with: "1.25")
        app.buttons["keyboard.done"].tap()
        XCTAssertEqual(app.textFields["progress.increment"].value as? String, "1.25")
        app.buttons["tools.done"].tap()
        reveal(progress); progress.tap()
        XCTAssertEqual(app.textFields["progress.increment"].value as? String, "1.25")
        app.buttons["tools.done"].tap()
    }

    func testDeloadRequiresConfirmation() {
        launch("deload"); start()
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "50")
        let deload = app.buttons["exercise.deload.bench"]
        XCTAssertTrue(deload.exists); deload.tap()
        if app.buttons["Keep current weight"].firstMatch.exists {
            app.buttons["Keep current weight"].firstMatch.tap()
        } else {
            // Native popovers on iOS 26 omit the cancel row; an outside touch cancels.
            app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "50")
        deload.tap(); app.buttons["exercise.confirmDeload"].firstMatch.tap()
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "45"), object: app.textFields["set.weight.bench.0"])
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 5), .completed)
        XCTAssertEqual(app.textFields["set.weight.bench.0"].value as? String, "45")
        XCTAssertFalse(app.buttons["exercise.deload.bench"].exists)
    }

    func testRealWorkoutHistoryEditResumeAndRecords() {
        launch(); start()
        for index in 0..<3 {
            let set = app.buttons["set.log.bench.\(index)"]; reveal(set); set.tap()
            if index == 0 { allowNotifications() }
        }
        finish()
        app.tabBars.buttons["History"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "history.workout."))
        XCTAssertEqual(rows.count, 2)
        let newest = rows.element(boundBy: 0); newest.tap()
        app.buttons["history.edit"].tap()
        app.buttons["history.minus.0.0"].tap()
        XCTAssertEqual(app.textFields["history.reps.0.0"].value as? String, "9")
        XCTAssertEqual(app.keyboards.count, 0)
        replace(app.textFields["history.weight.0.0"], with: "70")
        app.buttons["keyboard.done"].tap()
        screenshot("06-iphone11-history-editing")
        app.buttons["history.save"].tap()
        XCTAssertTrue(app.buttons["history.insights"].waitForExistence(timeout: 5))
        app.buttons["history.insights"].tap()
        let record = app.descendants(matching: .any).matching(identifier: "records.weight").firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        XCTAssertTrue(record.label.contains("70") || (record.value as? String ?? "").contains("70"), record.debugDescription)
        let range = app.segmentedControls["insights.range"]; reveal(range)
        range.buttons["All"].tap()
        screenshot("07-iphone11-records-and-weight-graph")
        app.swipeUp(); screenshot("08-iphone11-weekly-volume")
        app.buttons["insights.done"].tap()
        rows.element(boundBy: 0).tap()
        app.buttons["history.resume"].tap(); app.buttons["history.confirmResume"].firstMatch.tap()
        XCTAssertTrue(app.buttons["workout.finish"].waitForExistence(timeout: 5))
        logged(0, 9)
        app.buttons["set.plus.bench.0"].tap(); logged(0, 10)
        finish()
        app.tabBars.buttons["History"].tap()
        XCTAssertEqual(rows.count, 2, "Finishing a resumed session must replace its original entry")
        rows.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["70 kg × 10"].exists)
    }
    private func chooseEquipment(_ title: String) {
        let picker = app.buttons["equipment.type"]; reveal(picker); picker.tap()
        app.buttons[title].tap()
    }
    func testEquipmentSpecificCalculatorAndProgramCorrection() {
        launch(); start()
        XCTAssertTrue(app.buttons["exercise.plates.bench"].exists, "Legacy Bench Press should infer barbell")
        app.buttons["exercise.tools.bench"].tap()
        chooseEquipment("Dumbbell")
        reveal(app.buttons["equipment.save"]); app.buttons["equipment.save"].tap(); app.buttons["tools.done"].tap()
        XCTAssertFalse(app.buttons["exercise.plates.bench"].exists)
        XCTAssertTrue(app.buttons["exercise.warmup.bench"].exists)
        XCTAssertTrue(app.buttons["exercise.progress.bench"].exists)
        app.buttons["exercise.tools.bench"].tap()
        XCTAssertFalse(app.segmentedControls["tools.section"].buttons["Plates"].exists)
        chooseEquipment("Smith machine")
        let custom = app.switches["equipment.customResistance"]; reveal(custom); custom.tap()
        replace(app.textFields["equipment.resistance"], with: "10")
        app.buttons["keyboard.done"].tap()
        reveal(app.buttons["equipment.save"]); app.buttons["equipment.save"].tap(); app.buttons["tools.done"].tap()
        let plates = app.buttons["exercise.plates.bench"]; reveal(plates); plates.tap()
        XCTAssertTrue(app.staticTexts["tools.plateResult"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["tools.plateResult"].label, "20 kg", "50 total minus 10 starting resistance requires 20 on each side")
        screenshot("09-iphone11-smith-starting-resistance")
        app.buttons["tools.done"].tap()
        app.tabBars.buttons["Program"].tap()
        let editor = app.buttons["program.exercise.bench"]; reveal(editor); editor.tap()
        chooseEquipment("Selectorized machine")
        app.buttons["program.exercise.save"].tap()
        app.tabBars.buttons["Workout"].tap()
        XCTAssertFalse(app.buttons["exercise.plates.bench"].exists)
        XCTAssertTrue(app.buttons["exercise.warmup.bench"].exists)
        app.terminate(); launch(keep: true)
        XCTAssertFalse(app.buttons["exercise.plates.bench"].exists)
    }

    func testPersistentNotesFromWorkoutAndProgram() {
        launch(); start()
        let notes = "Seat 4\nGrip neutral\nBench 30 degrees"
        let button = app.buttons["exercise.notes.bench"]; reveal(button); button.tap()
        let input = app.textViews["notes.text"]
        XCTAssertTrue(input.waitForExistence(timeout: 5)); input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        for character in notes { input.typeText(String(character)) }
        XCTAssertEqual(input.value as? String, notes)
        app.buttons["notes.save"].tap()
        XCTAssertFalse(app.staticTexts[notes].exists, "Exercise notes stay collapsed")
        app.tabBars.buttons["Program"].tap()
        let programNotes = app.buttons["program.notes.bench"]; reveal(programNotes); programNotes.tap()
        XCTAssertEqual(app.textViews["notes.text"].value as? String, notes)
        let editor = app.textViews["notes.text"]
        editor.tap()
        // iOS chooses the caret position from the tap. Verify that insertion
        // preserves every original character, without assuming where it lands.
        let addition = "\nTempo controlled"
        for character in addition { editor.typeText(String(character)) }
        let expected = editor.value as? String ?? ""
        XCTAssertTrue(expected.contains(addition))
        XCTAssertEqual(expected.replacingOccurrences(of: addition, with: ""), notes)
        XCTAssertEqual(app.textViews["notes.text"].value as? String, expected)
        screenshot("10-iphone11-persistent-exercise-notes")
        app.buttons["notes.save"].tap()
        app.tabBars.buttons["Workout"].tap()
        finish(); start()
        reveal(button); button.tap()
        XCTAssertEqual(app.textViews["notes.text"].value as? String, expected)
        app.buttons["notes.cancel"].tap()
        app.terminate(); launch(keep: true)
        let restored = app.buttons["exercise.notes.bench"]; reveal(restored); restored.tap()
        XCTAssertEqual(app.textViews["notes.text"].value as? String, expected)
    }

}
