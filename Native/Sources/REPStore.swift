import Combine
import Foundation
import UserNotifications

@MainActor
final class REPStore: ObservableObject {
    @Published private(set) var backup: REPBackup
    @Published var selectedSection: REPSection = .workout
    @Published var errorMessage: String?
    @Published private(set) var recoveryData: Data?
    @Published private(set) var recoveryDiagnostic: String?
    @Published private(set) var weightValidation: [String: String] = [:]
    @Published private(set) var dismissedSuggestions: Set<String> = []

    private let fileURL: URL
    private let notifications = UNUserNotificationCenter.current()
    private var storageLocked = false
    private var pendingSave: Task<Void, Never>?
    private var needsSave = false
    private var notificationTask: Task<Void, Never>?

    init(storageURL: URL? = nil) {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("REP", isDirectory: true)
        var selectedURL = storageURL ?? directory.appendingPathComponent("rep.data.v1.json")
        #if DEBUG && targetEnvironment(simulator)
        selectedURL = REPUITestSupport.storageURL(normal: selectedURL)
        #endif
        fileURL = selectedURL
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                let original = try Data(contentsOf: fileURL)
                do {
                    backup = try REPBackupCodec.decode(original)
                    let before = try REPBackupCodec.encode(backup)
                    backup.normalizeRecordedNumbers()
                    // Confirmed setup for pre-existing REP exercises only; explicit equipment wins.
                    if backup.preferences.equipmentSetupVersion < 1 {
                    let confirmed: [String: REPEquipment] = ["Overhead Triceps Extension": .cable, "Chest-Supported Row": .plateLoadedMachine, "EZ-Bar Curl": .ezBar, "Hammer Curl": .dumbbell, "Wrist Curl": .fixedBarbell, "Hyperextension": .weightedBodyweight, "Neutral-Grip Row": .cable, "Machine Lateral Raise": .selectorizedMachine]
                    for p in backup.programs.indices { for d in backup.programs[p].days.indices { for e in backup.programs[p].days[d].exercises.indices {
                        if backup.programs[p].days[d].exercises[e].equipment == nil, let type = confirmed[backup.programs[p].days[d].exercises[e].name] {
                            backup.programs[p].days[d].exercises[e].equipment = type
                        }
                    } } }
                    backup.preferences.equipmentSetupVersion = 1
                    }

                    let after = try REPBackupCodec.encode(backup)
                    if before != after { try after.write(to: fileURL, options: .atomic) }
                }
                catch {
                    recoveryData = original
                    recoveryDiagnostic = error.localizedDescription
                    backup = .initial
                    storageLocked = true
                }
            } catch {
                recoveryDiagnostic = "Could not read \(fileURL.lastPathComponent): \(error.localizedDescription)"
                storageLocked = true
                backup = .initial
            }
        } else {
            backup = .initial
        }
        if let timer = backup.activeWorkout?.timer, !timer.paused, timer.endAt > Self.nowMilliseconds {
            scheduleNotification(for: timer)
        }
    }

    var activeProgram: REPProgram? { backup.programs.first { $0.id == backup.activeProgramId } }
    var activeWorkout: REPWorkout? { backup.activeWorkout }
    var history: [REPWorkout] { backup.history.sorted { $0.startedAt > $1.startedAt } }
    var unit: String { backup.preferences.weightUnit }

    private static var nowMilliseconds: Double { Date().timeIntervalSince1970 * 1000 }

    func update(debounced: Bool = false, _ change: (inout REPBackup) -> Void) {
        guard !storageLocked else { return }
        var copy = backup
        change(&copy)
        backup = copy
        needsSave = true
        if debounced {
            pendingSave?.cancel()
            pendingSave = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                self?.flushPendingSave()
            }
        } else { flushPendingSave() }
    }

    func addProgram(name: String, days: [REPDay] = []) {
        let program = REPProgram(name: name, days: days)
        update { data in data.programs.append(program); data.activeProgramId = program.id }
    }

    func selectProgram(_ id: String) {
        update { $0.activeProgramId = id }
    }

    func renameProgram(_ id: String, name: String) {
        update { data in
            guard let index = data.programs.firstIndex(where: { $0.id == id }) else { return }
            data.programs[index].name = name
        }
    }

    func deleteProgram(_ id: String) {
        guard backup.programs.count > 1 else { return }
        update { data in
            data.programs.removeAll { $0.id == id }
            if data.activeProgramId == id { data.activeProgramId = data.programs[0].id }
        }
    }

    func addDay(to programID: String, name: String) {
        update { data in
            guard let index = data.programs.firstIndex(where: { $0.id == programID }) else { return }
            data.programs[index].days.append(REPDay(name: name))
        }
    }

    func renameDay(programID: String, dayID: String, name: String) {
        update { data in
            guard let p = data.programs.firstIndex(where: { $0.id == programID }),
                  let d = data.programs[p].days.firstIndex(where: { $0.id == dayID }) else { return }
            data.programs[p].days[d].name = name
        }
    }

    func deleteDay(programID: String, dayID: String) {
        update { data in
            guard let p = data.programs.firstIndex(where: { $0.id == programID }) else { return }
            data.programs[p].days.removeAll { $0.id == dayID }
        }
    }

    func saveExercise(_ exercise: REPExercise, programID: String, dayID: String) {
        update { data in
            guard let p = data.programs.firstIndex(where: { $0.id == programID }),
                  let d = data.programs[p].days.firstIndex(where: { $0.id == dayID }) else { return }
            if let e = data.programs[p].days[d].exercises.firstIndex(where: { $0.id == exercise.id }) {
                data.programs[p].days[d].exercises[e] = exercise
            } else {
                data.programs[p].days[d].exercises.append(exercise)
            }
            if let index = data.activeWorkout?.exercises.firstIndex(where: { $0.exerciseId == exercise.id }) {
                data.activeWorkout?.exercises[index].equipment = exercise.resolvedEquipment
                data.activeWorkout?.exercises[index].startingResistance = exercise.startingResistance
                data.activeWorkout?.exercises[index].instructions = exercise.instructions
            }
        }
    }

    func deleteExercise(_ exerciseID: String, programID: String, dayID: String) {
        update { data in
            guard let p = data.programs.firstIndex(where: { $0.id == programID }),
                  let d = data.programs[p].days.firstIndex(where: { $0.id == dayID }) else { return }
            data.programs[p].days[d].exercises.removeAll { $0.id == exerciseID }
        }
    }

    func startWorkout(day: REPDay) {
        guard let program = activeProgram else { return }
        guard activeWorkout == nil else { return }
        dismissedSuggestions = []
        weightValidation = [:]
        let exercises = day.exercises.map { exercise in
            let previous = performances(for: exercise.id).last(where: { !$0.exercise.skipped && $0.exercise.sets.contains { !$0.warmup && $0.isLogged && REPNumber.parse($0.weight) != nil } })
            let oldSets = previous.map { REPTraining.working($0.exercise) } ?? []
            let increase = backup.preferences.training.progression && (exercise.loadType ?? "weighted") == "weighted" &&
                previous.map { $0.exercise.targetSets == exercise.sets && $0.exercise.targetReps == exercise.reps &&
                    (!backup.preferences.training.returnSuggestions || Date().timeIntervalSince($0.date) < Double(backup.preferences.training.returnAfterDays) * 86400) } == true &&
                previous.map { REPTraining.reachedUpper($0.exercise, planned: exercise.sets, target: exercise.reps) } == true
            let sets = (0..<exercise.sets).map { index -> REPSet in
                let source = oldSets.indices.contains(index) ? oldSets[index] : oldSets.last
                let usableSource = source.flatMap { REPNumber.parse($0.weight) != nil ? $0 : nil } ?? oldSets.last(where: { $0.isLogged && REPNumber.parse($0.weight) != nil })
                let weight = usableSource.flatMap { REPNumber.parse($0.weight) }.map { raw in
                    let baseline = REPTraining.convert(raw, from: previous?.unit ?? unit, to: unit)
                    let rules = REPLoadRules(equipment: exercise.resolvedEquipment, resistance: exercise.startingResistance, increment: exercise.increment, available: exercise.availableWeights ?? [], unit: unit, options: backup.preferences.training)
                    return increase ? (rules.increased(baseline) ?? baseline) : baseline
                }
                return REPSet(weight: weight.map(REPTraining.number) ?? "", reps: REPTraining.repRange(exercise.reps).map { String(increase ? $0.lowerBound : max($0.lowerBound, min($0.upperBound, Int(usableSource?.reps ?? "") ?? $0.lowerBound))) } ?? "")
            }
            var item = REPWorkoutExercise(exerciseId: exercise.id, name: exercise.name, muscle: exercise.muscle,
                targetSets: exercise.sets, targetReps: exercise.reps, rest: exercise.rest, increment: exercise.increment, sets: sets)
            item.loadType = exercise.loadType
            item.availableWeights = exercise.availableWeights
            item.equipment = exercise.resolvedEquipment
            item.startingResistance = exercise.startingResistance
            item.instructions = exercise.instructions
            return item
        }
        var workout = REPWorkout(startedAt: Self.nowMilliseconds, programId: program.id, programName: program.name, dayId: day.id, dayName: day.name, exercises: exercises)
        workout.weightUnit = unit
        update { $0.activeWorkout = workout }
    }

    func updateSet(exerciseIndex: Int, setIndex: Int, weight: String? = nil, reps: String? = nil) {
        if let weight, let exercise = activeWorkout?.exercises[safeIndex: exerciseIndex], let set = exercise.sets[safeIndex: setIndex] {
            weightValidation[set.id] = weight.isEmpty || REPNumber.parse(weight).map({ loadRules(for: exercise).accepts($0) }) == true ? nil : weightValidationMessage(for: exercise)
            dismissedSuggestions.insert(exercise.exerciseId)
        }
        update(debounced: true) { data in
            guard data.activeWorkout?.exercises.indices.contains(exerciseIndex) == true,
                  data.activeWorkout?.exercises[exerciseIndex].sets.indices.contains(setIndex) == true else { return }
            if let weight { data.activeWorkout?.exercises[exerciseIndex].sets[setIndex].weight = REPNumber.normalized(weight) }
            if let reps { data.activeWorkout?.exercises[exerciseIndex].sets[setIndex].reps = REPNumber.normalized(reps) }
        }
    }

    func toggleSet(exerciseIndex: Int, setIndex: Int) {
        guard let workout = backup.activeWorkout,
              workout.exercises.indices.contains(exerciseIndex),
              workout.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
        let set = workout.exercises[exerciseIndex].sets[setIndex]
        guard set.canComplete else { return }
        if !set.isLogged, !set.weight.isEmpty {
            let exercise = workout.exercises[exerciseIndex]
            guard let value = REPNumber.parse(set.weight), loadRules(for: exercise).accepts(value) else {
                weightValidation[set.id] = weightValidationMessage(for: exercise)
                return
            }
        }
        if set.isLogged {
            // Correct reps without undoing the set or restarting rest on every tap.
            if let reps = Int(set.reps), reps > 0 { adjustReps(exerciseIndex: exerciseIndex, setIndex: setIndex, by: -1) }
            else { clearSet(exerciseIndex: exerciseIndex, setIndex: setIndex) }
            return
        }
        update { data in
            data.activeWorkout?.exercises[exerciseIndex].sets[setIndex].status = .completed
            let exercise = data.activeWorkout!.exercises[exerciseIndex]
            let rest = max(0, exercise.rest)
            if rest > 0 {
                var timer = REPRestTimer(exerciseName: exercise.name,
                    setNumber: exercise.sets.prefix(setIndex + 1).filter { !$0.warmup }.count,
                    duration: rest, endAt: Self.nowMilliseconds + Double(rest) * 1000)
                timer.sourceSetID = set.id
                data.activeWorkout?.timer = timer
            }
        }
        if let timer = backup.activeWorkout?.timer { scheduleNotification(for: timer) }
    }

    func clearSet(exerciseIndex: Int, setIndex: Int) {
        guard let workout = activeWorkout, workout.exercises.indices.contains(exerciseIndex),
              workout.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
        let exercise = workout.exercises[exerciseIndex]
        let set = exercise.sets[setIndex]
        let timer = activeWorkout?.timer
        let number = exercise.sets.prefix(setIndex + 1).filter { !$0.warmup }.count
        let clearTimer = timer?.sourceSetID == set.id || (timer != nil && timer?.sourceSetID == nil && !set.warmup && timer?.exerciseName == exercise.name && timer?.setNumber == number)
        update { data in
            data.activeWorkout?.exercises[exerciseIndex].sets[setIndex].status = .pending
            if clearTimer { data.activeWorkout?.timer = nil }
        }
        if clearTimer { cancelNotification() }
    }

    func addSet(exerciseIndex: Int) {
        guard let workout = activeWorkout, workout.exercises.indices.contains(exerciseIndex),
              workout.exercises[exerciseIndex].sets.filter({ !$0.warmup }).count < 30 else { return }
        update { data in
            guard data.activeWorkout?.exercises.indices.contains(exerciseIndex) == true else { return }
            let exercise = data.activeWorkout!.exercises[exerciseIndex]
            let prior = exercise.sets.last(where: { !$0.warmup })
            data.activeWorkout?.exercises[exerciseIndex].sets.append(REPSet(weight: prior?.weight ?? "", reps: REPTraining.repRange(exercise.targetReps).map { String($0.lowerBound) } ?? ""))
            data.activeWorkout?.exercises[exerciseIndex].targetSets += 1
        }
    }

    func removeSet(exerciseIndex: Int, setIndex: Int) {
        guard let workout = activeWorkout, workout.exercises.indices.contains(exerciseIndex), workout.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
        let exercise = workout.exercises[exerciseIndex]
        let set = exercise.sets[setIndex]
        let number = exercise.sets.prefix(setIndex + 1).filter { !$0.warmup }.count
        let ownsTimer = workout.timer?.sourceSetID == set.id || (workout.timer != nil && workout.timer?.sourceSetID == nil && !set.warmup && workout.timer?.exerciseName == exercise.name && workout.timer?.setNumber == number)
        update { data in
            guard var workout = data.activeWorkout,
                  workout.exercises.indices.contains(exerciseIndex),
                  workout.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
            if !ownsTimer, workout.timer?.sourceSetID == nil, workout.timer?.exerciseName == exercise.name,
               let number = workout.timer?.setNumber, number > 0 {
                let working = exercise.sets.filter { !$0.warmup }
                if working.indices.contains(number - 1) { workout.timer?.sourceSetID = working[number - 1].id }
            }
            let wasWorking = !workout.exercises[exerciseIndex].sets[setIndex].warmup
            workout.exercises[exerciseIndex].sets.remove(at: setIndex)
            if wasWorking {
                workout.exercises[exerciseIndex].targetSets = max(0, workout.exercises[exerciseIndex].targetSets - 1)
            }
            if ownsTimer { workout.timer = nil }
            data.activeWorkout = workout
        }
        if ownsTimer { cancelNotification() }
    }

    func adjustRest(by seconds: Int) {
        update { data in
            guard var timer = data.activeWorkout?.timer else { return }
            if timer.paused { timer.remainingMs = max(0, timer.remainingMs + Double(seconds) * 1000) }
            else {
                let now = Self.nowMilliseconds
                timer.endAt = max(now, max(now, timer.endAt) + Double(seconds) * 1000)
            }
            data.activeWorkout?.timer = timer
        }
        if let timer = backup.activeWorkout?.timer, !timer.paused { scheduleNotification(for: timer) }
    }

    func toggleRestPause() {
        guard var timer = backup.activeWorkout?.timer else { return }
        let now = Self.nowMilliseconds
        if timer.paused {
            timer.endAt = now + timer.remainingMs
            timer.paused = false
        } else {
            timer.remainingMs = max(0, timer.endAt - now)
            timer.paused = true
        }
        update { $0.activeWorkout?.timer = timer }
        if timer.paused { cancelNotification() }
        else { scheduleNotification(for: timer) }
    }

    func skipRest() {
        update { $0.activeWorkout?.timer = nil }
        cancelNotification()
    }

    func finishWorkout() {
        guard var workout = backup.activeWorkout else { return }
        let now = Self.nowMilliseconds
        workout.completedAt = now
        workout.durationMs = workout.resumedAt.map { (workout.durationMs ?? 0) + max(0, now - $0) } ?? (now - workout.startedAt)
        workout.resumedAt = nil
        workout.timer = nil
        update { data in
            if let index = data.history.firstIndex(where: { $0.id == workout.id }) { data.history[index] = workout }
            else { data.history.append(workout) }
            data.activeWorkout = nil
        }
        cancelNotification()
    }

    func discardWorkout() {
        update { $0.activeWorkout = nil }
        cancelNotification()
    }

    func deleteWorkout(_ id: String) {
        update { $0.history.removeAll { $0.id == id } }
    }

    func previous(for exerciseID: String) -> REPWorkoutExercise? {
        guard let performance = performances(for: exerciseID).last(where: { !$0.exercise.skipped && $0.exercise.sets.contains { !$0.warmup && $0.isLogged } }) else { return nil }
        var exercise = performance.exercise
        for index in exercise.sets.indices {
            if let weight = REPNumber.parse(exercise.sets[index].weight) {
                exercise.sets[index].weight = REPTraining.number(REPTraining.convert(weight, from: performance.unit, to: unit))
            }
        }
        return exercise
    }

    func setTheme(_ theme: String) {
        update { $0.preferences.theme = theme }
    }

    func setUnit(_ unit: String) {
        guard ["kg", "lb"].contains(unit), activeWorkout == nil else { return }
        let oldUnit = self.unit
        update { data in
            for index in data.history.indices where data.history[index].weightUnit == nil { data.history[index].weightUnit = oldUnit }
            if oldUnit != unit {
                for p in data.programs.indices {
                    for d in data.programs[p].days.indices {
                        for e in data.programs[p].days[d].exercises.indices {
                            if let resistance = data.programs[p].days[d].exercises[e].startingResistance { data.programs[p].days[d].exercises[e].startingResistance = REPTraining.convert(resistance, from: oldUnit, to: unit) }
                            data.programs[p].days[d].exercises[e].availableWeights = data.programs[p].days[d].exercises[e].availableWeights?.map { REPTraining.convert($0, from: oldUnit, to: unit) }
                            data.programs[p].days[d].exercises[e].increment = REPTraining.convert(data.programs[p].days[d].exercises[e].increment, from: oldUnit, to: unit)
                        }
                    }
                }
            }
            data.preferences.weightUnit = unit
        }
    }

    func importProgram(_ program: REPProgram) {
        update { data in data.programs.append(program); data.activeProgramId = program.id }
    }

    func restore(_ backup: REPBackup) {
        do {
            self.backup = try backup.validated()
            storageLocked = false
            needsSave = true
            flushPendingSave()
            if let timer = self.backup.activeWorkout?.timer { scheduleNotification(for: timer) }
            else { cancelNotification() }
        } catch { errorMessage = error.localizedDescription }
    }

    func backupData() throws -> Data {
        guard !storageLocked else { throw REPStorageError.unreadable }
        flushPendingSave()
        return try REPBackupCodec.encode(backup)
    }

    func flushPendingSave() {
        pendingSave?.cancel()
        pendingSave = nil
        guard needsSave else { return }
        persist()
    }

    private func persist() {
        guard !storageLocked else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try REPBackupCodec.encode(backup).write(to: fileURL, options: .atomic)
            needsSave = false
            errorMessage = nil
        } catch {
            errorMessage = "REP couldn’t save this change. Check iPhone storage and export a backup."
        }
    }

    private func scheduleNotification(for timer: REPRestTimer) {
        guard !timer.paused, timer.endAt > Self.nowMilliseconds else { cancelNotification(); return }
        let prior = notificationTask
        prior?.cancel()
        notificationTask = Task {
            await prior?.value
            guard !Task.isCancelled else { return }
            var settings = await notifications.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try? await notifications.requestAuthorization(options: [.alert, .sound])
                settings = await notifications.notificationSettings()
            }
            guard !Task.isCancelled, timer.endAt > Self.nowMilliseconds,
                  settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest complete"
            content.body = "Ready for your next set of \(timer.exerciseName)."
            content.sound = .default
            let interval = max(1, (timer.endAt - Self.nowMilliseconds) / 1000)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let request = UNNotificationRequest(identifier: "rep.rest.timer", content: content, trigger: trigger)
            try? await notifications.add(request)
        }
    }

    private func cancelNotification() {
        let prior = notificationTask
        prior?.cancel()
        notificationTask = Task {
            await prior?.value
            guard !Task.isCancelled else { return }
            notifications.removePendingNotificationRequests(withIdentifiers: ["rep.rest.timer"])
            notifications.removeDeliveredNotifications(withIdentifiers: ["rep.rest.timer"])
        }
    }
}

