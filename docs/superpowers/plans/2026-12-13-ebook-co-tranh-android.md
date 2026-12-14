# Giáo trình Cổ Tranh on Android — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Sell and read the book "Giáo trình Cổ Tranh" inside the Android app, with the same rules as iOS 1.5.0.

**Architecture:** A pure Kotlin core (`data/book`: book, contents, layout, page store, access service) ported from the iOS files of branch `feat/ebook-co-tranh`, and a Compose reader (`ui/book`) with a 3D leaf turn around the spine. The server (`getBookAccess`, already deployed) checks the Google Play purchase token and returns signed R2 links.

**Tech Stack:** Kotlin, Jetpack Compose, Play Billing, telephoto zoomable, javax.crypto AES-GCM with an Android Keystore key, Robolectric + JUnit.

**Spec:** `docs/superpowers/specs/2026-12-13-ebook-co-tranh-design.md` on branch `feat/ebook-co-tranh` (iOS), plus the Android design the owner approved on 13/12/2026, summarised here:

- Book card at the top of the Sheet tab: tilted cover, "Đọc thử" / "Đọc tiếp · trang N" / "Đọc sách", and "Mua · <Play price>".
- The page turns in 3D around the spine, following the finger. Zoom, contents, page scrubber and jump to page as on iOS.
- Open fold or landscape tablet: two facing pages, one leaf turns at a time; odd pages on the right, page 1 faces the inside cover.
- Trial pages 1–9 ship in the app; page 10 in the trial is the paywall.
- Bought: up to 3 devices, faint 8-character tag on paid pages, pages downloaded encrypted for offline reading.
- Screen capture: the whole reader is `FLAG_SECURE` (captures come out black), trial pages included. No long-press save, share or drag.
- An iOS purchase does not open the book on Android; the paywall says so.

## Global Constraints

- Product ID `book_cotranh`; book id `co_tranh`; 113 pages; preview 9 pages.
- Server call: POST `https://asia-southeast1-apphocdantranh.cloudfunctions.net/getBookAccess`, body `{"data":{"platform":"android","bookId":"co_tranh","signedTransaction":<purchase token>,"deviceId":<ANDROID_ID>}}`; result fields `version, pageCount, pageURLs, tocURL, watermarkID, expiresInSeconds`. Errors: `RESOURCE_EXHAUSTED` → too many devices, `PERMISSION_DENIED`/`UNAUTHENTICATED` → not purchased.
- The repository is public: only the cover, pages 1–9 and `toc.json` may be committed. No R2 key, account ID or paid page.
- Pages reach the disk only encrypted, under `noBackupFilesDir/books/co_tranh`, never in the HTTP cache.
- Vietnamese and English strings, as the rest of the app.
- Version 1.5.0, versionCode 7.

## Review Focus

1. Refund or Play no longer reports the book: the reader goes back to the trial and the stored pages are deleted.
2. Opening the bought book offline after it was downloaded once: it opens from the device, no error.
3. A page link expires (HTTP 403) during a long read: new links are fetched once and the page loads.
4. Zoomed in, a horizontal drag pans the page and never turns it.
5. Folding or rotating keeps the same page on screen (spread ↔ single).

---

### Task 1: Book core (model, contents, layout)

**Files:** Create `data/book/Book.kt`, `data/book/BookLayout.kt`; Test `test/.../data/book/BookLayoutTest.kt`, `BookTocTest.kt`.

**Produces:** `Book(id, productId, title, pageCount, previewPageCount)`, `Book.CO_TRANH`; `TocEntry(title, page, level)`, `BookToc.parse(json): List<TocEntry>`, `BookToc.current(entries, page)`; `BookLayout(pageCount, isSpread).visiblePages(page)`, `clamp`; `BookSequence(layout, lastReadablePage)` with `content(side)`, `sideAfter`, `sideBefore`, `sides(showing)` — same rules as iOS `BookLayout.swift`.

Tests (port of iOS `BookLayoutTests`, `BookTOCTests`): spread at page 51 shows 50|51; page 1 in a spread shows inside cover|1; trial sequence ends at paywall side 10; owned sequence ends at 113 (spread ends at 112|113); `current` picks the last entry at or before the page; bad JSON → empty list.

### Task 2: Page store and access service

**Files:** Create `data/book/BookAccessService.kt`, `data/book/BookPageStore.kt`, `data/book/PageCipher.kt`; Test `BookPageStoreTest.kt`.

**Produces:** `BookAccess`; `interface BookAccessService { suspend fun access(book): BookAccess }` (`RemoteBookAccessService`, debug `MockBookAccessService` reading `filesDir/book-pages` or drawing numbered pages); `BookPageException(kind: OFFLINE|UNAVAILABLE)`; `PlaybackException` reused for refusals; `BookPageStore(book, service, fetcher, dir, cipher)` with `manifest()`, `imageData(page)`, `prefetch(around)`, `downloadAll()`, `removeAll()`, `hasDownloads()`; `PageCipher` (AES-GCM, label as AAD) with `KeystorePageCipher` and a test cipher.

Tests (port of iOS `BookPageStoreTests`): pages stored encrypted (file bytes ≠ JPEG); second read comes from disk without network; 403 → fresh links once → success; offline with a saved manifest returns it; refusal (`NOT_PURCHASED`) passes through even with a saved manifest; a new edition deletes old pages; damaged file is downloaded again; `removeAll` deletes everything.

### Task 3: Billing and reader model

**Files:** Modify `data/billing/BillingProducts.kt`; Create `ui/book/BookReaderModel.kt`; Test `BookReaderModelTest.kt`.

**Produces:** `BillingProducts.BOOK_CO_TRANH`; `BookReaderModel(book, store, isOwned, prefs)` with `page`, `jump`, `unlock`, `pageNumber(text)`, `openPurchasedBook()`, `image(page)`, `lastReadablePage`, `isOnPaywall`, `currentTitle`, `accessError`, `watermarkId`.

Tests (port of iOS `BookReaderModelTests`): trial starts at page 1; owned resumes at the saved page; jump clamps to paywall side in the trial; unlock on the paywall stays on the page it hid; unlock elsewhere returns to the saved page; `pageNumber(" 12 ")` = 12.

### Task 4: Reader screen

**Files:** Create `ui/book/BookReaderScreen.kt`, `ui/book/PageFlipper.kt`, `ui/book/BookPaywallPage.kt`, `ui/book/BookTocSheet.kt`, `ui/book/BookWatermark.kt`; Modify `ui/Destinations.kt`, `ui/MainScaffold.kt`, strings.

Leaf turn: progress `p` 0→1 driven by horizontal drag; front of the leaf rotates `-180·p` around the spine while `p < .5`, the back side rotates `180·(1−p)` from the other side after; spine shading; fling or release past half completes the turn. Single page: the page swings around its left edge over the next one. Bars toggle on tap. `FLAG_SECURE` while the reader is open. Watermark: 4×2 tag grid, black 12 %, −30°.

### Task 5: Sheet tab card and purchase

**Files:** Create `ui/book/BookHeroCard.kt`; Modify `ui/sheet/SheetScreen.kt`, `MainActivity.kt` (refund cleanup), strings; version bump.

### Task 6: Verify on emulators and the Fold, then release build

Phone emulator: card, trial, paywall, contents, jump, zoom. Fold emulator: spread, leaf turn, fold while reading. `./gradlew testDebugUnitTest bundleRelease`.
