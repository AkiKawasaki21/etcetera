import EtceteraCore
import Foundation

/// Text selected on an invoice, so a paste can say exactly where it came from.
struct SelectedText: Equatable {
    let text: String
    let documentID: String
    let range: Range<String.Index>
}

/// Everything that happens on the demo desk, without any windows.
@Observable
final class Desk {
    private struct State {
        var ledger = Ledger()
        var session: LoopSession
        var openDocumentID: String?
    }

    enum RunEnd { case finished, needsAttention, stopped }

    private static let slowestStep = 0.16
    private static let fastestStep = 0.045
    private static let acceleration = 0.88

    private var state: State
    private var history: [State] = []
    private var runTask: Task<Void, Never>?

    private(set) var isRunning = false
    /// How many rows Etcetera has filled in, after undo.
    private(set) var filledByEtcetera = 0
    /// Called after every change, once the new state is in place.
    @ObservationIgnored var onChange: () -> Void = {}

    init(documents: [SourceDocument]) {
        state = State(session: LoopSession(documents: documents), openDocumentID: documents.first?.id)
    }

    /// The invoice the person is looking at.
    var openDocumentID: String? {
        get { state.openDocumentID }
        set { state.openDocumentID = newValue }
    }
    var ledger: Ledger { state.ledger }
    var suggestion: Suggestion? { state.session.suggestion }
    var documents: [SourceDocument] { state.session.documents }
    var canUndo: Bool { !history.isEmpty }

    func write(_ value: String, at address: CellAddress, from selection: SelectedText? = nil) {
        guard value != ledger[address] else { return }
        remember()
        // Doing an offered row by hand opens its invoice, which until now was only a preview.
        if ledger[address].isEmpty, ledger.origins[address.row] ?? .person == .person {
            openDocumentID = state.session.document(for: address, openDocument: openDocumentID)
        }
        state.ledger = state.ledger.writing(value, at: address)
        state.session = state.session.recording(
            value, at: address, openDocument: openDocumentID, selection: selection?.range)
        changed()
    }

    /// Fills in the next row, even one with doubts: pressing Tab on it is the person's say-so.
    @discardableResult
    func acceptNext() -> PredictedRow? {
        guard suggestion != nil else { return nil }
        remember()
        return fillNext()
    }

    /// Fills in row after row, faster and faster, until told to stop or something needs a look.
    /// It belongs to the last accepted row, so one undo takes all of it back.
    func startRun(then completion: @escaping (RunEnd) -> Void = { _ in }) {
        guard runTask == nil else { return }
        isRunning = true
        runTask = Task { [weak self] in
            var pause = Self.slowestStep
            while !Task.isCancelled, let self, self.suggestion?.rows.first?.needsAttention == false {
                self.fillNext()
                try? await Task.sleep(for: .seconds(pause))
                pause = max(Self.fastestStep, pause * Self.acceleration)
            }
            guard let self else { return }
            let end: RunEnd = Task.isCancelled ? .stopped : self.suggestion == nil ? .finished : .needsAttention
            self.runTask = nil
            self.isRunning = false
            self.changed()
            completion(end)
        }
    }

    func stopRun() { runTask?.cancel() }

    func dismissSuggestion() {
        stopRun()
        state.session = state.session.dismissing()
        changed()
    }

    func undo() {
        stopRun()
        guard let previous = history.popLast() else { return }
        state = previous
        changed()
    }

    private func remember() { history.append(state) }

    @discardableResult
    private func fillNext() -> PredictedRow? {
        guard let (row, session) = state.session.acceptingNext() else { return nil }
        state = State(ledger: state.ledger.filling(row), session: session, openDocumentID: row.documentID)
        changed()
        return row
    }

    private func changed() {
        filledByEtcetera = ledger.origins.values.count { $0 != .person }
        onChange()
    }
}
