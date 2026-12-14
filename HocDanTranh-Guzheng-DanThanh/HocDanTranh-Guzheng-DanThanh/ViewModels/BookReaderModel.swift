import Observation
import UIKit

/// Where the reader is in the book, and where each page's picture comes from.
@Observable
final class BookReaderModel {
    let book: Book
    private(set) var isOwned: Bool
    private(set) var pageCount: Int
    private(set) var toc: [BookTOCEntry] = BookTOC.bundled()
    private(set) var watermarkID: String?
    /// Why the purchased book could not be opened yet; the trial pages still can.
    private(set) var accessError: Error?

    /// The page on screen. During the trial, one past the last free page is the paywall.
    var page: Int {
        didSet { if isOwned { defaults.set(page, forKey: lastPageKey) } }
    }

    @ObservationIgnored private let store: BookPageStore
    @ObservationIgnored private let defaults: UserDefaults
    /// A page could not be fetched; the next one that can means the connection is back.
    @ObservationIgnored private var hasFailedPage = false
    private var lastPageKey: String { Self.lastPageKey(for: book) }
    static func lastPageKey(for book: Book) -> String { "book.\(book.id).lastPage" }

    var lastReadablePage: Int { isOwned ? pageCount : book.previewPageCount }
    var isOnPaywall: Bool { page > lastReadablePage }
    var currentTitle: String? { BookTOC.current(in: toc, page: page)?.title }

    init(book: Book, store: BookPageStore, isOwned: Bool, defaults: UserDefaults = .standard) {
        self.book = book
        self.store = store
        self.isOwned = isOwned
        self.defaults = defaults
        pageCount = book.pageCount
        let saved = isOwned ? defaults.integer(forKey: Self.lastPageKey(for: book)) : 1
        page = min(max(saved, 1), book.pageCount)
    }

    func jump(to target: Int) {
        page = min(max(target, 1), isOwned ? pageCount : lastReadablePage + 1)
    }

    /// After buying on the paywall, the reader goes on with the page it was hiding. When the App Store
    /// only confirms an old purchase late, it goes back to where the owner had stopped.
    func unlock() {
        guard !isOwned else { return }
        let saved = defaults.integer(forKey: lastPageKey)
        let target = isOnPaywall || saved < 1 ? page : saved
        isOwned = true
        jump(to: target)
    }

    static func pageNumber(from text: String) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces))
    }

    // MARK: - Content

    /// Opens the purchased book and then fetches the rest of it for offline reading.
    func openPurchasedBook() async {
        guard isOwned else { return }
        do {
            let manifest = try await store.manifest()
            accessError = nil
            pageCount = manifest.pageCount
            toc = manifest.toc
            watermarkID = manifest.watermarkID
            if page > pageCount { page = pageCount }
            await store.prefetch(around: page)
            await store.downloadAll()
        } catch {
            accessError = error
        }
    }

    func prefetch() async {
        guard isOwned, accessError == nil else { return }
        await store.prefetch(around: page)
    }

    /// The download stops at the first page that fails; this picks up what is still missing.
    func resumeDownload() async {
        guard isOwned, watermarkID != nil else { return }
        await store.downloadAll()
    }

    func image(for page: Int) async throws -> UIImage {
        let data: Data
        if isOwned {
            do { data = try await store.imageData(page: page) } catch {
                hasFailedPage = true
                throw error
            }
            if hasFailedPage {
                hasFailedPage = false
                Task { await resumeDownload() }
            }
        } else {
            guard let url = book.previewURL(page: page) else { throw BookPageError.unavailable }
            data = try Data(contentsOf: url)
        }
        guard let image = UIImage(data: data) else { throw BookPageError.unavailable }
        return await image.byPreparingForDisplay() ?? image
    }
}
