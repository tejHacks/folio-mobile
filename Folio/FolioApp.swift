import SwiftUI

@main
struct FolioApp: App {
    @StateObject private var library = Library()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(library)
                // "Open in Folio" from Files, Mail, Safari or the Share sheet.
                .onOpenURL { url in
                    library.importFiles([url])
                }
        }
    }
}