private enum REPStorageError: LocalizedError {
    case unreadable
    var errorDescription: String? { "Saved data could not be read, so REP cannot create a backup from it. Restore a valid JSON backup first." }
}

extension REPStore {
    func performances(for exerciseID: String) -> [REPPerformance] {
        backup.history.sorted { $0.startedAt < $1.startedAt }.flatMap { workout in
            workout.exercises.filter { $0.exerciseId == exerciseID }.map {
                REPPerformance(workoutID: workout.id, date: Date(timeIntervalSince1970: workout.startedAt / 1000), exercise: $0, unit: workout.weightUnit ?? unit)
            }
        }
    }

    func adjustReps(exerciseIndex: Int, setIndex: Int, by delta: Int) {
        guard let workout = activeWorkout, workout.exercises.indices.contains(exerciseIndex),
              workout.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
        let reps = Int(workout.exercises[exerciseIndex].sets[setIndex].reps) ?? 0
        updateSet(exerciseIndex: exerciseIndex, setIndex: setIndex, reps: String(max(0, min(1000, reps + delta))))
        flushPendingSave()
    }

    func deloadWeight(for exercise: REPWorkoutExercise) -> Double? {
        let options = backup.preferences.training
        guard options.smartSuggestions, options.deload, (exercise.loadType ?? "weighted") == "weighted" else { return nil }
        let recent = Array(performances(for: exercise.exerciseId).suffix(options.failureThreshold))
        guard recent.count == options.failureThreshold,
              let last = recent.last,
              let rawWeight = REPTraining.working(last.exercise).first(where: { $0.isLogged }).flatMap({ REPNumber.parse($0.weight) }), rawWeight > 0 else { return nil }
        let baseline = REPTraining.convert(rawWeight, from: last.unit, to: unit)
        guard recent.allSatisfy({ performance in
            performance.exercise.targetSets == exercise.targetSets && performance.exercise.targetReps == exercise.targetReps &&
            REPTraining.failed(performance.exercise, planned: exercise.targetSets, target: exercise.targetReps) &&
            REPTraining.working(performance.exercise).filter { $0.isLogged }.allSatisfy { set in
                guard let weight = REPNumber.parse(set.weight) else { return false }
                return abs(REPTraining.convert(weight, from: performance.unit, to: unit) - baseline) < 0.01
            }
        }) else { return nil }
        // A changed working weight (including a confirmed deload) suppresses repeat suggestions.
        guard exercise.sets.filter({ !$0.warmup }).allSatisfy({ !$0.isLogged && abs((REPNumber.parse($0.weight) ?? 0) - baseline) < 0.01 }) else { return nil }
        guard let lower = loadRules(for: exercise).atOrBelow(baseline * (1 - options.reductionPercent / 100)), lower < baseline else { return nil }
        return lower
    }

