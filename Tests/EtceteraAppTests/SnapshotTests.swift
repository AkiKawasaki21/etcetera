import EtceteraCore
import Foundation
import Testing
@testable import EtceteraApp

/// Draws the desk into PNGs, to look at without running the app.
/// ETCETERA_SNAPSHOTS=/some/folder swift test --filter SnapshotTests
@Suite(.enabled(if: ProcessInfo.processInfo.environment["ETCETERA_SNAPSHOTS"] != nil))
struct SnapshotTests {
    private let camera: DeskCamera
    private var desk: Desk { camera.controller.desk }

    init() async throws {
        let folder = try #require(ProcessInfo.processInfo.environment["ETCETERA_SNAPSHOTS"])
        camera = try await DeskCamera(savingTo: URL(filePath: folder))
    }

    @Test func `draws every state`() async throws {
        try await snapshot("1-start")
        for invoice in Rehearsal.sample {
            desk.openDocumentID = invoice.file
            for step in invoice.steps { desk.write(step.written, at: step.address) }
        }
        try await snapshot("2-offer")
        for name in ["3-euros", "4-missing"] {
            while desk.suggestion?.rows.first?.needsAttention == false { desk.acceptNext() }
            try await snapshot(name)
            desk.acceptNext()
        }
        while desk.suggestion != nil { desk.acceptNext() }
        try await snapshot("5-done")
    }

    private func snapshot(_ name: String) async throws {
        camera.prepare()
        try await Task.sleep(for: .milliseconds(300))
        try camera.save(camera.picture(over: camera.windows()), as: name)
    }
}
