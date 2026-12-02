# Folio

A tiny PDF book reader for iPhone. SwiftUI + PDFKit, no dependencies, about 1.3 MB.

- **Library** with cover thumbnails, search, and a "Continue reading" card
- **Remembers your page** in every book
- **Night mode** (inverted pages, colours kept natural) and **keep screen on**
- **Page slider** to jump anywhere
- **Three ways to add books:** the + button (Files), "Open in Folio" from any app's Share sheet, or drag PDFs onto Folio in Finder → iPhone → Files over USB

No accounts, no network, no tracking. Books live in the app's Documents/Books folder.

## Build

```bash
brew install xcodegen
xcodegen generate
open Folio.xcodeproj        # pick your iPhone and press Run
```

Tests: `xcodebuild test -scheme Folio -destination 'platform=iOS Simulator,name=iPhone 17'` (6 tests: import, duplicates, non-PDF rejection, progress save/restore, ordering, delete).
