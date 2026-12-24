import EtceteraCore
import Foundation
import PDFKit

/// A folder of PDFs, read once.
struct InvoiceFolder {
    enum LoadError: LocalizedError {
        case unreadable(URL)
        case tooFewDocuments(URL, readable: Int)

        var errorDescription: String? {
            switch self {
            case .unreadable(let url): "“\(url.lastPathComponent)” can’t be opened."
            case .tooFewDocuments(let url, _): "“\(url.lastPathComponent)” doesn’t have enough readable PDFs."
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .unreadable: "Check that the folder still exists and that you can open it."
            case .tooFewDocuments(_, let readable):
                "Etcetera needs at least three PDFs with selectable text, and found \(readable). Scanned pages don’t have any."
            }
        }
    }

    nonisolated struct File: Sendable {
        let url: URL
        let source: SourceDocument
        /// Where each page's text starts, in UTF-16 units.
        let pageStarts: [Int]
    }

    private static let fewestDocuments = 3

    let url: URL
    let files: [File]
    let skippedCount: Int

    var documents: [SourceDocument] { files.map(\.source) }

    static func load(_ url: URL) async throws -> InvoiceFolder {
        let (files, skipped) = try await read(url)
        guard files.count >= fewestDocuments else {
            throw LoadError.tooFewDocuments(url, readable: files.count)
        }
        return InvoiceFolder(url: url, files: files, skippedCount: skipped)
    }

    func file(_ id: String) -> File? { files.first { $0.source.id == id } }

    @concurrent
    nonisolated private static func read(_ url: URL) async throws -> (files: [File], skipped: Int) {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        else { throw LoadError.unreadable(url) }
        let pdfs = contents.filter { $0.pathExtension.lowercased() == "pdf" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let files = pdfs.compactMap(readFile)
        return (files, pdfs.count - files.count)
    }

    nonisolated private static func readFile(_ url: URL) -> File? {
        guard let document = PDFDocument(url: url) else { return nil }
        let pages = (0..<document.pageCount).map { document.page(at: $0)?.string ?? "" }
        let text = pages.joined(separator: "\n")
        guard text.contains(where: { !$0.isWhitespace }) else { return nil }
        let starts = pages.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1.utf16.count + 1) }
        return File(
            url: url, source: SourceDocument(name: url.lastPathComponent, text: text),
            pageStarts: Array(starts.dropLast()))
    }
}

extension InvoiceFolder.File {
    /// The page a stretch of text is on, and its range in that page's own text.
    func location(of range: Range<String.Index>) -> (page: Int, range: NSRange)? {
        let whole = NSRange(range, in: source.text)
        guard let page = pageStarts.lastIndex(where: { $0 <= whole.location }) else { return nil }
        return (page, NSRange(location: whole.location - pageStarts[page], length: whole.length))
    }

    /// The reverse: a selection on a page, as a range in the document's text.
    func range(of pageRange: NSRange, onPage page: Int) -> Range<String.Index>? {
        guard pageStarts.indices.contains(page) else { return nil }
        return Range(NSRange(location: pageStarts[page] + pageRange.location, length: pageRange.length), in: source.text)
    }
}
