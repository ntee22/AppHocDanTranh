import Testing
import UIKit
@testable import HocDanTranh_Guzheng_DanThanh

struct BookTOCTests {
    private let toc = BookTOC.bundled()

    @Test func pagesAreInOrderAndInsideTheBook() {
        #expect(toc.count > 80)
        #expect(toc.allSatisfy { (1...Book.coTranh.pageCount).contains($0.page) })
        #expect(zip(toc, toc.dropFirst()).allSatisfy { $0.page <= $1.page })
    }

    @Test(arguments: [("(1) Hoa", 10), ("Happy Birthday", 40), ("Đại Ngư", 70), ("(17) Trăng lặng phía tây con sông", 107)])
    func entriesPointAtThePageThatCarriesTheTitle(title: String, page: Int) {
        #expect(toc.first { $0.title == title }?.page == page)
    }

    @Test func lessonsFollowThePrintedBook() {
        let lessons = toc.filter { $0.level == .lesson }
        #expect(lessons.count == 13)  // the printed book goes from lesson 9 to lesson 11
        #expect(lessons.first { $0.title.hasPrefix("Bài học thứ 11") }?.page == 84)
        #expect(!toc.contains { $0.title.hasPrefix("Bài học thứ 10") })
    }

    @Test func currentEntryIsTheLastOneStartedByThatPage() {
        #expect(BookTOC.current(in: toc, page: 71)?.title == "Đại Ngư")
        #expect(BookTOC.current(in: [], page: 71) == nil)
    }

    @Test func coverAndTrialPagesShipWithTheApp() {
        #expect(UIImage(named: "BookCover") != nil)
        for page in 1...Book.coTranh.previewPageCount {
            #expect(Book.coTranh.previewURL(page: page) != nil)
        }
        #expect(Book.coTranh.previewURL(page: 10) == nil)
    }
}
