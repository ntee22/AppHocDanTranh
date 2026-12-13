import CryptoKit
import Foundation
import StoreKitTest
import Testing
@testable import HocDanTranh_Guzheng_DanThanh

/// Buys for real against the local StoreKit file, through the app's own PaymentManager.
@Suite(.serialized)
@MainActor
final class BookPurchaseTests {
    /// One session for the whole suite: when a session goes away it takes the local store with it.
    private static let session = Result {
        try SKTestSession(contentsOf: #require(Bundle.main.url(forResource: "DanThanhStore", withExtension: "storekit")))
    }
    private let session: SKTestSession
    private let payments = PaymentManager.shared

    init() async throws {
        session = try Self.session.get()
        session.disableDialogs = true
        session.clearTransactions()
        // The app asked the real store at launch; wait until the local one answers instead.
        for _ in 0..<50 where payments.product(for: "lifetime_all_2990k") == nil {
            await payments.loadProducts()
            try await Task.sleep(for: .milliseconds(100))
        }
        await payments.refreshEntitlements()
    }

    /// The local store needs a moment before a purchase shows up as owned.
    private func buy(_ productID: String) async throws {
        try await session.buyProduct(identifier: productID)
        for _ in 0..<50 where !payments.hasPurchased(productID) {
            await payments.refreshEntitlements()
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<50 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    @Test func theBookIsOnSale() async {
        await payments.loadProducts()
        let price = payments.product(for: "book_cotranh")?.displayPrice
        #expect(price?.contains("149") == true)
    }

    @Test func buyingTheBookUnlocksIt() async throws {
        await payments.refreshEntitlements()
        #expect(!payments.hasPurchased(Book.coTranh))
        try await buy("book_cotranh")
        #expect(payments.hasPurchased(Book.coTranh))
    }

    @Test func otherProductsDoNotUnlockTheBook() async throws {
        try await buy("lifetime_all_2990k")
        #expect(payments.hasPurchasedLifetime)
        #expect(!payments.hasPurchased(Book.coTranh))
    }

    @Test func refundLocksTheBookAndDeletesItsPages() async throws {
        let folder = URL.applicationSupportDirectory.appending(path: "Books/co_tranh")
        try await buy("book_cotranh")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data([1]).write(to: folder.appending(path: "page"))

        let transaction = try #require(session.allTransactions().first)
        try session.refundTransaction(identifier: transaction.identifier)

        #expect(await eventually { !payments.hasPurchased(Book.coTranh) })
        #expect(await eventually { !FileManager.default.fileExists(atPath: folder.path) })
    }

    @Test func missingEntitlementAloneKeepsThePages() async throws {
        let folder = URL.applicationSupportDirectory.appending(path: "Books/co_tranh")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        await payments.refreshEntitlements()
        #expect(!payments.hasPurchased(Book.coTranh))
        #expect(FileManager.default.fileExists(atPath: folder.path))
    }
}
