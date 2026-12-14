import CryptoKit
import Foundation
import Security

nonisolated enum BookPageError: Error {
    case offline
    case unavailable
}

/// Downloads the pages of a purchased book and keeps them on the device, encrypted, so the book
/// opens without a connection but its files are useless when copied off.
actor BookPageStore {
    typealias Manifest = (version: Int, pageCount: Int, toc: [BookTOCEntry], watermarkID: String)

    private struct SavedManifest: Codable {
        let version: Int
        let pageCount: Int
        let toc: [BookTOCEntry]
        let watermarkID: String
    }

    /// How long opening an already downloaded book waits to hear about a newer edition.
    private static let refreshPatience: Duration = .seconds(3)

    private let book: Book
    private let service: BookAccessService
    private let session: URLSession
    private let directory: URL
    private let key: SymmetricKey

    private var saved: SavedManifest?
    private var access: (value: BookAccess, expires: Date)?
    private var accessTask: Task<BookAccess, Error>?
    private var downloads: [Int: Task<Data, Error>] = [:]
    /// Goes up when stored pages are thrown away, so a download already under way is not written back.
    private var generation = 0

    init(book: Book, service: BookAccessService, session: URLSession, directory: URL, key: SymmetricKey) {
        self.book = book
        self.service = service
        self.session = session
        self.directory = directory
        self.key = key
    }

    // MARK: - Reading

    /// Checks for a newer edition, and falls back to what is on the device when the server
    /// cannot be reached. A refusal (refund, too many devices) is always passed on.
    func manifest() async throws -> Manifest {
        guard let local = loadSaved() else {
            _ = try await freshAccess()
            guard let saved else { throw BookPageError.unavailable }
            return tuple(saved)
        }
        let refresh = Task { _ = try await self.freshAccess() }
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    // Not cancelled with the group: a slow answer is still useful for later pages.
                    try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                        let once = OnceGate()
                        Task {
                            let result = await refresh.result
                            if once.pass() { done.resume(with: result) }
                        }
                        Task {
                            try? await Task.sleep(for: Self.refreshPatience)
                            if once.pass() { done.resume() }
                        }
                    }
                }
                try await group.waitForAll()
            }
        } catch PlaybackError.notPurchased {
            throw PlaybackError.notPurchased
        } catch PlaybackError.tooManyDevices {
            throw PlaybackError.tooManyDevices
        } catch {
            // Offline or server trouble: the copy on the device is enough.
        }
        return tuple(saved ?? local)
    }

    func imageData(page: Int) async throws -> Data {
        if let data = stored(page) { return data }
        if let running = downloads[page] { return try await running.value }
        let task = Task { try await self.download(page) }
        downloads[page] = task
        defer { if downloads[page] == task { downloads[page] = nil } }
        return try await task.value
    }

    /// The page being read first, then four ahead and two behind.
    func prefetch(around page: Int) async {
        for next in [page, page + 1, page + 2, page - 1, page + 3, page + 4, page - 2] where next >= 1 {
            if let count = loadSaved()?.pageCount, next > count { continue }
            do { _ = try await imageData(page: next) } catch { return }
        }
    }

    /// Fetches whatever is still missing, three pages at a time; stops at the first failure.
    func downloadAll() async {
        guard let count = loadSaved()?.pageCount else { return }
        var missing = (1...count).filter { !FileManager.default.fileExists(atPath: file($0).path) }[...]
        await withTaskGroup(of: Bool.self) { group in
            let addNext = { (group: inout TaskGroup<Bool>, page: Int) in
                group.addTask { (try? await self.imageData(page: page)) != nil }
            }
            for _ in 0..<3 { if let page = missing.popFirst() { addNext(&group, page) } }
            for await succeeded in group {
                guard succeeded, !Task.isCancelled else { group.cancelAll(); return }
                if let page = missing.popFirst() { addNext(&group, page) }
            }
        }
    }

    func removeAll() throws {
        forgetEverything()
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }

    // MARK: - Network

    private func download(_ page: Int) async throws -> Data {
        var links = try await currentAccess()
        var startedIn = generation
        for attempt in 0..<2 {
            guard (1...links.pageURLs.count).contains(page) else { throw BookPageError.unavailable }
            let (data, response) = try await fetch(links.pageURLs[page - 1])
            let status = (response as? HTTPURLResponse)?.statusCode ?? 200  // file URLs in DEBUG
            if status == 200, data.starts(with: [0xFF, 0xD8]) {
                if generation == startedIn { try? store(data, at: file(page), label: label(page)) }
                return data
            }
            guard status == 403, attempt == 0 else { break }
            links = try await freshAccess()
            startedIn = generation
        }
        throw BookPageError.unavailable
    }

    private func fetch(_ url: URL) async throws -> (Data, URLResponse) {
        do { return try await session.data(from: url) }
        catch { throw Self.translated(error) }
    }

    private static func translated(_ error: Error) -> Error {
        guard let urlError = error as? URLError else { return error }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost,
             .cannotFindHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
            return BookPageError.offline
        default:
            return BookPageError.unavailable
        }
    }

    private func currentAccess() async throws -> BookAccess {
        if let access, access.expires > .now { return access.value }
        return try await freshAccess()
    }

    /// Asks for new links; callers that arrive meanwhile share the same request.
    private func freshAccess() async throws -> BookAccess {
        if let accessTask { return try await accessTask.value }
        let startedIn = generation
        let task = Task { () throws -> BookAccess in
            let value: BookAccess
            do { value = try await service.access(for: book) }
            catch { throw Self.translated(error) }
            let known = loadSaved()
            var toc = known?.version == value.version ? known?.toc : nil
            if toc == nil { toc = try? JSONDecoder().decode([BookTOCEntry].self, from: await fetch(value.tocURL).0) }
            guard generation == startedIn else { throw BookPageError.unavailable }
            adopt(value, toc: toc ?? BookTOC.bundled())
            return value
        }
        accessTask = task
        defer { if accessTask == task { accessTask = nil } }
        return try await task.value
    }

    private func adopt(_ value: BookAccess, toc: [BookTOCEntry]) {
        if let old = loadSaved(), old.version != value.version {
            generation += 1
            downloads = [:]
            try? FileManager.default.removeItem(at: directory)
        }
        // A minute early, so a link does not run out halfway through a download.
        access = (value, .now.addingTimeInterval(TimeInterval(value.expiresInSeconds) - 60))
        let manifest = SavedManifest(version: value.version, pageCount: value.pageCount, toc: toc, watermarkID: value.watermarkID)
        saved = manifest
        if let json = try? JSONEncoder().encode(manifest) { try? store(json, at: manifestFile, label: "manifest") }
    }

    private func forgetEverything() {
        generation += 1
        accessTask?.cancel()
        downloads.values.forEach { $0.cancel() }
        accessTask = nil
        downloads = [:]
        access = nil
        saved = nil
    }

    // MARK: - Disk

    private var manifestFile: URL { directory.appending(path: "manifest") }
    private func file(_ page: Int) -> URL {
        directory.appending(path: "v\(saved?.version ?? 0)/" + String(format: "%03d", page))
    }
    private func label(_ page: Int) -> String { "v\(saved?.version ?? 0)/\(page)" }

    private func tuple(_ m: SavedManifest) -> Manifest { (m.version, m.pageCount, m.toc, m.watermarkID) }

    private func loadSaved() -> SavedManifest? {
        if saved == nil, let json = open(manifestFile, label: "manifest") {
            saved = try? JSONDecoder().decode(SavedManifest.self, from: json)
        }
        return saved
    }

    private func stored(_ page: Int) -> Data? {
        guard loadSaved() != nil else { return nil }
        return open(file(page), label: label(page))
    }

    /// `label` is authenticated with the data, so files cannot be swapped between pages.
    private func store(_ data: Data, at url: URL, label: String) throws {
        let sealed = try AES.GCM.seal(data, using: key, authenticating: Data(label.utf8)).combined!
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var root = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try root.setResourceValues(values)
        try sealed.write(to: url, options: .atomic)
    }

    private func open(_ url: URL, label: String) -> Data? {
        guard let sealed = try? Data(contentsOf: url) else { return nil }
        guard let box = try? AES.GCM.SealedBox(combined: sealed),
              let data = try? AES.GCM.open(box, using: key, authenticating: Data(label.utf8)) else {
            try? FileManager.default.removeItem(at: url)  // damaged: download it again
            return nil
        }
        return data
    }
}

