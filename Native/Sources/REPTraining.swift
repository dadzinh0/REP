import Foundation

struct REPPlate: Codable, Identifiable, Equatable {
    var weight: Double
    var pairs: Int
    var id: Double { weight }
}

struct REPTrainingOptions: Codable, Equatable {
    var smartSuggestions = true
    var returnSuggestions = true
    var returnAfterDays = 21
    var returnReductionPercent = 15.0
    var progression = false
    var deload = false
    var failureThreshold = 3
    var reductionPercent = 10.0
    var barKg = 20.0
    var barLb = 45.0
    var platesKg = [REPPlate(weight: 20, pairs: 4), REPPlate(weight: 10, pairs: 2), REPPlate(weight: 5, pairs: 2), REPPlate(weight: 2.5, pairs: 2), REPPlate(weight: 1.25, pairs: 2)]
    var platesLb = [REPPlate(weight: 45, pairs: 4), REPPlate(weight: 25, pairs: 2), REPPlate(weight: 10, pairs: 2), REPPlate(weight: 5, pairs: 2), REPPlate(weight: 2.5, pairs: 2)]
    var warmupPercentages = [40.0, 60.0, 80.0]
    var warmupReps = [8, 5, 3]
    var roundingKg = 2.5
    var roundingLb = 5.0

    enum CodingKeys: String, CodingKey {
        case smartSuggestions, returnSuggestions, returnAfterDays, returnReductionPercent
        case progression, deload, failureThreshold, reductionPercent, barKg, barLb, platesKg, platesLb
        case warmupPercentages, warmupReps, roundingKg, roundingLb
    }
    init() {}
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        smartSuggestions = try c.decodeIfPresent(Bool.self, forKey: .smartSuggestions) ?? smartSuggestions
        returnSuggestions = try c.decodeIfPresent(Bool.self, forKey: .returnSuggestions) ?? returnSuggestions
        returnAfterDays = try c.decodeIfPresent(Int.self, forKey: .returnAfterDays) ?? returnAfterDays
        returnReductionPercent = try c.decodeIfPresent(Double.self, forKey: .returnReductionPercent) ?? returnReductionPercent
        progression = try c.decodeIfPresent(Bool.self, forKey: .progression) ?? progression
        deload = try c.decodeIfPresent(Bool.self, forKey: .deload) ?? deload
        failureThreshold = try c.decodeIfPresent(Int.self, forKey: .failureThreshold) ?? failureThreshold
        reductionPercent = try c.decodeIfPresent(Double.self, forKey: .reductionPercent) ?? reductionPercent
        barKg = try c.decodeIfPresent(Double.self, forKey: .barKg) ?? barKg
        barLb = try c.decodeIfPresent(Double.self, forKey: .barLb) ?? barLb
        platesKg = try c.decodeIfPresent([REPPlate].self, forKey: .platesKg) ?? platesKg
        platesLb = try c.decodeIfPresent([REPPlate].self, forKey: .platesLb) ?? platesLb
        warmupPercentages = try c.decodeIfPresent([Double].self, forKey: .warmupPercentages) ?? warmupPercentages
        warmupReps = try c.decodeIfPresent([Int].self, forKey: .warmupReps) ?? warmupReps
        roundingKg = try c.decodeIfPresent(Double.self, forKey: .roundingKg) ?? roundingKg
        roundingLb = try c.decodeIfPresent(Double.self, forKey: .roundingLb) ?? roundingLb
    }
    var isValid: Bool {
        (7...180).contains(returnAfterDays) && returnReductionPercent.isFinite && (5...30).contains(returnReductionPercent) &&
        (1...10).contains(failureThreshold) && reductionPercent.isFinite && (1...50).contains(reductionPercent) &&
        [barKg, barLb, roundingKg, roundingLb].allSatisfy { $0.isFinite && $0 > 0 && $0 <= 500 } &&
        [platesKg, platesLb].allSatisfy { plates in
            plates.count <= 15 && Set(plates.map(\.weight)).count == plates.count && plates.allSatisfy { $0.weight.isFinite && $0.weight > 0 && $0.weight <= 100 && (0...20).contains($0.pairs) }
        } && warmupPercentages.count == warmupReps.count && warmupPercentages.count <= 8 &&
        warmupPercentages.allSatisfy { $0.isFinite && (1...100).contains($0) } && warmupReps.allSatisfy { (1...30).contains($0) }
    }
}

