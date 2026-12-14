import CoreGraphics
import Testing
@testable import HocDanTranh_Guzheng_DanThanh

struct BookLayoutTests {
    private let phone = BookLayout(pageCount: 113, size: CGSize(width: 402, height: 874))
    private let open = BookLayout(pageCount: 113, size: CGSize(width: 900, height: 640))

    @Test func phoneShowsOnePage() {
        #expect(phone.visiblePages(at: 5) == [5])
    }

    @Test func wideScreenShowsTwoPagesWithOddOnTheRight() {
        #expect(open.visiblePages(at: 1) == [nil, 1])
        #expect(open.visiblePages(at: 2) == [2, 3])
        #expect(open.visiblePages(at: 3) == [2, 3])
        #expect(open.visiblePages(at: 113) == [112, 113])
    }

    @Test func evenLastPageLeavesTheRightSideEmpty() {
        let trial = BookLayout(pageCount: 10, size: CGSize(width: 900, height: 640))
        #expect(trial.visiblePages(at: 10) == [10, nil])
    }

    @Test func portraitTabletAndLowLandscapePhoneRule() {
        #expect(!BookLayout(pageCount: 113, size: CGSize(width: 820, height: 1180)).isSpread)
        #expect(!BookLayout(pageCount: 113, size: CGSize(width: 599, height: 400)).isSpread)
        #expect(BookLayout(pageCount: 113, size: CGSize(width: 600, height: 400)).isSpread)
    }

    @Test func clampKeepsThePageInsideTheBook() {
        #expect(open.clamp(0) == 1)
        #expect(BookLayout(pageCount: 90, size: CGSize(width: 402, height: 874)).clamp(100) == 90)
    }

    @Test func narrowScreensTrimTheWhiteMargins() {
        let scan: CGFloat = 1700.0 / 2404.0
        // An outer Duo screen or a phone: the page is limited by width, so the margins go.
        #expect(PageMargins.trims(in: CGSize(width: 402, height: 874), isSpread: false, scanAspect: scan))
        // Room for the whole page at full height, or two pages: keep the margins.
        #expect(!PageMargins.trims(in: CGSize(width: 600, height: 700), isSpread: false, scanAspect: scan))
        #expect(!PageMargins.trims(in: CGSize(width: 900, height: 640), isSpread: true, scanAspect: scan))
        // The trimmed page is a little narrower for its height than the scan.
        #expect(abs(PageMargins.trimmedAspect(scan) - 0.676) < 0.01)
    }
}