    func setWorkingWeight(exerciseID: String, weight: Double) {
        guard weight.isFinite, weight >= 0 else { return }
        guard let exercise = activeWorkout?.exercises.first(where: { $0.exerciseId == exerciseID }), loadRules(for: exercise).accepts(weight) else { return }
        dismissedSuggestions.insert(exerciseID)
        for set in exercise.sets where !set.warmup && set.status == .pending { weightValidation[set.id] = nil }
        update { data in
            guard var workout = data.activeWorkout, let e = workout.exercises.firstIndex(where: { $0.exerciseId == exerciseID }) else { return }
            for s in workout.exercises[e].sets.indices where !workout.exercises[e].sets[s].warmup && workout.exercises[e].sets[s].status == .pending {
                workout.exercises[e].sets[s].weight = REPTraining.number(weight)
            }
            data.activeWorkout = workout
        }
    }

    func addWarmups(exerciseID: String, sets: [REPSet]) {
        guard !sets.isEmpty, sets.count <= 8, sets.allSatisfy({ $0.warmup }) else { return }
        update { data in
            guard var workout = data.activeWorkout, let e = workout.exercises.firstIndex(where: { $0.exerciseId == exerciseID }) else { return }
            // Keep logged warm-ups; replace only the unlogged warm-ups.
            workout.exercises[e].sets.removeAll { $0.warmup && $0.status == .pending }
            let uniqueSets = sets.map { set -> REPSet in var copy = set; copy.id = UUID().uuidString; return copy }
            workout.exercises[e].sets.insert(contentsOf: uniqueSets, at: 0)
            data.activeWorkout = workout
        }
    }

