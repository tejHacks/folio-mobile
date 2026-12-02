import PDFKit
import SwiftUI

struct ReaderView: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    let book: Book

    @State private var document: PDFDocument?
    @State private var page = 0
    @State private var jumpTo: Int?
    @State private var chromeVisible = true
    @AppStorage("folio.night") private var night = false
    @AppStorage("folio.keepAwake") private var keepAwake = true

    var body: some View {
        ZStack {
            (night ? Color.black : Color(.systemBackground)).ignoresSafeArea()
            if let document {
                PDFReader(document: document, startPage: library.progress[book.id]?.page ?? 0, jumpTo: $jumpTo) { index in
                    page = index
                    library.save(page: index, of: book)
                }
                .colorInvert(night)
                .ignoresSafeArea(edges: .bottom)
                .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { chromeVisible.toggle() } }
            } else {
                ContentUnavailableView("Can't open this book", systemImage: "exclamationmark.triangle")
            }
        }
        .safeAreaInset(edge: .top) { if chromeVisible { topBar } }
        .safeAreaInset(edge: .bottom) { if chromeVisible, let document { bottomBar(document) } }
        .statusBarHidden(!chromeVisible)
        .preferredColorScheme(night ? .dark : nil)
        .onAppear {
            document = PDFDocument(url: library.url(for: book))
            page = library.progress[book.id]?.page ?? 0
            if let document { library.markOpened(book, pageCount: document.pageCount) }
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            library.reload()
        }
    }

    private var topBar: some View {
        HStack(spacing: 16) {
            Button { dismiss() } label: { Image(systemName: "chevron.down").font(.headline) }
                .accessibilityLabel("Close book")
            Text(book.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer()
            Button { night.toggle() } label: { Image(systemName: night ? "sun.max" : "moon") }
                .accessibilityLabel(night ? "Day mode" : "Night mode")
            Menu {
                Toggle("Keep screen on", isOn: $keepAwake)
                    .onChange(of: keepAwake) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            } label: { Image(systemName: "ellipsis.circle") }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }

    private func bottomBar(_ document: PDFDocument) -> some View {
        let count = max(document.pageCount, 1)
        return VStack(spacing: 4) {
            if count > 1 {
                Slider(
                    value: Binding(get: { Double(page) }, set: { jumpTo = Int($0.rounded()) }),
                    in: 0...Double(count - 1)
                )
            }
            Text("Page \(page + 1) of \(count)  ·  \(Int((Double(page + 1) / Double(count)) * 100))%")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 4)
        .background(.bar)
    }
}

private extension View {
    /// Night mode: inverting a PDF page turns white paper black and black text white.
    @ViewBuilder func colorInvert(_ on: Bool) -> some View {
        if on { self.colorInvert().hueRotation(.degrees(180)) } else { self }
    }
}

/// PDFKit's PDFView in continuous vertical scroll, reporting the current page.
struct PDFReader: UIViewRepresentable {
    let document: PDFDocument
    let startPage: Int
    @Binding var jumpTo: Int?
    let onPageChange: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPageChange: onPageChange) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.document = document
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.pageShadowsEnabled = false
        view.backgroundColor = .systemBackground
        context.coordinator.observe(view)
        // Only jump when resuming; page 1 already sits correctly below the top bar.
        if startPage > 0, let page = document.page(at: min(startPage, max(document.pageCount - 1, 0))) {
            DispatchQueue.main.async { view.go(to: page) }
        }
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        guard let target = jumpTo else { return }
        if let page = document.page(at: target) { view.go(to: page) }
        DispatchQueue.main.async { jumpTo = nil }
    }

    final class Coordinator: NSObject {
        let onPageChange: (Int) -> Void
        init(onPageChange: @escaping (Int) -> Void) { self.onPageChange = onPageChange }

        func observe(_ view: PDFView) {
            NotificationCenter.default.addObserver(self, selector: #selector(changed(_:)), name: .PDFViewPageChanged, object: view)
        }

        @objc private func changed(_ note: Notification) {
            guard let view = note.object as? PDFView,
                  let page = view.currentPage,
                  let index = view.document?.index(for: page) else { return }
            onPageChange(index)
        }
    }
}
