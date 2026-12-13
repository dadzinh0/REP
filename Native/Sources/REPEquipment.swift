import Foundation

enum REPEquipment: String, Codable, CaseIterable, Identifiable {
    case ezBar, fixedBarbell, weightedBodyweight
    case barbell, dumbbell, smithMachine, plateLoadedMachine, selectorizedMachine, cable, bodyweight, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ezBar: "Loadable EZ bar"
        case .fixedBarbell: "Fixed-weight barbell"
        case .weightedBodyweight: "Weighted bodyweight"
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .smithMachine: "Smith machine"
        case .plateLoadedMachine: "Plate-loaded machine"
        case .selectorizedMachine: "Selectorized machine"
        case .cable: "Cable"
        case .bodyweight: "Bodyweight"
        case .other: "Other"
        }
    }
    var usesPlates: Bool { self == .ezBar || self == .barbell || self == .smithMachine || self == .plateLoadedMachine }
    func startingResistance(override: Double?, barWeight: Double) -> Double { override ?? (self == .barbell ? barWeight : 0) }
    var defaultIncrement: Double {
        switch self {
        case .dumbbell: 2
        case .selectorizedMachine, .plateLoadedMachine, .fixedBarbell: 5
        case .bodyweight: 0
        default: 2.5
        }
    }
    static func adjustedWeight(_ current: Double, direction: Int, increment: Double, available: [Double]) -> Double {
        let options = available.filter { $0.isFinite && $0 >= 0 }.sorted()
        if !options.isEmpty {
            return direction > 0 ? (options.first { $0 > current } ?? current) : (options.last { $0 < current } ?? current)
        }
        return max(0, current + Double(direction) * max(0, increment))
    }
    static func infer(name: String, loadType: String? = nil) -> Self {
        let text = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
        let words = Set(text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
        if text.contains("fixed") && text.contains("bar") { return .fixedBarbell }
        if text.contains("ez-bar") || text.contains("ez bar") { return .ezBar }
        if text.contains("smith") { return .smithMachine }
        if text.contains("dumbbell") || text.contains("dumbell") || words.contains("db") { return .dumbbell }
        if text.contains("plate-loaded") || text.contains("plate loaded") || text.contains("plateloaded") { return .plateLoadedMachine }
        if text.contains("selectorized") || text.contains("weight stack") || text.contains("assisted pull") || text.contains("assisted dip") || text.contains("pec deck") || text.contains("leg extension") || text.contains("leg curl") { return .selectorizedMachine }
        if text.contains("pulley") || text.contains("cable") || text.contains("pulldown") || text.contains("pull-down") || text.contains("pushdown") || text.contains("push-down") { return .cable }
        // Generic machine names can refer to either a stack or plates; do not guess a plate-loaded setup.
        if text.contains("machine") || text.contains("leg press") || text.contains("hack squat") { return .other }
        if text.contains("barbell") || words.contains("bb") || text.contains("trap bar") || text.contains("hex bar") || text.contains("ez bar") { return .barbell }
        if loadType == "bodyweight" || ["push-up", "push up", "pushup", "pull-up", "pull up", "pullup", "chin-up", "chin up", "chinup", "plank"].contains(where: text.contains) || words.contains("dips") { return .bodyweight }
        if ["bench press", "deadlift", "back squat", "front squat", "overhead press", "military press"].contains(where: text.contains) || text == "squat" || text == "rdl" { return .barbell }
        return .other
    }
}