/// Lets only the first of two racing answers through.
nonisolated private final class OnceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func pass() -> Bool {
        lock.withLock {
            defer { used = true }
            return !used
        }
    }
}

// MARK: - The app's stores

extension BookPageStore {
    @MainActor private static var stores: [String: BookPageStore] = [:]

    /// Pages must only ever reach the disk encrypted, so the system's own cache stays out of it.
    nonisolated static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    /// One store per book, so the reader and the refund check act on the same files.
    @MainActor static func shared(for book: Book) -> BookPageStore {
        if let store = stores[book.id] { return store }
        let store = BookPageStore(
            book: book,
            service: BookAccessServiceProvider.current,
            session: makeSession(),
            directory: URL.applicationSupportDirectory.appending(path: "Books/\(book.id)"),
            key: BookKeychain.key()
        )
        stores[book.id] = store
        return store
    }
}

/// The key for downloaded pages: made on first use, and never leaves this device.
enum BookKeychain {
    static func key() -> SymmetricKey {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "hocdantranh.books",
            kSecAttrAccount: "pages",
        ]
        var found: CFTypeRef?
        if SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess,
           let data = found as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        let key = SymmetricKey(size: .bits256)
        SecItemAdd(query.merging([
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData: key.withUnsafeBytes { Data($0) },
        ]) { $1 } as CFDictionary, nil)
        return key
    }
}
