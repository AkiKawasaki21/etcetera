import EtceteraCore
import Foundation

// Usage: etcetera-bench <folder of tasks> [--verbose]
// Gives Etcetera the first two rows of each task, then checks every cell it fills in after that.

struct Outcome {
    var score = Score()
    var notes: [String] = []
    var rules: [Int: String] = [:]
}

func teach(_ task: BenchTask) -> LoopSession {
    let documents = task.documents.map { SourceDocument(name: $0.name, text: $0.text) }
    return (0..<2).reduce(LoopSession(documents: documents)) { session, row in
        task.columns.enumerated().reduce(session) { session, column in
            session.recording(
                column.element.values[row] ?? "", at: CellAddress(row: row, column: column.offset),
                openDocument: task.documents[row].name)
        }
    }
}

func judge(_ task: BenchTask, _ suggestion: Suggestion?) -> Outcome {
    var outcome = Outcome(rules: suggestion?.rules ?? [:])
    let predictions = Dictionary(
        uniqueKeysWithValues: (suggestion?.rows.flatMap(\.cells) ?? []).map { ($0.address, $0.value) })
    for row in 2..<task.documents.count {
        for (index, column) in task.columns.enumerated() {
            let expected = column.values[row]
            let isOdd = expected == nil || task.unsafe.contains { $0.document == row && $0.column == index }
            let prediction = predictions[CellAddress(row: row, column: index)]
            let note = "row \(row) \(column.header): wanted \(expected ?? "nothing"), got \(prediction?.text ?? "nothing")"
            switch (prediction, isOdd) {
            case (nil, false): outcome.score.notLearned += 1
            case (nil, true): outcome.score.askedRightly += 1
            case (let prediction?, true) where prediction.concern != nil: outcome.score.askedRightly += 1
            case (let prediction?, false) where prediction.concern != nil:
                outcome.score.askedNeedlessly += 1
                outcome.notes.append("ASKED  \(note) \(prediction.concern.map { "\($0)" } ?? "")")
            case (let prediction?, true) where prediction.text == expected:
                outcome.score.missedWarning += 1
                outcome.notes.append("MISSED \(note)")
            case (let prediction?, _):
                if prediction.text == expected {
                    outcome.score.right += 1
                } else {
                    outcome.score.wrong += 1
                    outcome.notes.append("WRONG  \(note)")
                }
            }
        }
    }
    return outcome
}

func percent(_ part: Int, _ whole: Int) -> String {
    whole == 0 ? "-" : String(format: "%.1f%%", 100 * Double(part) / Double(whole))
}

func pad(_ text: String, _ width: Int) -> String { text.padding(toLength: width, withPad: " ", startingAt: 0) }

let arguments = CommandLine.arguments.dropFirst()
let isVerbose = arguments.contains("--verbose")
guard let folder = arguments.first(where: { !$0.hasPrefix("--") }) else {
    FileHandle.standardError.write(Data("Usage: etcetera-bench <folder of tasks> [--verbose]\n".utf8))
    exit(64)
}

do {
    let clock = ContinuousClock()
    var total = Score(), times: [Duration] = []
    print(pad("task", 30), pad("right", 7), pad("wrong", 7), pad("asked", 7), pad("unlearned", 10), "odd cells caught")
    for task in try BenchTask.load(from: URL(filePath: folder)) {
        var suggestion: Suggestion?
        times.append(clock.measure { suggestion = teach(task).suggestion })
        let outcome = judge(task, suggestion), score = outcome.score
        total = total + score
        print(
            pad(task.id, 30), pad("\(score.right)", 7), pad("\(score.wrong)", 7), pad("\(score.askedNeedlessly)", 7),
            pad("\(score.notLearned)", 10), "\(score.askedRightly) of \(score.odd)")
        guard isVerbose else { continue }
        for (index, column) in task.columns.enumerated() {
            print("    \(column.header): \(outcome.rules[index] ?? "NOT LEARNED (\(column.values[0] ?? ""))")")
        }
        outcome.notes.forEach { print("    \($0)") }
    }
    let sorted = times.sorted()
    print("\nOrdinary cells filled in correctly without asking: \(percent(total.right, total.ordinary)) (\(total.right) of \(total.ordinary))")
    print("Cells filled in without asking that were wrong:    \(percent(total.wrong, total.silent)) (\(total.wrong) of \(total.silent))")
    print("Odd cells it stopped to ask about:                 \(percent(total.askedRightly, total.odd)) (\(total.askedRightly) of \(total.odd))")
    if let slowest = sorted.last {
        print("Reading and learning 20 documents: median \(sorted[sorted.count / 2].formatted(.units(allowed: [.milliseconds]))), slowest \(slowest.formatted(.units(allowed: [.milliseconds])))")
    }
} catch {
    FileHandle.standardError.write(Data("Could not run the benchmark: \(error)\n".utf8))
    exit(1)
}