    func saveTrainingOptions(_ options: REPTrainingOptions) {
        guard options.isValid else { errorMessage = "Check your training settings and plate inventory."; return }
        update { $0.preferences.training = options }
    }

    @discardableResult
    func saveCompletedWorkout(_ workout: REPWorkout) -> Bool {
        guard !storageLocked, activeWorkout?.id != workout.id, let index = backup.history.firstIndex(where: { $0.id == workout.id }) else { return false }
        var candidate = backup
        candidate.history[index] = workout
        do { _ = try candidate.validated() } catch { errorMessage = "Use numeric weights and reps, or leave a field empty."; return false }
        update { $0.history[index] = workout }
        return true
    }

    @discardableResult
    func resumeWorkout(_ id: String) -> Bool {
        guard activeWorkout == nil, var workout = backup.history.first(where: { $0.id == id }) else { return false }
        workout.timer = nil
        workout.resumedAt = Date().timeIntervalSince1970 * 1000
        let originalUnit = workout.weightUnit ?? unit
        if originalUnit != unit {
            for e in workout.exercises.indices {
                if let resistance = workout.exercises[e].startingResistance { workout.exercises[e].startingResistance = REPTraining.convert(resistance, from: originalUnit, to: unit) }
                workout.exercises[e].availableWeights = workout.exercises[e].availableWeights?.map { REPTraining.convert($0, from: originalUnit, to: unit) }
                workout.exercises[e].increment = REPTraining.convert(workout.exercises[e].increment, from: originalUnit, to: unit)
                for s in workout.exercises[e].sets.indices {
                    if let weight = REPNumber.parse(workout.exercises[e].sets[s].weight) {
                        workout.exercises[e].sets[s].weight = REPTraining.number(REPTraining.convert(weight, from: originalUnit, to: unit))
                    }
                }
            }
        }
        workout.weightUnit = unit
        update { $0.activeWorkout = workout }
        // The original history entry stays as a recovery copy until Finish replaces it by ID.
        return activeWorkout?.id == id
    }
}

