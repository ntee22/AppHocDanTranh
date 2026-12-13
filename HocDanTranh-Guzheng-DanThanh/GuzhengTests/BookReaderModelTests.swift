import CryptoKit
import Foundation
import Testing
@testable import HocDanTranh_Guzheng_DanThanh

@MainActor
final class BookReaderModelTests {
    private let suite = "reader-" + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private let key = "book.co_tranh.lastPage"
    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func makeModel(owned: Bool, book: Book = .coTranh) -> BookReaderModel {
        let store = BookPageStore(book: book, service: StubAccess(), session: .shared,
                                  directory: URL.temporaryDirectory.appending(path: suite), key: SymmetricKey(size: .bits256))
        return BookReaderModel(book: book, store: store, isOwned: owned, defaults: defaults)
    }

    @Test func reopensAtTheLastPage() {
        makeModel(owned: true).page = 42
        #expect(makeModel(owned: true).page == 42)
    }

    @Test func jumpStaysInsideTheBook() {
        let model = makeModel(owned: true)
        model.jump(to: 500)
        #expect(model.page == 113)
        model.jump(to: -3)
        #expect(model.page == 1)
    }

    @Test func trialJumpToALockedPageLandsOnThePaywall() {
        let model = makeModel(owned: false)
        #expect(model.lastReadablePage == 9)
        model.jump(to: 50)
        #expect(model.page == 10)
        #expect(model.isOnPaywall)
    }

    @Test func savedPageBeyondAShorterBookIsClamped() {
        defaults.set(100, forKey: key)
        let short = Book(id: "co_tranh", productID: "book_cotranh", title: "", pageCount: 90, previewPageCount: 9)
        #expect(makeModel(owned: true, book: short).page == 90)
    }

    @Test func trialNeverTouchesTheOwnersPlace() {
        defaults.set(77, forKey: key)
        let trial = makeModel(owned: false)
        #expect(trial.page == 1)
        trial.page = 5
        #expect(defaults.integer(forKey: key) == 77)
    }

    @Test func buyingContinuesAtTheFirstLockedPage() {
        let model = makeModel(owned: false)
        model.jump(to: 50)
        model.unlock()
        #expect(model.page == 10)
        #expect(!model.isOnPaywall)
        #expect(model.lastReadablePage == 113)
        #expect(defaults.integer(forKey: key) == 10)
    }

    /// The App Store can confirm an old purchase a moment after the trial was opened.
    @Test func lateOwnershipReturnsToTheSavedPage() {
        defaults.set(57, forKey: key)
        let model = makeModel(owned: false)
        model.jump(to: 4)
        model.unlock()
        #expect(model.page == 57)
        #expect(defaults.integer(forKey: key) == 57)
    }

    @Test func refusalIsNamedEvenRightAfterUnlocking() {
        let limit = BookText.openingMessage(for: PlaybackError.tooManyDevices, justBought: true)
        #expect(limit == BookText.message(for: PlaybackError.tooManyDevices))
        let refused = BookText.openingMessage(for: PlaybackError.notPurchased, justBought: true)
        #expect(refused == BookText.message(for: PlaybackError.notPurchased))
        let offline = BookText.openingMessage(for: BookPageError.offline, justBought: true)
        #expect(offline != BookText.openingMessage(for: BookPageError.offline, justBought: false))
    }

    @Test func titleNamesTheCurrentSong() {
        let model = makeModel(owned: true)
        model.page = 71
        #expect(model.currentTitle == "Đại Ngư")
    }

    @Test func trialPagesComeFromTheApp() async throws {
        let image = try await makeModel(owned: false).image(for: 3)
        #expect(image.size.width > 1000)
    }

    @Test func typedPageNumberIsChecked() {
        #expect(BookReaderModel.pageNumber(from: " 45 ") == 45)
        #expect(BookReaderModel.pageNumber(from: "abc") == nil)
        #expect(BookReaderModel.pageNumber(from: "") == nil)
    }
}