enum REPTraining {
    static func number(_ value: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
    }
    static func convert(_ value: Double, from: String, to: String) -> Double {
        guard from != to else { return value }
        return from == "lb" ? value / 2.2046226218 : value * 2.2046226218
    }
    static func repRange(_ text: String) -> ClosedRange<Int>? {
        let parts = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        guard let first = parts.first, first > 0, first <= 100, parts.count <= 2 else { return nil }
        let last = parts.last ?? first
        guard last >= first, last <= 100 else { return nil }
        return first...last
    }
    static func working(_ exercise: REPWorkoutExercise) -> [REPSet] { exercise.sets.filter { !$0.warmup } }
    static func reachedUpper(_ exercise: REPWorkoutExercise, planned: Int, target: String) -> Bool {
        let sets = working(exercise)
        guard !exercise.skipped, planned > 0, sets.count >= planned, let range = repRange(target),
              let weight = sets.first.flatMap({ REPNumber.parse($0.weight) }), weight > 0 else { return false }
        return sets.allSatisfy { $0.status == .completed && (Int($0.reps) ?? 0) >= range.upperBound && REPNumber.parse($0.weight) == weight && ($0.rir == nil || (REPNumber.parse($0.rir ?? "").map { $0 >= 1 } ?? false)) }
    }
    static func failed(_ exercise: REPWorkoutExercise, planned: Int, target: String) -> Bool {
        let sets = working(exercise)
        guard !exercise.skipped, !sets.isEmpty, let range = repRange(target),
              sets.contains(where: { $0.isLogged }) else { return false }
        // Partial logs and skipped sets are unknown, never evidence of failure.
        guard sets.count >= planned, sets.allSatisfy({ $0.isLogged && Int($0.reps) != nil }) else { return false }
        return sets.contains { $0.status == .failed || (Int($0.reps) ?? 0) < range.lowerBound }
    }
    static func warmups(weight: Double, unit: String, options: REPTrainingOptions, rules: REPLoadRules? = nil) -> [REPSet] {
        guard weight.isFinite, weight > 0, options.isValid else { return [] }
        let step = unit == "lb" ? options.roundingLb : options.roundingKg
        return zip(options.warmupPercentages, options.warmupReps).enumerated().compactMap { index, stage -> REPSet? in
            let (percent, reps) = stage
            let target = floor(weight * percent / 100 / step) * step
            let load: Double
            if let rules {
                guard let achievable = rules.atOrBelow(target) else { return nil }
                load = achievable
            } else { load = target }
            guard load > 0, load < weight else { return nil }
            return REPSet(id: "warmup-\(index)", weight: number(load), reps: String(reps), warmup: true)
        }.reduce(into: [REPSet]()) { result, set in
            if !result.contains(where: { $0.weight == set.weight }) { result.append(set) }
        }.sorted { (REPNumber.parse($0.weight) ?? 0) < (REPNumber.parse($1.weight) ?? 0) }
    }
    struct PlateResult {
        var perSide: [Double]
        var actual: Double
        var remainder: Double
    }
    static func plates(target: Double, bar: Double, inventory: [REPPlate]) -> PlateResult? {
        guard target.isFinite, bar.isFinite, target >= bar, bar >= 0, target <= 2000,
              inventory.count <= 15, inventory.allSatisfy({ $0.weight.isFinite && $0.weight > 0 && $0.weight <= 100 && (0...20).contains($0.pairs) }) else { return nil }
        let goal = Int(floor((target - bar) * 50 + 0.00001))
        // Bounded subset sum handles available pairs, including inventories where greedy selection fails.
        var reachable: [Int: [Double]] = [0: []]
        for plate in inventory.sorted(by: { $0.weight > $1.weight }) {
            let cents = Int((plate.weight * 100).rounded())
            guard cents > 0 else { continue }
            for _ in 0..<plate.pairs {
                let snapshot = reachable
                for (sum, used) in snapshot where sum + cents <= goal {
                    let next = sum + cents
                    if reachable[next] == nil || reachable[next]!.count > used.count + 1 { reachable[next] = used + [plate.weight] }
                }
            }
        }
        let best = reachable.keys.max() ?? 0
        let actual = bar + Double(best) / 50
        return PlateResult(perSide: reachable[best] ?? [], actual: actual, remainder: max(0, target - actual))
    }
}

struct REPPerformance: Identifiable {
    var workoutID: String
    var date: Date
    var exercise: REPWorkoutExercise
    var unit: String
    var id: String { workoutID + ":" + exercise.exerciseId }
}

struct REPVolume {
    var sets = 0
    var reps = 0
    var load = 0.0
    var loadedSets = 0
    mutating func add(_ set: REPSet, unit: String, displayUnit: String, weighted: Bool) {
        guard !set.warmup, set.isLogged, let repetitions = Int(set.reps), repetitions >= 0 else { return }
        sets += 1; reps += repetitions
        if weighted, let weight = REPNumber.parse(set.weight), weight.isFinite, weight >= 0 {
            load += REPTraining.convert(weight, from: unit, to: displayUnit) * Double(repetitions)
            loadedSets += 1
        }
    }
}

struct REPRecords {
    var maximumWeight: Double?
    var maximumReps: Int?
    var estimatedMax: Double?
    var repsByWeight: [Double: Int] = [:]
    init(performances: [REPPerformance], displayUnit: String) {
        for performance in performances where !performance.exercise.skipped {
            let weighted = (performance.exercise.loadType ?? "weighted") == "weighted"
            for set in performance.exercise.sets where !set.warmup && set.isLogged {
                guard let reps = Int(set.reps), reps > 0 else { continue }
                maximumReps = max(maximumReps ?? 0, reps)
                guard weighted, let raw = REPNumber.parse(set.weight), raw.isFinite, raw > 0 else { continue }
                let weight = REPTraining.convert(raw, from: performance.unit, to: displayUnit)
                maximumWeight = max(maximumWeight ?? 0, weight)
                let key = (weight * 1000).rounded() / 1000
                repsByWeight[key] = max(repsByWeight[key] ?? 0, reps)
                if reps <= 12 {
                    let estimate = reps == 1 ? weight : weight * (1 + Double(reps) / 30)
                    estimatedMax = max(estimatedMax ?? 0, estimate)
                }
            }
        }
    }
}

