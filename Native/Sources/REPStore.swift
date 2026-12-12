import Combine
import Foundation
import UserNotifications

@MainActor
final class REPStore: ObservableObject {
    @Published private(set) var backup: REPBackup
    @Published var errorMessage: String?

    private let fileURL: URL
    private let notifications = UNUserNotificationCenter.current()
    private var storageLocked = false
    private var pendingSave: Task<Void, Never>?
    private var needsSave = false

    init(storageURL: URL? = nil) {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("REP", isDirectory: true)
        fileURL = storageURL ?? directory.appendingPathComponent("rep.data.v1.json")
        if FileManager.default.fileExists(atPath: fileURL.path) {
            if let data = try? Data(contentsOf: fileURL), let saved = try? REPBackupCodec.decode(data) {
                backup = saved
            } else {
                backup = .initial
                storageLocked = true
                errorMessage = "Saved data could not be read. It has not been overwritten; restore a valid backup to continue."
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
        let exercises = day.exercises.map { exercise in
            REPWorkoutExercise(
                exerciseId: exercise.id, name: exercise.name, muscle: exercise.muscle,
                targetSets: exercise.sets, targetReps: exercise.reps, rest: exercise.rest,
                increment: exercise.increment,
                sets: (0..<exercise.sets).map { _ in REPSet() }
            )
        }
        let workout = REPWorkout(startedAt: Self.nowMilliseconds, programId: program.id, programName: program.name, dayId: day.id, dayName: day.name, exercises: exercises)
        update { $0.activeWorkout = workout }
    }

    func updateSet(exerciseIndex: Int, setIndex: Int, weight: String? = nil, reps: String? = nil) {
        update(debounced: true) { data in
            guard data.activeWorkout?.exercises.indices.contains(exerciseIndex) == true,
                  data.activeWorkout?.exercises[exerciseIndex].sets.indices.contains(setIndex) == true else { return }
            if let weight { data.activeWorkout?.exercises[exerciseIndex].sets[setIndex].weight = weight }
            if let reps { data.activeWorkout?.exercises[exerciseIndex].sets[setIndex].reps = reps }
        }
    }

    func toggleSet(exerciseIndex: Int, setIndex: Int) {
        guard let workout = backup.activeWorkout,
              workout.exercises.indices.contains(exerciseIndex),
              workout.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
        let wasComplete = workout.exercises[exerciseIndex].sets[setIndex].status == .completed
        guard wasComplete || workout.exercises[exerciseIndex].sets[setIndex].canComplete else { return }
        update { data in
            guard data.activeWorkout != nil else { return }
            data.activeWorkout?.exercises[exerciseIndex].sets[setIndex].status = wasComplete ? .pending : .completed
            if wasComplete {
                data.activeWorkout?.timer = nil
            } else {
                let exercise = data.activeWorkout!.exercises[exerciseIndex]
                let setNumber = exercise.sets.prefix(setIndex + 1).filter { !$0.warmup }.count
                let rest = max(0, exercise.rest)
                data.activeWorkout?.timer = rest == 0 ? nil : REPRestTimer(
                    exerciseName: exercise.name, setNumber: setNumber, duration: rest,
                    endAt: Self.nowMilliseconds + Double(rest) * 1000
                )
            }
        }
        if let timer = backup.activeWorkout?.timer { scheduleNotification(for: timer) }
        else { cancelNotification() }
    }

    func addSet(exerciseIndex: Int) {
        update { data in
            guard data.activeWorkout?.exercises.indices.contains(exerciseIndex) == true else { return }
            data.activeWorkout?.exercises[exerciseIndex].sets.append(REPSet())
            data.activeWorkout?.exercises[exerciseIndex].targetSets += 1
        }
    }

    func removeSet(exerciseIndex: Int, setIndex: Int) {
        update { data in
            guard var workout = data.activeWorkout,
                  workout.exercises.indices.contains(exerciseIndex),
                  workout.exercises[exerciseIndex].sets.indices.contains(setIndex) else { return }
            let wasWorking = !workout.exercises[exerciseIndex].sets[setIndex].warmup
            workout.exercises[exerciseIndex].sets.remove(at: setIndex)
            if wasWorking {
                workout.exercises[exerciseIndex].targetSets = max(0, workout.exercises[exerciseIndex].targetSets - 1)
            }
            data.activeWorkout = workout
        }
    }

    func adjustRest(by seconds: Int) {
        update { data in
            guard var timer = data.activeWorkout?.timer else { return }
            if timer.paused { timer.remainingMs = max(0, timer.remainingMs + Double(seconds) * 1000) }
            else { timer.endAt = max(Self.nowMilliseconds, timer.endAt + Double(seconds) * 1000) }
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
        workout.durationMs = now - workout.startedAt
        workout.timer = nil
        update { data in data.history.append(workout); data.activeWorkout = nil }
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
        history.first(where: { $0.exercises.contains(where: { $0.exerciseId == exerciseID }) })?.exercises.first { $0.exerciseId == exerciseID }
    }

    func setTheme(_ theme: String) {
        update { $0.preferences.theme = theme }
    }

    func setUnit(_ unit: String) {
        update { $0.preferences.weightUnit = unit }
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
        guard !timer.paused else { return }
        Task {
            var settings = await notifications.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try? await notifications.requestAuthorization(options: [.alert, .sound])
                settings = await notifications.notificationSettings()
            }
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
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
        notifications.removePendingNotificationRequests(withIdentifiers: ["rep.rest.timer"])
        notifications.removeDeliveredNotifications(withIdentifiers: ["rep.rest.timer"])
    }
}

private enum REPStorageError: LocalizedError {
    case unreadable
    var errorDescription: String? { "Saved data could not be read, so REP cannot create a backup from it. Restore a valid JSON backup first." }
}
