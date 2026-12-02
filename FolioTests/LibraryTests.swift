import PDFKit
import XCTest
@testable import Folio

@MainActor
final class LibraryTests: XCTestCase {
    private var folder: URL!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defaults = UserDefaults(suiteName: UUID().uuidString)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Writes a small real PDF with `pages` blank pages.
    private func makePDF(named name: String, pages: Int = 3) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 300))
        try! renderer.writePDF(to: url) { ctx in
            for i in 0..<pages {
                ctx.beginPage()
                ("Page \(i + 1)" as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: nil)
            }
        }
        return url
    }

    func testImportCopiesPDFIntoLibrary() {
        let library = Library(folder: folder, defaults: defaults)
        library.importFiles([makePDF(named: "Atomic Habits.pdf")])
        XCTAssertEqual(library.books.map(\.title), ["Atomic Habits"])
        XCTAssertNotNil(PDFDocument(url: library.url(for: library.books[0])))
    }

    func testDuplicateNamesGetANumber() {
        let library = Library(folder: folder, defaults: defaults)
        let pdf = makePDF(named: "Book.pdf")
        library.importFiles([pdf])
        library.importFiles([pdf])
        XCTAssertEqual(Set(library.books.map(\.fileName)), ["Book.pdf", "Book 2.pdf"])
    }

    func testRejectsFilesThatAreNotPDFs() {
        let library = Library(folder: folder, defaults: defaults)
        let fake = FileManager.default.temporaryDirectory.appendingPathComponent("notes.pdf")
        try! "not a pdf".write(to: fake, atomically: true, encoding: .utf8)
        library.importFiles([fake])
        XCTAssertTrue(library.books.isEmpty)
        XCTAssertNotNil(library.lastImportError)
    }

    func testProgressIsSavedAndRestored() {
        let library = Library(folder: folder, defaults: defaults)
        library.importFiles([makePDF(named: "Novel.pdf", pages: 10)])
        let book = library.books[0]
        library.markOpened(book, pageCount: 10)
        library.save(page: 6, of: book)

        let reopened = Library(folder: folder, defaults: defaults)
        XCTAssertEqual(reopened.progress[book.id]?.page, 6)
        XCTAssertEqual(reopened.progress[book.id]?.pageCount, 10)
        XCTAssertEqual(reopened.progress[book.id]!.fraction, 6.0 / 9.0, accuracy: 0.001)
    }

    func testRecentlyOpenedBookComesFirst() {
        let library = Library(folder: folder, defaults: defaults)
        library.importFiles([makePDF(named: "A.pdf"), makePDF(named: "B.pdf")])
        let b = library.books.first { $0.title == "B" }!
        library.markOpened(b, pageCount: 3)
        library.reload()
        XCTAssertEqual(library.books.first?.title, "B")
    }

    func testDeleteRemovesFileAndProgress() {
        let library = Library(folder: folder, defaults: defaults)
        library.importFiles([makePDF(named: "Gone.pdf")])
        let book = library.books[0]
        library.markOpened(book, pageCount: 3)
        library.delete(book)
        XCTAssertTrue(library.books.isEmpty)
        XCTAssertNil(library.progress[book.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.url(for: book).path))
    }
}
