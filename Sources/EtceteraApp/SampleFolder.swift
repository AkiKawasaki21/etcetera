import Foundation

/// The 40 invoices that come with the demo.
enum SampleFolder {
    /// Inside the app, or in the project when it is run from the command line.
    static let url: URL? = [
        Bundle.main.resourceURL?.appending(path: "Invoices"),
        URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "Samples/Invoices"),
    ].compactMap(\.self).first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
}
