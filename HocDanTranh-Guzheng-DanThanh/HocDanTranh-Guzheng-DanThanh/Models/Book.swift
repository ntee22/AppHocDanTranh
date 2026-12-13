import Foundation

/// A book sold inside the app. The cover and the first `previewPageCount` pages ship with the
/// app; every later page stays on the server until it is bought.
nonisolated struct Book: Identifiable, Hashable {
    let id: String
    let productID: String
    let title: String
    let pageCount: Int
    let previewPageCount: Int

    static let coTranh = Book(
        id: "co_tranh",
        productID: "book_cotranh",
        title: "Giáo trình Cổ Tranh",
        pageCount: 113,
        previewPageCount: 9
    )

    func previewURL(page: Int) -> URL? {
        guard (1...previewPageCount).contains(page) else { return nil }
        return Bundle.main.url(forResource: String(format: "preview-%03d", page), withExtension: "jpg")
    }
}

nonisolated struct BookTOCEntry: Codable, Hashable, Identifiable {
    enum Level: String, Codable { case lesson, item }
    let title: String
    let page: Int
    let level: Level

    var id: String { "\(page)-\(title)" }
}

nonisolated enum BookTOC {
    /// Pages are where each title really is; the printed contents is one page off for a few songs.
    static func bundled() -> [BookTOCEntry] {
        guard let url = Bundle.main.url(forResource: "toc", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([BookTOCEntry].self, from: data)) ?? []
    }

    static func current(in entries: [BookTOCEntry], page: Int) -> BookTOCEntry? {
        entries.last { $0.page <= page }
    }
}