extension REPStore {
    func setIncrement(exerciseID: String, increment: Double) {
        guard increment.isFinite, (0...100).contains(increment) else { return }
        update(debounced: true) { data in
            for p in data.programs.indices {
                for d in data.programs[p].days.indices {
                    for e in data.programs[p].days[d].exercises.indices where data.programs[p].days[d].exercises[e].id == exerciseID {
                        data.programs[p].days[d].exercises[e].increment = increment
                    }
                }
            }
            if let e = data.activeWorkout?.exercises.firstIndex(where: { $0.exerciseId == exerciseID }) { data.activeWorkout?.exercises[e].increment = increment }
        }
    }
    func progressionSummary(for exercise: REPWorkoutExercise) -> String {
        guard let range = REPTraining.repRange(exercise.targetReps) else { return "Set a numeric rep range to use progression." }
        guard backup.preferences.training.progression else { return "Progression is off. Previous weights repeat." }
        guard (exercise.loadType ?? "weighted") == "weighted" else { return "Automatic load increases apply to weighted exercises." }
        if REPTraining.reachedUpper(exercise, planned: exercise.targetSets, target: exercise.targetReps) {
            if let weight = REPTraining.working(exercise).first.flatMap({ REPNumber.parse($0.weight) }), let next = loadRules(for: exercise).increased(weight) {
                return "Next achievable load: " + REPTraining.number(next) + " " + unit + ". All working sets reached " + String(range.upperBound) + " reps."
            }
            return "All working sets reached " + String(range.upperBound) + " reps. Check available loads before increasing."
        }
        return "Reach " + String(range.upperBound) + " reps on all " + String(exercise.targetSets) + " working sets at the same load. Then use the next achievable weight."
    }
}

