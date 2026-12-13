import CoreGraphics

/// Which pages are on screen: one on a phone, two facing pages on an open fold or a landscape
/// iPad. As in a printed book, odd pages are on the right and page 1 faces the inside cover.
struct BookLayout: Equatable {
    let pageCount: Int
    let isSpread: Bool

    init(pageCount: Int, size: CGSize) {
        self.pageCount = pageCount
        isSpread = size.width >= WideLayout.twoPaneMinWidth && size.width > size.height
    }

    /// `nil` is a side with no page: the inside of the cover, or past the last page.
    func visiblePages(at page: Int) -> [Int?] {
        let page = clamp(page)
        guard isSpread else { return [page] }
        let left = page - page % 2
        return [left, left + 1].map { (1...pageCount).contains($0) ? $0 : nil }
    }

    func clamp(_ page: Int) -> Int { min(max(page, 1), pageCount) }
}

enum BookPageContent: Equatable {
    /// A side with no page: the inside of the cover, or the blank side after the end.
    case insideCover
    case page(Int)
    case paywall
}

/// The order of the sides of the book. A side has the same number as its page; side 0 is the
/// inside of the cover, and in the trial the side after the last free page is the paywall.
struct BookSequence: Equatable {
    let layout: BookLayout
    /// Last page this reader may open; less than the page count during the trial.
    let lastReadablePage: Int

    private var isTrial: Bool { lastReadablePage < layout.pageCount }
    private var lastSide: Int {
        let last = isTrial ? lastReadablePage + 1 : layout.pageCount
        return layout.isSpread && last % 2 == 0 ? last + 1 : last
    }
    private var firstSide: Int { layout.isSpread ? 0 : 1 }

    func content(at side: Int) -> BookPageContent {
        if (1...lastReadablePage).contains(side) { return .page(side) }
        return isTrial && side == lastReadablePage + 1 ? .paywall : .insideCover
    }

    func side(after side: Int) -> Int? { side < lastSide ? side + 1 : nil }
    func side(before side: Int) -> Int? { side > firstSide ? side - 1 : nil }

    /// The sides on screen when the book is open at `page`; a locked page leads to the paywall.
    func sides(showing page: Int) -> [Int] {
        let side = min(layout.clamp(page), isTrial ? lastReadablePage + 1 : layout.pageCount)
        guard layout.isSpread else { return [side] }
        let left = side - side % 2
        return [left, left + 1]
    }
}
