import Foundation

enum REPProgramTextParser {
    static func parse(_ text: String) throws -> REPProgram {
        var programName = "Imported Program"
        var days: [REPDay] = []
        var currentDay: REPDay?

        func finishDay() {
            if let currentDay, !currentDay.exercises.isEmpty { days.append(currentDay) }
        }

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }

            if let value = value(after: "program:", in: line) {
                programName = value
                continue
            }
            if let value = heading(in: line, prefixes: ["day", "workout", "session"]) {
                finishDay()
                currentDay = REPDay(name: value)
                continue
            }

            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard let name = parts.first, !name.isEmpty else { continue }
            let target = parts.count > 1 ? parseTarget(parts[1]) : (3, "8–12")
            let rest = parts.count > 2 ? parseSeconds(parts[2]) ?? 90 : 90
            let exercise = REPExercise(
                id: slug(name), name: name, sets: target.0, reps: target.1,
                muscle: "Other", rest: rest, kind: rest >= 150 ? "compound" : "isolation", increment: 2.5
            )
            if currentDay == nil { currentDay = REPDay(name: "Workout A") }
            currentDay?.exercises.append(exercise)
        }
        finishDay()
        guard !days.isEmpty else { throw REPProgramTextError.noExercises }
        return REPProgram(name: programName, days: days)
    }

    private static func value(after prefix: String, in line: String) -> String? {
        guard line.lowercased().hasPrefix(prefix) else { return nil }
        let value = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func heading(in line: String, prefixes: [String]) -> String? {
        for prefix in prefixes {
            if let value = value(after: "\(prefix):", in: line) { return value }
            if line.lowercased().hasPrefix("\(prefix) ") {
                return String(line.dropFirst(prefix.count + 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private static func parseTarget(_ text: String) -> (Int, String) {
        let tokens = text.lowercased().components(separatedBy: CharacterSet(charactersIn: "×x ")).filter { !$0.isEmpty }
        guard tokens.count >= 2, let sets = Int(tokens[0]), (0...30).contains(sets) else { return (3, "8–12") }
        return (sets, tokens[1].replacingOccurrences(of: "-", with: "–"))
    }

    private static func parseSeconds(_ text: String) -> Int? {
        let digits = text.filter(\.isNumber)
        guard let seconds = Int(digits), (0...900).contains(seconds) else { return nil }
        return seconds
    }

    private static func slug(_ text: String) -> String {
        let value = text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: "-")
        return value.isEmpty ? UUID().uuidString.lowercased() : value
    }
}

enum REPProgramTextError: LocalizedError {
    case noExercises

    var errorDescription: String? { "Add at least one exercise line before importing." }
}
