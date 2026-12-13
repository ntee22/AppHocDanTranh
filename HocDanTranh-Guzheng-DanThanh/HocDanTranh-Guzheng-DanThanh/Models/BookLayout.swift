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
