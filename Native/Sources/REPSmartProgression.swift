import Foundation

/// Total resistance in the current display unit. Historical values never pass
/// through this rule; it constrains new training actions only.
struct REPLoadRules {
    let minimum: Double
    let increment: Double
    let available: [Double]

    init(equipment: REPEquipment, resistance: Double?, increment: Double,
         available: [Double], unit: String, options: REPTrainingOptions) {
        let knownStartingResistance = equipment == .barbell || resistance != nil
        let minimum = equipment.usesPlates ? equipment.startingResistance(override: resistance, barWeight: unit == "lb" ? options.barLb : options.barKg) : 0
        self.minimum = minimum
        self.increment = increment
        if !available.isEmpty {
            self.available = Array(Set(available.filter { $0.isFinite && $0 >= minimum })).sorted()
        } else if equipment.usesPlates && knownStartingResistance {
            // Bounded inventory of symmetric pairs, shared with the plate calculator.
            var reachable: Set<Int> = [0]
            for plate in (unit == "lb" ? options.platesLb : options.platesKg) where plate.weight.isFinite && plate.weight > 0 && plate.weight <= 100 && (0...20).contains(plate.pairs) {
                let step = Int((plate.weight * 200).rounded())
                for _ in 0..<plate.pairs {
                    reachable.formUnion(reachable.map { $0 + step }.filter { Double($0) / 100 + minimum <= 2000 })
                }
            }
            self.available = reachable.map { minimum + Double($0) / 100 }.sorted()
        } else {
            self.available = []
        }
        constrained = !available.isEmpty || (equipment.usesPlates && knownStartingResistance)
        explicitAvailability = !available.isEmpty
        canRecommend = !available.isEmpty || (equipment != .fixedBarbell && (!equipment.usesPlates || knownStartingResistance))
    }
    private let constrained: Bool
    private let explicitAvailability: Bool
    private let canRecommend: Bool
    func accepts(_ weight: Double) -> Bool {
        weight.isFinite && weight >= minimum - 0.001 &&
        (!explicitAvailability || available.contains { abs($0 - weight) < 0.001 })
    }
    func atOrBelow(_ weight: Double) -> Double? {
        guard canRecommend, weight.isFinite else { return nil }
        if constrained { return available.last { $0 <= max(minimum, weight) + 0.001 } }
        guard increment > 0 else { return nil }
        return max(minimum, minimum + floor((weight - minimum) / increment + 0.00001) * increment)
    }
    func adjusted(_ weight: Double, direction: Int) -> Double {
        if explicitAvailability {
            return direction > 0 ? (available.first { $0 > weight + 0.001 } ?? weight) : (available.last { $0 < weight - 0.001 } ?? max(minimum, weight))
        }
        // A manual adjustment follows the exercise's chosen increment. A partial
        // calculator inventory must not silently replace it with a different step.
        let result = max(minimum, weight + Double(direction) * max(0, increment))
        return result.isFinite ? result : weight
    }
    func increased(_ weight: Double) -> Double? {
        guard canRecommend, increment > 0 else { return nil }
        let target = weight + increment
        let result = constrained ? available.first { $0 >= target - 0.001 } : target
        return result.flatMap { $0 > weight && $0 - weight <= increment * 2 + 0.001 && accepts($0) ? $0 : nil }
    }
    func reduced(_ weight: Double, percent: Double) -> Double? {
        guard percent.isFinite, percent > 0, percent <= 50,
              let result = atOrBelow(weight * (1 - percent / 100)), result > 0, result < weight,
              // Sparse inventories must not turn a modest suggestion into a drastic cut.
              result >= weight * (1 - min(50, percent + 5) / 100) - 0.001 else { return nil }
        return result
    }
}

struct REPRecommendation {
    enum Kind { case progress, maintain, deload, returning }
    let kind: Kind
    let weight: Double
    let title: String
    let explanation: String
}