extension REPStore {
    func loadRules(for exercise: REPWorkoutExercise) -> REPLoadRules {
        REPLoadRules(equipment: equipment(for: exercise), resistance: startingResistance(for: exercise), increment: exercise.increment,
                     available: definition(for: exercise.exerciseId)?.availableWeights ?? exercise.availableWeights ?? [], unit: unit, options: backup.preferences.training)
    }
    func weightValidationMessage(for exercise: REPWorkoutExercise) -> String {
        "Use an available load of at least " + REPTraining.number(loadRules(for: exercise).minimum) + " " + unit + ". Check equipment settings."
    }
    func recommendation(for exercise: REPWorkoutExercise, now: Date = Date()) -> REPRecommendation? {
        guard !dismissedSuggestions.contains(exercise.exerciseId) else { return nil }
        return REPSmartProgression.recommendation(exercise: exercise, history: performances(for: exercise.exerciseId), unit: unit,
                                                options: backup.preferences.training, rules: loadRules(for: exercise), now: now)
    }
    func ignoreRecommendation(exerciseID: String) { dismissedSuggestions.insert(exerciseID) }
    func applyRecommendation(for exercise: REPWorkoutExercise) {
        guard let suggestion = recommendation(for: exercise) else { return }
        setWorkingWeight(exerciseID: exercise.exerciseId, weight: suggestion.weight)
        if suggestion.kind == .progress, let range = REPTraining.repRange(exercise.targetReps),
           let index = activeWorkout?.exercises.firstIndex(where: { $0.exerciseId == exercise.exerciseId }) {
            update { data in
                for s in data.activeWorkout!.exercises[index].sets.indices where !data.activeWorkout!.exercises[index].sets[s].warmup && !data.activeWorkout!.exercises[index].sets[s].isLogged {
                    data.activeWorkout!.exercises[index].sets[s].reps = String(range.lowerBound)
                }
            }
        }
    }
    func definition(for exerciseID: String) -> REPExercise? {
        backup.programs.flatMap(\.days).flatMap(\.exercises).first { $0.id == exerciseID }
    }
    func equipment(for exercise: REPWorkoutExercise) -> REPEquipment {
        exercise.equipment ?? definition(for: exercise.exerciseId)?.resolvedEquipment ?? exercise.resolvedEquipment
    }
    func startingResistance(for exercise: REPWorkoutExercise) -> Double? {
        exercise.equipment == nil ? definition(for: exercise.exerciseId)?.startingResistance ?? exercise.startingResistance : exercise.startingResistance
    }
    func instructions(for exercise: REPWorkoutExercise) -> String {
        definition(for: exercise.exerciseId)?.instructions ?? exercise.instructions
    }
    func saveEquipment(exerciseID: String, equipment: REPEquipment, startingResistance: Double?) {
        guard startingResistance.map({ $0.isFinite && (0...2000).contains($0) }) ?? true else { return }
        update { data in
            for p in data.programs.indices {
                for d in data.programs[p].days.indices {
                    for e in data.programs[p].days[d].exercises.indices where data.programs[p].days[d].exercises[e].id == exerciseID {
                        data.programs[p].days[d].exercises[e].equipment = equipment
                        data.programs[p].days[d].exercises[e].startingResistance = startingResistance
                    }
                }
            }
            if let e = data.activeWorkout?.exercises.firstIndex(where: { $0.exerciseId == exerciseID }) {
                data.activeWorkout?.exercises[e].equipment = equipment
                data.activeWorkout?.exercises[e].startingResistance = startingResistance
            }
        }
    }
    func saveInstructions(exerciseID: String, text: String) {
        update { data in
            for p in data.programs.indices {
                for d in data.programs[p].days.indices {
                    for e in data.programs[p].days[d].exercises.indices where data.programs[p].days[d].exercises[e].id == exerciseID {
                        data.programs[p].days[d].exercises[e].instructions = text
                    }
                }
            }
            if let e = data.activeWorkout?.exercises.firstIndex(where: { $0.exerciseId == exerciseID }) {
                data.activeWorkout?.exercises[e].instructions = text
            }
        }
    }
}



