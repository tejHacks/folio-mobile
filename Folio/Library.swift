import Foundation
import PDFKit
import UIKit

/// One PDF in the library. Identified by its file name inside Documents/Books.
struct Book: Identifiable, Hashable {
    let fileName: String
    var id: String { fileName }
    var title: String { (fileName as NSString).deletingPathExtension }
}

/// Reading position for one book, saved between launches.
struct Progress: Codable, Equatable {
    var page: Int = 0          // zero-based
    var pageCount: Int = 0
    var lastOpened: Date = .distantPast

    var fraction: Double {
        guard pageCount > 1 else { return 0 }
        return min(1, Double(page) / Double(pageCount - 1))
    }
}

/// The book library: PDFs copied into the app's Documents/Books folder,
/// plus reading progress stored in UserDefaults. No network, no accounts.
@MainActor
final class Library: ObservableObject {
    @Published private(set) var books: [Book] = []
    @Published private(set) var progress: [String: Progress] = [:]
    @Published var lastImportError: String?

    let folder: URL
    private let defaults: UserDefaults
    private let progressKey = "folio.progress"
    private var thumbnails = NSCache<NSString, UIImage>()

    init(folder: URL? = nil, defaults: UserDefaults = .standard) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.folder = folder ?? docs.appendingPathComponent("Books", isDirectory: true)
        self.defaults = defaults
        try? FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
        if let data = defaults.data(forKey: progressKey),
           let saved = try? JSONDecoder().decode([String: Progress].self, from: data) {
            progress = saved
        }
        // PDFs dropped into the Documents root through Finder file sharing get moved into Books.
        adoptLooseFiles(in: docs)
        reload()
    }

    // MARK: Listing

    /// Most recently opened first, then newly added books alphabetically.
    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        books = files
            .filter { $0.lowercased().hasSuffix(".pdf") }
            .map(Book.init(fileName:))
            .sorted { a, b in
                let da = progress[a.id]?.lastOpened ?? .distantPast
                let db = progress[b.id]?.lastOpened ?? .distantPast
                if da != db { return da > db }
                return a.title.localizedStandardCompare(b.title) == .orderedAscending
            }
    }

    func url(for book: Book) -> URL { folder.appendingPathComponent(book.fileName) }

    // MARK: Importing

    /// Copies PDFs into the library. Security-scoped URLs from the file picker are handled.
    @discardableResult
    func importFiles(_ urls: [URL]) -> [Book] {
        var added: [Book] = []
        for source in urls {
            let scoped = source.startAccessingSecurityScopedResource()
            defer { if scoped { source.stopAccessingSecurityScopedResource() } }
            guard source.pathExtension.lowercased() == "pdf", PDFDocument(url: source) != nil else {
                lastImportError = "\(source.lastPathComponent) isn't a readable PDF."
                continue
            }
            let name = uniqueName(for: source.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: source, to: folder.appendingPathComponent(name))
                added.append(Book(fileName: name))
            } catch {
                lastImportError = "Couldn't import \(source.lastPathComponent)."
            }
        }
        reload()
        return added
    }

    /// "Book.pdf" → "Book 2.pdf" when a book with that name already exists.
    func uniqueName(for fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        var candidate = fileName
        var n = 2
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(candidate).path) {
            candidate = "\(base) \(n).pdf"
            n += 1
        }
        return candidate
    }

    private func adoptLooseFiles(in docs: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension.lowercased() == "pdf" {
            let target = folder.appendingPathComponent(uniqueName(for: file.lastPathComponent))
            try? FileManager.default.moveItem(at: file, to: target)
        }
        // Files opened from other apps land in Documents/Inbox; take ownership of those too.
        let inbox = docs.appendingPathComponent("Inbox")
        if let inboxFiles = try? FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) {
            for file in inboxFiles where file.pathExtension.lowercased() == "pdf" {
                try? FileManager.default.moveItem(at: file, to: folder.appendingPathComponent(uniqueName(for: file.lastPathComponent)))
            }
        }
    }

    // MARK: Removing

    func delete(_ book: Book) {
        try? FileManager.default.removeItem(at: url(for: book))
        progress[book.id] = nil
        thumbnails.removeObject(forKey: book.id as NSString)
        saveProgress()
        reload()
    }

    // MARK: Progress

    func markOpened(_ book: Book, pageCount: Int) {
        var p = progress[book.id] ?? Progress()
        p.pageCount = pageCount
        p.lastOpened = Date()
        progress[book.id] = p
        saveProgress()
    }

    func save(page: Int, of book: Book) {
        var p = progress[book.id] ?? Progress()
        guard p.page != page else { return }
        p.page = page
        progress[book.id] = p
        saveProgress()
    }

    private func saveProgress() {
        if let data = try? JSONEncoder().encode(progress) {
            defaults.set(data, forKey: progressKey)
        }
    }

    // MARK: Covers

    /// First page rendered as a small image, cached in memory.
    func cover(for book: Book, size: CGSize) -> UIImage? {
        let key = book.id as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }
        guard let page = PDFDocument(url: url(for: book))?.page(at: 0) else { return nil }
        let image = page.thumbnail(of: size, for: .mediaBox)
        thumbnails.setObject(image, forKey: key)
        return image
    }
}
