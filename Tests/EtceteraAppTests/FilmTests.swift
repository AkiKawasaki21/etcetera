import AppKit
import EtceteraCore
import Foundation
import Testing
@testable import EtceteraApp

/// Plays the whole demo and saves it frame by frame. Run it with scripts/make_demo_gif.sh.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["ETCETERA_FILM"] != nil))
struct FilmTests {
    private let camera: DeskCamera
    private let reel = Reel()
    private var desk: Desk { camera.controller.desk }

    /// The frames so far and how long each one is on screen. They are only written at the end, to keep up.
    private final class Reel {
        var frames: [(picture: NSBitmapImageRep, seconds: Double)] = []
    }

    private static let scale = 0.8

    init() async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["ETCETERA_FILM"])
        camera = try await DeskCamera(savingTo: URL(filePath: folder), scale: Self.scale)
    }

    @Test func `films the demo`() async throws {
        try await shoot(for: 1)
        for invoice in Rehearsal.sample { try await typeByHand(invoice) }
        try await explain()
        for _ in 0..<2 {
            desk.acceptNext()
            try await shoot(for: 0.45)
        }
        while desk.suggestion != nil {
            while desk.suggestion?.rows.first?.needsAttention == false {
                desk.acceptNext()
                try await shoot(for: 0.08, settling: 0.02)
            }
            guard desk.suggestion != nil else { break }
            try await shoot(for: 1.7)
            desk.acceptNext()
        }
        try await shoot(for: 2.5)
        try develop()
    }

    /// Writes the frames, and a list of them that ffmpeg can read.
    private func develop() throws {
        var list: [String] = []
        for (index, frame) in reel.frames.enumerated() {
            try camera.save(frame.picture, as: "frame-\(1000 + index)")
            list += ["file 'frame-\(1000 + index).png'", "duration \(frame.seconds)"]
        }
        try list.joined(separator: "\n").write(
            to: camera.folder.appending(path: "frames.txt"), atomically: true, encoding: .utf8)
    }

    private func typeByHand(_ invoice: Rehearsal.Invoice) async throws {
        camera.controller.invoicesWindow.open(invoice.file)
        desk.openDocumentID = invoice.file
        for step in invoice.steps {
            camera.controller.ledgerWindow.grid.select(step.address)
            try await shoot(for: 0.3, marking: step.copied)
            desk.write(step.written, at: step.address)
            if desk.suggestion == nil { try await shoot(for: 0.2, marking: step.copied) }
        }
    }

    /// The values flying to their cells, filmed as it happens.
    private func explain() async throws {
        camera.controller.overlay.stage.flight += 1
        camera.prepare(isFlying: true)
        let windows = try camera.windows(), clock = ContinuousClock(), start = clock.now
        var last = start
        while start.duration(to: clock.now) < .seconds(1.7) {
            try await Task.sleep(for: .milliseconds(20))
            let now = clock.now
            reel.frames.append((try camera.picture(over: windows), last.duration(to: now) / .seconds(1)))
            last = now
        }
        reel.frames.append((try camera.picture(over: windows), 2.6))
    }

    private func shoot(for seconds: Double, settling: Double = 0.12, marking text: String? = nil) async throws {
        camera.prepare()
        try await Task.sleep(for: .seconds(settling))
        reel.frames.append((try camera.picture(over: camera.windows(marking: text)), seconds))
    }
}
