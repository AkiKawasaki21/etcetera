import Foundation

/// Tells a tap of Tab from a hold. A tap acts at once; holding on carries on with the rest.
struct TabPress {
    enum Action: Equatable { case acceptOne, runRest, stop }

    static let holdDelay: TimeInterval = 0.38

    private enum Phase: Equatable { case idle, pressed(at: TimeInterval), running }

    private var phase = Phase.idle

    var isDown: Bool { phase != .idle }

    /// Key repeat sends many of these while the key is held. Only the first one counts.
    mutating func down(at time: TimeInterval, isRepeat: Bool) -> Action? {
        guard phase == .idle, !isRepeat else { return nil }
        phase = .pressed(at: time)
        return .acceptOne
    }

    mutating func tick(at time: TimeInterval) -> Action? {
        guard case .pressed(let start) = phase, time - start >= Self.holdDelay else { return nil }
        phase = .running
        return .runRest
    }

    mutating func up() -> Action? {
        defer { phase = .idle }
        return phase == .running ? .stop : nil
    }
}