extension REPStore {
    func adjustWeight(exerciseIndex: Int, setIndex: Int, direction: Int) {
        guard let workout = activeWorkout, workout.exercises.indices.contains(exerciseIndex) else { return }
        let exercise = workout.exercises[exerciseIndex]
        guard exercise.sets.indices.contains(setIndex) else { return }
        let current = REPNumber.parse(exercise.sets[setIndex].weight) ?? 0
        let next = loadRules(for: exercise).adjusted(current, direction: direction)
        updateSet(exerciseIndex: exerciseIndex, setIndex: setIndex, weight: REPTraining.number(next))
        flushPendingSave()
    }
    func saveAvailableWeights(exerciseID: String, weights: [Double]) {
        let values = Array(Set(weights.filter { $0.isFinite && (0...2000).contains($0) })).sorted()
        update { data in
            for p in data.programs.indices { for d in data.programs[p].days.indices {
                for e in data.programs[p].days[d].exercises.indices where data.programs[p].days[d].exercises[e].id == exerciseID {
                    data.programs[p].days[d].exercises[e].availableWeights = values
                }
            } }
            if let e = data.activeWorkout?.exercises.firstIndex(where: { $0.exerciseId == exerciseID }) {
                data.activeWorkout?.exercises[e].availableWeights = values
            }
        }
    }
}

private extension Array {
    subscript(safeIndex index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
