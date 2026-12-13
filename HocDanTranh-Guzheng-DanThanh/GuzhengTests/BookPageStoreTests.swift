import CryptoKit
import Foundation
import Testing
@testable import HocDanTranh_Guzheng_DanThanh

/// Answers page requests in memory and counts them.
nonisolated final class StubServer: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _hits: [String] = []
    nonisolated(unsafe) private static var _offline = false
    nonisolated(unsafe) private static var _forbiddenQuery: String?

    static var hits: [String] { lock.withLock { _hits } }
    static func reset() { lock.withLock { _hits = []; _offline = false; _forbiddenQuery = nil } }
    static func goOffline() { lock.withLock { _offline = true } }
    static func forbid(query: String) { lock.withLock { _forbiddenQuery = query } }

    static func pageBytes(_ path: String) -> Data {
        Data([0xFF, 0xD8, 0xFF]) + Data(repeating: 7, count: 2000) + Data(path.utf8)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let (offline, forbidden) = Self.lock.withLock { () -> (Bool, Bool) in
            Self._hits.append(url.path)
            return (Self._offline, Self._forbiddenQuery != nil && url.query == Self._forbiddenQuery)
        }
        if offline { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        let response = HTTPURLResponse(url: url, statusCode: forbidden ? 403 : 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let body = url.lastPathComponent == "toc.json"
            ? Data(#"[{"title":"Một","page":1,"level":"lesson"}]"#.utf8) : Self.pageBytes(url.path)
        client?.urlProtocol(self, didLoad: forbidden ? Data() : body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Each call returns links with a new query, like freshly signed URLs.
actor StubAccess: BookAccessService {
    private(set) var calls = 0
    var version = 1
    var error: Error?
    func set(version: Int) { self.version = version }
    func fail(with error: Error?) { self.error = error }

    func access(for book: Book) async throws -> BookAccess {
        calls += 1
        if let error { throw error }
        let link = { (name: String) in URL(string: "https://pages.test/v\(self.version)/\(name)?sig=\(self.calls)")! }
        return BookAccess(version: version, pageCount: 20,
                          pageURLs: (1...20).map { link("\($0).jpg") },
                          tocURL: link("toc.json"), watermarkID: "abcd1234", expiresInSeconds: 3600)
    }
}

@Suite(.serialized)
final class BookPageStoreTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "book-" + UUID().uuidString)
    private let key = SymmetricKey(size: .bits256)
    private let access = StubAccess()

    init() { StubServer.reset() }
    deinit { try? FileManager.default.removeItem(at: directory) }

    private func makeStore() -> BookPageStore {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        return BookPageStore(book: .coTranh, service: access, session: URLSession(configuration: config),
                             directory: directory, key: key)
    }

    private var files: [URL] {
        (FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { !$0.hasDirectoryPath }
    }
    private func hits(_ path: String) -> Int { StubServer.hits.filter { $0 == path }.count }

    @Test func downloadsOnceThenReadsFromDiskEvenAfterRelaunch() async throws {
        let first = try await makeStore().imageData(page: 3)
        let second = try await makeStore().imageData(page: 3)
        #expect(first == StubServer.pageBytes("/v1/3.jpg"))
        #expect(second == first)
        #expect(hits("/v1/3.jpg") == 1)
    }

    @Test func nothingReadableIsLeftOnDisk() async throws {
        let store = makeStore()
        _ = try await store.manifest()
        _ = try await store.imageData(page: 1)
        #expect(files.count >= 2)
        for file in files {
            let data = try Data(contentsOf: file)
            #expect(data.range(of: Data([0xFF, 0xD8, 0xFF, 7, 7, 7])) == nil)
            #expect(data.range(of: Data("abcd1234".utf8)) == nil)
        }
    }

    @Test func expiredLinkAsksForNewLinksExactlyOnce() async throws {
        StubServer.forbid(query: "sig=1")
        let data = try await makeStore().imageData(page: 2)
        #expect(data == StubServer.pageBytes("/v1/2.jpg"))
        #expect(await access.calls == 2)
    }

    @Test func truncatedFileIsDownloadedAgain() async throws {
        _ = try await makeStore().imageData(page: 4)
        for file in files where file.lastPathComponent.hasPrefix("004") {
            let data = try Data(contentsOf: file)
            try data.prefix(data.count / 2).write(to: file)
        }
        let data = try await makeStore().imageData(page: 4)
        #expect(data == StubServer.pageBytes("/v1/4.jpg"))
        #expect(hits("/v1/4.jpg") == 2)
    }

    @Test func simultaneousRequestsShareOneDownload() async throws {
        let store = makeStore()
        async let a = store.imageData(page: 5)
        async let b = store.imageData(page: 5)
        #expect(try await a == b)
        #expect(hits("/v1/5.jpg") == 1)
        #expect(await access.calls == 1)
    }

    @Test func offlineWithoutThePageSaysOffline() async throws {
        let store = makeStore()
        _ = try await store.manifest()
        StubServer.goOffline()
        await #expect(throws: BookPageError.offline) { try await store.imageData(page: 9) }
    }

    @Test func offlineOnFirstOpenSaysOffline() async {
        await access.fail(with: URLError(.notConnectedToInternet))
        let store = makeStore()
        await #expect(throws: BookPageError.offline) { try await store.manifest() }
    }

    @Test func downloadedBookOpensOffline() async throws {
        let store = makeStore()
        _ = try await store.manifest()
        await store.downloadAll()
        StubServer.goOffline()
        await access.fail(with: URLError(.notConnectedToInternet))

        let reopened = makeStore()
        let manifest = try await reopened.manifest()
        #expect(manifest.version == 1)
        #expect(manifest.pageCount == 20)
        #expect(manifest.watermarkID == "abcd1234")
        #expect(manifest.toc.map(\.title) == ["Một"])
        for page in 1...20 { #expect(try await !reopened.imageData(page: page).isEmpty) }
    }

    /// Coming back to the app after the signal dropped finishes the offline copy.
    @Test func interruptedDownloadIsFinishedLater() async throws {
        let store = makeStore()
        _ = try await store.manifest()
        let model = await BookReaderModel(book: .coTranh, store: store, isOwned: true, defaults: UserDefaults(suiteName: directory.lastPathComponent)!)
        StubServer.goOffline()
        await model.openPurchasedBook()
        #expect(await model.accessError == nil)
        StubServer.reset()
        await model.resumeDownload()
        StubServer.goOffline()
        for page in 1...20 { #expect(try await !store.imageData(page: page).isEmpty) }
    }

    @Test func newVersionReplacesTheOldPages() async throws {
        let store = makeStore()
        _ = try await store.manifest()
        _ = try await store.imageData(page: 1)
        await access.set(version: 2)
        let reopened = makeStore()
        #expect(try await reopened.manifest().version == 2)
        #expect(!files.contains { $0.path.contains("/v1/") })
        #expect(try await reopened.imageData(page: 1) == StubServer.pageBytes("/v2/1.jpg"))
    }

    @Test func refusedPurchaseIsNotHiddenByTheCache() async throws {
        _ = try await makeStore().manifest()
        await access.fail(with: PlaybackError.notPurchased)
        let store = makeStore()
        await #expect(throws: PlaybackError.notPurchased) { try await store.manifest() }
    }

    @Test func prefetchLoadsTheNeighbours() async throws {
        let store = makeStore()
        await store.prefetch(around: 10)
        let pages = Set(StubServer.hits.filter { $0.hasSuffix(".jpg") })
        #expect(pages == Set((8...14).map { "/v1/\($0).jpg" }))
    }

    @Test func pageOutsideTheBookIsRefused() async {
        let store = makeStore()
        await #expect(throws: BookPageError.unavailable) { try await store.imageData(page: 21) }
    }

    @Test func removeAllLeavesNothing() async throws {
        let store = makeStore()
        _ = try await store.manifest()
        _ = try await store.imageData(page: 1)
        try await store.removeAll()
        #expect(files.isEmpty)
    }
}
