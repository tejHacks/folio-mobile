import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var library: Library
    @State private var importing = false
    @State private var reading: Book?
    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 150), spacing: 18)]

    private var shown: [Book] {
        query.isEmpty ? library.books : library.books.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if library.books.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        if let current = library.books.first, let p = library.progress[current.id], p.lastOpened != .distantPast, query.isEmpty {
                            continueCard(current, p)
                        }
                        LazyVGrid(columns: columns, spacing: 22) {
                            ForEach(shown) { book in
                                Button { reading = book } label: { BookCell(book: book) }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(role: .destructive) { library.delete(book) } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 32)
                    }
                    .searchable(text: $query, prompt: "Search your books")
                }
            }
            .navigationTitle("Folio")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { importing = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add books")
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { library.importFiles(urls) }
            }
            .fullScreenCover(item: $reading) { book in
                ReaderView(book: book)
            }
            .alert("Import problem", isPresented: Binding(
                get: { library.lastImportError != nil },
                set: { if !$0 { library.lastImportError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(library.lastImportError ?? "")
            }
            .onAppear {
                // For screenshots and quick checks: `-openFirstBook` launches straight into the most recent book.
                if ProcessInfo.processInfo.arguments.contains("-openFirstBook") { reading = library.books.first }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                library.reload() // picks up books added through Finder while the app was in the background
            }
        }
    }

    private func continueCard(_ book: Book, _ p: Progress) -> some View {
        Button { reading = book } label: {
            HStack(spacing: 14) {
                Cover(book: book).frame(width: 52, height: 72)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Continue reading").font(.caption).foregroundStyle(.secondary)
                    Text(book.title).font(.headline).lineLimit(2)
                    ProgressView(value: p.fraction).tint(.accentColor)
                    Text("Page \(p.page + 1) of \(max(p.pageCount, 1))").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "books.vertical").font(.system(size: 48)).foregroundStyle(.secondary)
            Text("No books yet").font(.title3.bold())
            Text("Tap + to add PDFs from Files, open a PDF in Folio from any app, or drag PDFs into Folio from your Mac in Finder.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button { importing = true } label: { Label("Add books", systemImage: "plus") }
                .buttonStyle(.borderedProminent)
        }
    }
}

struct BookCell: View {
    @EnvironmentObject private var library: Library
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Cover(book: book)
                .aspectRatio(0.7, contentMode: .fit)
                .overlay(alignment: .bottom) {
                    if let p = library.progress[book.id], p.fraction > 0 {
                        GeometryReader { g in
                            Rectangle().fill(Color.accentColor).frame(width: g.size.width * p.fraction, height: 3)
                        }
                        .frame(height: 3)
                    }
                }
            Text(book.title).font(.caption).lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }
}

struct Cover: View {
    @EnvironmentObject private var library: Library
    let book: Book
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Color(.secondarySystemBackground))
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "doc.richtext").foregroundStyle(.secondary)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
        .task(id: book.id) {
            image = library.cover(for: book, size: CGSize(width: 240, height: 340))
        }
    }
}
