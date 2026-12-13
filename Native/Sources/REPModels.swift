import Foundation

enum REPNumber {
    static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains("."), trimmed.filter({ $0 == "," }).count <= 1 else {
            return Double(trimmed).flatMap { $0.isFinite ? $0 : nil }
        }
        return Double(trimmed.replacingOccurrences(of: ",", with: ".")).flatMap { $0.isFinite ? $0 : nil }
    }
    static func normalized(_ text: String) -> String {
        guard let value = parse(text) else { return text }
        return text.contains(",") ? String(value) : text
    }
}

enum REPSetStatus: String, Codable, CaseIterable {
    case pending, completed, failed, skipped
}

struct REPSet: Codable, Identifiable {
    var id: String = UUID().uuidString
    var weight = ""
    var reps = ""
    var status: REPSetStatus = .pending
    var warmup = false
    var rir: String?

    var canComplete: Bool { Int(reps).map { $0 >= 0 && $0 <= 1000 } ?? false }
    var isLogged: Bool { status == .completed || status == .failed }

    enum CodingKeys: String, CodingKey { case id, weight, reps, status, warmup, rir }

    init(id: String = UUID().uuidString, weight: String = "", reps: String = "", status: REPSetStatus = .pending, warmup: Bool = false, rir: String? = nil) {
        self.id = id; self.weight = weight; self.reps = reps; self.status = status; self.warmup = warmup; self.rir = rir
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        if let value = try? values.decode(String.self, forKey: .weight) { weight = value }
        else if let value = try? values.decode(Double.self, forKey: .weight) { weight = String(value) }
        else { weight = "" }
        if let value = try? values.decode(String.self, forKey: .reps) { reps = value }
        else if let value = try? values.decode(Int.self, forKey: .reps) { reps = String(value) }
        else if let value = try? values.decode(Double.self, forKey: .reps) { reps = String(value) }
        else { reps = "" }
        status = try values.decode(REPSetStatus.self, forKey: .status)
        warmup = try values.decodeIfPresent(Bool.self, forKey: .warmup) ?? false
        rir = try values.decodeIfPresent(String.self, forKey: .rir)
    }
}

struct REPExercise: Codable, Identifiable {
    var id: String = UUID().uuidString.lowercased()
    var name: String
    var sets: Int = 3
    var reps: String = "8–12"
    var muscle: String = "Other"
    var rest: Int = 90
    var kind: String = "isolation"
    var increment: Double = 2.5
    var loadType: String?
    var equipment: REPEquipment? = nil
    var startingResistance: Double? = nil
    var instructions = ""
    var resolvedEquipment: REPEquipment { equipment ?? REPEquipment.infer(name: name, loadType: loadType) }

    enum CodingKeys: String, CodingKey { case id, name, sets, reps, muscle, rest, kind, increment, loadType, equipment, startingResistance, instructions }

    init(id: String = UUID().uuidString.lowercased(), name: String, sets: Int = 3, reps: String = "8–12", muscle: String = "Other", rest: Int = 90, kind: String = "isolation", increment: Double = 2.5, loadType: String? = nil, equipment: REPEquipment? = nil, startingResistance: Double? = nil, instructions: String = "") {
        self.id = id; self.name = name; self.sets = sets; self.reps = reps; self.muscle = muscle
        self.rest = rest; self.kind = kind; self.increment = increment; self.loadType = loadType
        self.equipment = equipment; self.startingResistance = startingResistance; self.instructions = instructions
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        sets = try values.decode(Int.self, forKey: .sets)
        reps = try values.decode(String.self, forKey: .reps)
        muscle = try values.decodeIfPresent(String.self, forKey: .muscle) ?? "Other"
        rest = try values.decodeIfPresent(Int.self, forKey: .rest) ?? 90
        kind = try values.decodeIfPresent(String.self, forKey: .kind) ?? "isolation"
        increment = try values.decodeIfPresent(Double.self, forKey: .increment) ?? 2.5
        loadType = try values.decodeIfPresent(String.self, forKey: .loadType)
        equipment = try values.decodeIfPresent(REPEquipment.self, forKey: .equipment)
        startingResistance = try values.decodeIfPresent(Double.self, forKey: .startingResistance)
        instructions = try values.decodeIfPresent(String.self, forKey: .instructions) ?? ""
    }
}

