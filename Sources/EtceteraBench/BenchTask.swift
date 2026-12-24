import Foundation

/// A spreadsheet task with known answers. See Bench/make_tasks.py.
struct BenchTask: Decodable {
    struct Document: Decodable {
        let name: String
        let text: String
    }
    struct Column: Decodable {
        let header: String
        let values: [String?]
    }
    struct UnsafeCell: Decodable {
        let document: Int
        let column: Int
    }

    let id: String
    let title: String
    let documents: [Document]
    let columns: [Column]
    let unsafe: [UnsafeCell]

    static func load(from folder: URL) throws -> [BenchTask] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { try JSONDecoder().decode(BenchTask.self, from: Data(contentsOf: $0)) }
    }
}