enum REPSmartProgression {
    static func recommendation(exercise: REPWorkoutExercise, history: [REPPerformance], unit: String,
                               options: REPTrainingOptions, rules: REPLoadRules, now: Date = Date()) -> REPRecommendation? {
        guard options.smartSuggestions, (exercise.loadType ?? "weighted") == "weighted", !exercise.skipped,
              REPTraining.repRange(exercise.targetReps) != nil else { return nil }
        let ordered = history.sorted { $0.date < $1.date }
        guard let last = ordered.last(where: { !$0.exercise.skipped && REPTraining.working($0.exercise).contains { $0.isLogged } }) else { return nil }
        let logged = REPTraining.working(last.exercise).filter(\.isLogged)
        guard let raw = logged.first.flatMap({ REPNumber.parse($0.weight) }), raw > 0,
              logged.allSatisfy({ REPNumber.parse($0.weight).map { abs($0 - raw) < 0.001 } == true }) else { return nil }
        let baseline = REPTraining.convert(raw, from: last.unit, to: unit)
        // Manual changes and even partial logging take precedence over suggestions.
        let pending = REPTraining.working(exercise)
        guard !pending.isEmpty, pending.allSatisfy({ !$0.isLogged && $0.status == .pending && REPNumber.parse($0.weight).map { abs($0 - baseline) < 0.01 } == true }) else { return nil }
        let days = now.timeIntervalSince(last.date) / 86400
        if options.returnSuggestions, days >= Double(options.returnAfterDays),
           let lower = rules.reduced(baseline, percent: options.returnReductionPercent) {
            return REPRecommendation(kind: .returning, weight: lower, title: "↓ Consider a lighter return",
                explanation: "No logged working sets for \(Int(days)) days. You may have trained without logging. Consider starting lighter and doing fewer working sets while returning to training.")
        }
        let recent = Array(ordered.suffix(options.failureThreshold))
        if recent.count == options.failureThreshold,
           recent.allSatisfy({ performance in
               performance.exercise.targetSets == exercise.targetSets && performance.exercise.targetReps == exercise.targetReps &&
               REPTraining.failed(performance.exercise, planned: exercise.targetSets, target: exercise.targetReps) &&
               REPTraining.working(performance.exercise).allSatisfy { set in
                   REPNumber.parse(set.weight).map { abs(REPTraining.convert($0, from: performance.unit, to: unit) - baseline) < 0.01 } == true
               }
           }), let lower = rules.reduced(baseline, percent: options.reductionPercent) {
            return REPRecommendation(kind: .deload, weight: lower, title: "↓ Consider a lighter load",
                explanation: "\(recent.count) fully logged sessions at this load missed the lower rep target. Apply only if a lighter session suits you today.")
        }
        if last.exercise.targetSets == exercise.targetSets, last.exercise.targetReps == exercise.targetReps,
           REPTraining.reachedUpper(last.exercise, planned: exercise.targetSets, target: exercise.targetReps),
           logged.allSatisfy({ $0.rir == nil || (REPNumber.parse($0.rir ?? "").map { $0 >= 1 } ?? false) }),
           let higher = rules.increased(baseline) {
            return REPRecommendation(kind: .progress, weight: higher, title: "↑ Ready to progress",
                explanation: "All working sets reached the upper rep target at the same load. Restart at the lower rep target after increasing.")
        }
        guard REPTraining.working(last.exercise).count >= exercise.targetSets,
              REPTraining.working(last.exercise).allSatisfy(\.isLogged) else { return nil }
        let explanation: String
        if logged.contains(where: { REPNumber.parse($0.rir ?? "").map { $0 <= 0 } == true }) {
            explanation = "A working set was recorded with no reps in reserve. Repeat this load before increasing."
        } else if REPTraining.reachedUpper(last.exercise, planned: exercise.targetSets, target: exercise.targetReps) {
            explanation = "The rep target was reached. Check available loads and your configured increment before increasing."
        } else {
            explanation = "Build toward the upper rep target on every working set before adding weight."
        }
        return REPRecommendation(kind: .maintain, weight: baseline, title: "→ Maintain weight", explanation: explanation)
    }
}