struct REPDay: Codable, Identifiable {
    var id: String = UUID().uuidString.lowercased()
    var name: String
    var exercises: [REPExercise] = []
}

struct REPProgram: Codable, Identifiable {
    var id: String = UUID().uuidString.lowercased()
    var name: String
    var days: [REPDay] = []
}

struct REPExerciseSettings: Codable {
    var rest: Int?
    var increment: Double?
}

struct REPPreferences: Codable {
    var theme = "system"
    var restCompound = 150
    var restIsolation = 90
    var weightUnit = "kg"
    var sessionsPerWeek = 3
    var returnEnabled = false
    var returnWeek = 1
    var returnExercises: [REPExercise] = []
    var exerciseSettings: [String: REPExerciseSettings] = [:]
    var training = REPTrainingOptions()

    enum CodingKeys: String, CodingKey {
        case theme, restCompound, restIsolation, weightUnit, sessionsPerWeek
        case returnEnabled, returnWeek, returnExercises, exerciseSettings
        case training
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        theme = try values.decodeIfPresent(String.self, forKey: .theme) ?? "system"
        restCompound = try values.decodeIfPresent(Int.self, forKey: .restCompound) ?? 150
        restIsolation = try values.decodeIfPresent(Int.self, forKey: .restIsolation) ?? 90
        weightUnit = try values.decodeIfPresent(String.self, forKey: .weightUnit) ?? "kg"
        sessionsPerWeek = try values.decodeIfPresent(Int.self, forKey: .sessionsPerWeek) ?? 3
        returnEnabled = try values.decodeIfPresent(Bool.self, forKey: .returnEnabled) ?? false
        returnWeek = try values.decodeIfPresent(Int.self, forKey: .returnWeek) ?? 1
        returnExercises = try values.decodeIfPresent([REPExercise].self, forKey: .returnExercises) ?? []
        exerciseSettings = try values.decodeIfPresent([String: REPExerciseSettings].self, forKey: .exerciseSettings) ?? [:]
        training = try values.decodeIfPresent(REPTrainingOptions.self, forKey: .training) ?? REPTrainingOptions()
    }
}

struct REPRestTimer: Codable {
    var sourceSetID: String? = nil
    var exerciseName: String
    var setNumber: Int
    var duration: Int
    var endAt: Double
    var paused = false
    var remainingMs = 0.0
    var notified = false

    enum CodingKeys: String, CodingKey { case sourceSetID, exerciseName, setNumber, duration, endAt, paused, remainingMs, notified }

    init(exerciseName: String, setNumber: Int, duration: Int, endAt: Double, paused: Bool = false, remainingMs: Double = 0, notified: Bool = false) {
        self.exerciseName = exerciseName; self.setNumber = setNumber; self.duration = duration
        self.endAt = endAt; self.paused = paused; self.remainingMs = remainingMs; self.notified = notified
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        sourceSetID = try values.decodeIfPresent(String.self, forKey: .sourceSetID)
        exerciseName = try values.decodeIfPresent(String.self, forKey: .exerciseName) ?? "Rest"
        setNumber = try values.decodeIfPresent(Int.self, forKey: .setNumber) ?? 1
        duration = try values.decodeIfPresent(Int.self, forKey: .duration) ?? 0
        endAt = try values.decodeIfPresent(Double.self, forKey: .endAt) ?? Date().timeIntervalSince1970 * 1000
        paused = try values.decodeIfPresent(Bool.self, forKey: .paused) ?? false
        remainingMs = try values.decodeIfPresent(Double.self, forKey: .remainingMs) ?? 0
        notified = try values.decodeIfPresent(Bool.self, forKey: .notified) ?? false
    }
}

struct REPWorkoutExercise: Codable, Identifiable {
    var loadType: String? = nil
    var equipment: REPEquipment? = nil
    var startingResistance: Double? = nil
    var instructions = ""
    var resolvedEquipment: REPEquipment { equipment ?? REPEquipment.infer(name: name, loadType: loadType) }
    var exerciseId: String
    var name: String
    var muscle: String = "Other"
    var targetSets: Int
    var targetReps: String
    var rest: Int
    var increment: Double
    var skipped = false
    var notes = ""
    var rirEnabled = false
    var sets: [REPSet]

