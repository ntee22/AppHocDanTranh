import Foundation
import UIKit

/// What the server hands out for a purchased book: short-lived links to every page.
nonisolated struct BookAccess: Codable, Sendable {
    let version: Int
    let pageCount: Int
    let pageURLs: [URL]
    let tocURL: URL
    /// Anonymous, per-purchase tag drawn over paid pages so a leak can be traced.
    let watermarkID: String
    let expiresInSeconds: Int
}

/// Throws `PlaybackError` when refused, `URLError` when the server cannot be reached.
nonisolated protocol BookAccessService: Sendable {
    func access(for book: Book) async throws -> BookAccess
}

struct RemoteBookAccessService: BookAccessService {
    func access(for book: Book) async throws -> BookAccess {
        try await PurchaseBackend.call("getBookAccess", productID: book.productID, ["bookId": book.id])
    }
}

#if DEBUG
/// Draws numbered stand-in pages, because the real ones are not in this (public) repository.
/// To read the real scans, launch with `-bookPages <folder of 001.jpg …>`; on a real device copy
/// them into the app's `Documents/book-pages` instead.
struct MockBookAccessService: BookAccessService {
    func access(for book: Book) async throws -> BookAccess {
        let folder: URL
        if let path = UserDefaults.standard.string(forKey: "bookPages") {
            folder = URL(filePath: path)
        } else if case let copied = URL.documentsDirectory.appending(path: "book-pages"),
                  FileManager.default.fileExists(atPath: copied.appending(path: "001.jpg").path) {
            folder = copied
        } else {
            folder = URL.temporaryDirectory.appending(path: "mock-\(book.id)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for page in 1...book.pageCount { try Self.draw(page, in: folder) }
        }
        return BookAccess(
            version: 1, pageCount: book.pageCount,
            pageURLs: (1...book.pageCount).map { folder.appending(path: Self.name($0)) },
            tocURL: folder.appending(path: "toc.json"),
            watermarkID: "00c0ffee", expiresInSeconds: 3600
        )
    }

    private static func name(_ page: Int) -> String { String(format: "%03d.jpg", page) }

    private static func draw(_ page: Int, in folder: URL) throws {
        let file = folder.appending(path: name(page))
        guard !FileManager.default.fileExists(atPath: file.path) else { return }
        let size = CGSize(width: 850, height: 1202)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        try UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.7) { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            ("\(page)" as NSString).draw(
                at: CGPoint(x: 90, y: 90),
                withAttributes: [.font: UIFont.systemFont(ofSize: 220, weight: .light), .foregroundColor: UIColor.darkGray]
            )
        }.write(to: file)
    }
}
#endif

enum BookAccessServiceProvider {
    /// Same rule as `PlaybackServiceProvider`: DEBUG uses the mock unless `-remotePlayback` is passed.
    static var current: BookAccessService {
        #if DEBUG
        if !ProcessInfo.processInfo.arguments.contains("-remotePlayback") { return MockBookAccessService() }
        #endif
        return RemoteBookAccessService()
    }
}
