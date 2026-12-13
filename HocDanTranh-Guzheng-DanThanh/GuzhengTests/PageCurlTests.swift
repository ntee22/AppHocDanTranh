import SwiftUI
import Testing
import UIKit
@testable import HocDanTranh_Guzheng_DanThanh

struct BookSequenceTests {
    private let phone = CGSize(width: 402, height: 874)
    private let open = CGSize(width: 900, height: 640)

    private func sequence(_ size: CGSize, last: Int = 113) -> BookSequence {
        BookSequence(layout: BookLayout(pageCount: 113, size: size), lastReadablePage: last)
    }

    @Test func singlePagesRunFromOneToTheEnd() {
        let book = sequence(phone)
        #expect(book.side(after: 5) == 6)
        #expect(book.side(before: 1) == nil)
        #expect(book.side(after: 113) == nil)
        #expect(book.content(at: 5) == .page(5))
    }

    @Test func trialEndsWithThePaywall() {
        let trial = sequence(phone, last: 9)
        #expect(trial.side(after: 9) == 10)
        #expect(trial.content(at: 10) == .paywall)
        #expect(trial.side(after: 10) == nil)
        #expect(trial.sides(showing: 50) == [10])  // a locked page leads to the paywall
    }

    @Test func spreadAlwaysHasTwoSides() {
        let full = sequence(open), trial = sequence(open, last: 9)
        #expect(full.content(at: 0) == .insideCover)
        #expect(full.sides(showing: 1) == [0, 1])
        #expect(full.sides(showing: 51) == [50, 51])
        #expect(full.sides(showing: 113) == [112, 113])
        #expect(trial.sides(showing: 10) == [10, 11])
        #expect(trial.content(at: 11) == .insideCover)
        #expect(trial.side(after: 11) == nil)
    }
}

@MainActor
struct PageCurlControllerTests {
    private let phone = CGSize(width: 402, height: 874)
    private let open = CGSize(width: 900, height: 640)

    private func makeReader(_ size: CGSize, page: Int, last: Int = 113) -> (PageCurlController, UIWindow) {
        let reader = PageCurlController(pageCount: 113, loadPage: { _ in UIImage() }, paywall: { AnyView(Text("mua")) })
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = reader
        window.isHidden = false
        reader.show(page: page, layout: BookLayout(pageCount: 113, size: size), lastReadablePage: last, watermarkID: nil, animated: false)
        return (reader, window)
    }

    @Test func lastOfSeveralJumpsWins() async throws {
        let (reader, window) = makeReader(phone, page: 1)
        let layout = BookLayout(pageCount: 113, size: phone)
        for page in [50, 60, 80] {
            reader.show(page: page, layout: layout, lastReadablePage: 113, watermarkID: nil, animated: true)
        }
        for _ in 0..<60 where reader.visibleSides != [80] { try await Task.sleep(for: .milliseconds(100)) }
        #expect(reader.visibleSides == [80])
        _ = window
    }

    /// Two quick swipes overlap: the first one ending must not let a jump cut into the second.
    @Test func jumpWaitsForEveryOverlappingTurn() async throws {
        let (reader, window) = makeReader(phone, page: 1)
        let pages = try #require(reader.children.first as? UIPageViewController)
        reader.pageViewController(pages, willTransitionTo: [])
        reader.pageViewController(pages, willTransitionTo: [])
        reader.show(page: 30, layout: BookLayout(pageCount: 113, size: phone), lastReadablePage: 113, watermarkID: nil, animated: false)
        reader.pageViewController(pages, didFinishAnimating: true, previousViewControllers: [], transitionCompleted: false)
        try await Task.sleep(for: .milliseconds(300))
        #expect(reader.visibleSides == [1])
        reader.pageViewController(pages, didFinishAnimating: true, previousViewControllers: [], transitionCompleted: false)
        #expect(reader.visibleSides == [1])  // never from inside the callback
        for _ in 0..<60 where reader.visibleSides != [30] { try await Task.sleep(for: .milliseconds(100)) }
        #expect(reader.visibleSides == [30])
        _ = window
    }

    @Test func unfoldingKeepsTheCurrentPage() {
        let (reader, window) = makeReader(phone, page: 51)
        #expect(reader.visibleSides == [51])
        reader.show(page: 51, layout: BookLayout(pageCount: 113, size: open), lastReadablePage: 113, watermarkID: nil, animated: true)
        #expect(reader.visibleSides == [50, 51])
        _ = window
    }

    @Test func buyingWhileOnThePaywallOpensTheNextPage() {
        let (reader, window) = makeReader(phone, page: 10, last: 9)
        #expect(reader.visibleContents == [.paywall])
        reader.show(page: 10, layout: BookLayout(pageCount: 113, size: phone), lastReadablePage: 113, watermarkID: "ab", animated: true)
        #expect(reader.visibleContents == [.page(10)])
        _ = window
    }
}

@MainActor
struct SecureContainerTests {
    @Test func secureLayerExistsOnThisSystem() {
        #expect(SecureLayer.make() != nil)
    }
}