    var id: String { exerciseId }

    enum CodingKeys: String, CodingKey { case loadType, equipment, startingResistance, instructions, exerciseId, name, muscle, targetSets, targetReps, rest, increment, skipped, notes, rirEnabled, sets }

    init(exerciseId: String, name: String, muscle: String = "Other", targetSets: Int, targetReps: String, rest: Int = 90, increment: Double = 2.5, skipped: Bool = false, notes: String = "", rirEnabled: Bool = false, sets: [REPSet]) {
        self.exerciseId = exerciseId; self.name = name; self.muscle = muscle; self.targetSets = targetSets
        self.targetReps = targetReps; self.rest = rest; self.increment = increment; self.skipped = skipped
        self.notes = notes; self.rirEnabled = rirEnabled; self.sets = sets
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        loadType = try values.decodeIfPresent(String.self, forKey: .loadType)
        equipment = try values.decodeIfPresent(REPEquipment.self, forKey: .equipment)
        startingResistance = try values.decodeIfPresent(Double.self, forKey: .startingResistance)
        instructions = try values.decodeIfPresent(String.self, forKey: .instructions) ?? ""
        exerciseId = try values.decode(String.self, forKey: .exerciseId)
        name = try values.decode(String.self, forKey: .name)
        muscle = try values.decodeIfPresent(String.self, forKey: .muscle) ?? "Other"
        targetSets = try values.decode(Int.self, forKey: .targetSets)
        targetReps = try values.decode(String.self, forKey: .targetReps)
        rest = try values.decodeIfPresent(Int.self, forKey: .rest) ?? 90
        increment = try values.decodeIfPresent(Double.self, forKey: .increment) ?? 2.5
        skipped = try values.decodeIfPresent(Bool.self, forKey: .skipped) ?? false
        notes = try values.decodeIfPresent(String.self, forKey: .notes) ?? ""
        rirEnabled = try values.decodeIfPresent(Bool.self, forKey: .rirEnabled) ?? false
        sets = try values.decode([REPSet].self, forKey: .sets)
    }
}

struct REPWorkout: Codable, Identifiable {
    var weightUnit: String? = nil
    var resumedAt: Double? = nil
    var id: String = UUID().uuidString.lowercased()
    var startedAt: Double
    var programId: String
    var programName: String
    var dayId: String
    var dayName: String
    var returnMode = false
    var exercises: [REPWorkoutExercise]
    var notes = ""
    var timer: REPRestTimer?
    var completedAt: Double?
    var durationMs: Double?

    enum CodingKeys: String, CodingKey { case weightUnit, resumedAt, id, startedAt, programId, programName, dayId, dayName, returnMode, exercises, notes, timer, completedAt, durationMs }

    init(id: String = UUID().uuidString.lowercased(), startedAt: Double, programId: String = "", programName: String = "", dayId: String = "", dayName: String = "Workout", returnMode: Bool = false, exercises: [REPWorkoutExercise], notes: String = "", timer: REPRestTimer? = nil, completedAt: Double? = nil, durationMs: Double? = nil) {
        self.id = id; self.startedAt = startedAt; self.programId = programId; self.programName = programName
        self.dayId = dayId; self.dayName = dayName; self.returnMode = returnMode; self.exercises = exercises
        self.notes = notes; self.timer = timer; self.completedAt = completedAt; self.durationMs = durationMs
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        weightUnit = try values.decodeIfPresent(String.self, forKey: .weightUnit)
        resumedAt = try values.decodeIfPresent(Double.self, forKey: .resumedAt)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString.lowercased()
        startedAt = try values.decode(Double.self, forKey: .startedAt)
        programId = try values.decodeIfPresent(String.self, forKey: .programId) ?? ""
        programName = try values.decodeIfPresent(String.self, forKey: .programName) ?? ""
        dayId = try values.decodeIfPresent(String.self, forKey: .dayId) ?? ""
        dayName = try values.decodeIfPresent(String.self, forKey: .dayName) ?? "Workout"
        returnMode = try values.decodeIfPresent(Bool.self, forKey: .returnMode) ?? false
        exercises = try values.decode([REPWorkoutExercise].self, forKey: .exercises)
        notes = try values.decodeIfPresent(String.self, forKey: .notes) ?? ""
        timer = try values.decodeIfPresent(REPRestTimer.self, forKey: .timer)
        completedAt = try values.decodeIfPresent(Double.self, forKey: .completedAt)
        durationMs = try values.decodeIfPresent(Double.self, forKey: .durationMs)
    }
}

struct REPBackup: Codable {
    var version = 1
    var programs: [REPProgram]
    var activeProgramId: String
    var activeWorkout: REPWorkout?
    var history: [REPWorkout] = []
    var preferences = REPPreferences()

    static var initial: REPBackup {
        let day = REPDay(name: "Workout A")
        let program = REPProgram(id: "rep-program", name: "My Program", days: [day])
        return REPBackup(programs: [program], activeProgramId: program.id)
    }

    func validated() throws -> REPBackup {
        let workoutsToCheck = (activeWorkout.map { [$0] } ?? []) + history
        for (wi, workout) in workoutsToCheck.enumerated() {
            for (ei, exercise) in workout.exercises.enumerated() {
                for (si, set) in exercise.sets.enumerated() {
                    for (field, text) in [("weight", set.weight), ("reps", set.reps)] where !text.isEmpty {
                        if REPNumber.parse(text) == nil {
                            let path = "\(activeWorkout?.id == workout.id ? "activeWorkout" : "history[\(wi)]").exercises[\(ei)].sets[\(si)].\(field)"
                            let hint = text.contains(",") ? "Value '\(text)' is not a valid dot-decimal number (comma decimal separators are not supported)." : "Value '\(text)' is incomplete or not a finite number."
                            throw REPBackupError.invalidField(path, hint)
                        }
                    }
                }
            }
        }
        guard version == 1, !programs.isEmpty, preferences.training.isValid,
              ["kg", "lb"].contains(preferences.weightUnit),
              programs.contains(where: { $0.id == activeProgramId }),
              programs.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.days.allSatisfy(Self.validDay) }),
              history.allSatisfy(Self.validWorkout),
              activeWorkout.map(Self.validWorkout) ?? true else {
            throw REPBackupError.invalid
        }
        return self
    }

    private static func validDay(_ day: REPDay) -> Bool {
        !day.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && day.exercises.allSatisfy(validExercise)
    }

    private static func validExercise(_ exercise: REPExercise) -> Bool {
        !exercise.id.isEmpty && !exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (exercise.startingResistance.map { $0.isFinite && (0...2000).contains($0) } ?? true) &&
        (0...30).contains(exercise.sets) && !exercise.reps.isEmpty && (0...900).contains(exercise.rest)
    }

    private static func validWorkout(_ workout: REPWorkout) -> Bool {
        workout.startedAt.isFinite && (workout.weightUnit.map { ["kg", "lb"].contains($0) } ?? true) && workout.exercises.allSatisfy { exercise in
            !exercise.exerciseId.isEmpty && !exercise.name.isEmpty &&
            (exercise.startingResistance.map { $0.isFinite && (0...2000).contains($0) } ?? true) && (0...30).contains(exercise.targetSets) &&
            !exercise.targetReps.isEmpty
        }
    }

    mutating func normalizeRecordedNumbers() {
        func normalize(_ workout: inout REPWorkout) {
            for e in workout.exercises.indices {
                for s in workout.exercises[e].sets.indices {
                    workout.exercises[e].sets[s].weight = REPNumber.normalized(workout.exercises[e].sets[s].weight)
                    workout.exercises[e].sets[s].reps = REPNumber.normalized(workout.exercises[e].sets[s].reps)
                }
            }
        }
        for i in history.indices { normalize(&history[i]) }
        if activeWorkout != nil { normalize(&activeWorkout!) }
    }
}

enum REPBackupError: LocalizedError {
    case invalid
    case invalidField(String, String)

    var errorDescription: String? {
        switch self {
        case .invalid: "Backup validation failed. One or more required fields are invalid."
        case .invalidField(let path, let reason): "Invalid field: \(path). \(reason)"
        }
    }
}

enum REPBackupCodec {
    static func encode(_ backup: REPBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> REPBackup {
        try JSONDecoder().decode(REPBackup.self, from: data).validated()
    }
}
