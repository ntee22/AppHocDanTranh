//
//  PaymentManager.swift
//  Dan Thanh Guzheng
//
//  Manages in-app purchases using StoreKit 2
//

import Foundation
import StoreKit
import Combine

// MARK: - Product IDs

enum IAPProductID {
    // Khóa học cơ bản
    static let courseBasic         = "course_basic_1490k"

    // Bài hát - Combo (Video + Sheet)
    static let songDiVangCombo     = "song_divang_combo_150k"
    static let songLyNguaCombo     = "song_lynguao_combo_150k"

    // Bài hát - Sheet only
    static let songDiVangSheet     = "song_divang_sheet_100k"
    static let songLyNguaSheet     = "song_lynguao_sheet_100k"

    // Bài hát - Video only
    static let songDiVangVideo     = "song_divang_video_80k"
    static let songLyNguaVideo     = "song_lynguao_video_80k"

    // Bundles
    static let bundle5Songs        = "bundle_5songs_600k"
    static let bundle10Songs       = "bundle_10songs_1000k"
    static let bundle20Songs       = "bundle_20songs_1800k"

    // Lifetime
    static let lifetimeAll         = "lifetime_all_2990k"
    // Premium song tutorial (full video + beat) — 299.000 ₫
    static let songSuThanhHoaCombo = "song_suthanhhoa_combo"
    // E-book "Giáo trình Cổ Tranh" — 149.000 ₫, sold on its own
    static let bookCoTranh         = "book_cotranh"

    /// All product IDs to fetch from App Store
    static let all: [String] = [
        courseBasic,
        songDiVangCombo, songLyNguaCombo,
        songDiVangSheet, songLyNguaSheet,
        songDiVangVideo, songLyNguaVideo,
        bundle5Songs, bundle10Songs, bundle20Songs,
        lifetimeAll,
        songSuThanhHoaCombo,
        bookCoTranh
    ]
}

// MARK: - IAPManager

/// Manager responsible for handling all in-app purchases (StoreKit 2)
@MainActor
class PaymentManager: ObservableObject {

    static let shared = PaymentManager()

    // MARK: - Published Properties

    @Published var products: [Product] = []
    @Published var purchasedProductIDs = Set<String>()
    @Published var isProcessing = false
    @Published var isLoadingProducts = false
    #if DEBUG
    /// Debug only: pretend premium songs are locked again so the pre-purchase UI and the
    /// purchase animation can be tested without clearing StoreKit transactions.
    @Published var debugForceLocked = false
    #endif
    /// True after a product fetch that failed or returned nothing — lets the UI offer a retry.
    @Published var productsUnavailable = false

    // Convenience accessors
    var hasPurchasedCourse: Bool {
        guard FeatureFlags.iapEnabled else { return false }
        return purchasedProductIDs.contains(IAPProductID.courseBasic) ||
        purchasedProductIDs.contains(IAPProductID.lifetimeAll)
    }

    var hasPurchasedLifetime: Bool {
        purchasedProductIDs.contains(IAPProductID.lifetimeAll)
    }

    // MARK: - Initialization

    private init() {
        // Selling is off: never touch StoreKit, so this build has no IAP surface at all.
        guard FeatureFlags.iapEnabled else { return }
        Task {
            // Ownership first: it is known on the device, while prices wait for the network.
            await refreshEntitlements()
            await loadProducts()
            await observeTransactions()
        }
    }

    // MARK: - Load Products

    func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            products = try await Product.products(for: IAPProductID.all)
            productsUnavailable = products.isEmpty
            #if DEBUG
            print("PaymentManager: loaded \(products.count) products — \(products.map(\.id))")
            #endif
        } catch {
            productsUnavailable = true
            print("PaymentManager: Failed to load products — \(error)")
        }
    }

    func product(for id: String) -> Product? {
        products.first { $0.id == id }
    }

    // MARK: - Purchase

    func purchase(_ productID: String) async throws {
        guard FeatureFlags.iapEnabled else { throw PaymentError.productNotFound }
        guard let product = product(for: productID) else {
            throw PaymentError.productNotFound
        }
        try await purchase(product)
    }

    func purchase(_ product: Product) async throws {
        isProcessing = true
        defer { isProcessing = false }

        let result = try await product.purchase()

        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            await refreshEntitlements()
            await transaction.finish()

        case .userCancelled:
            break   // user tapped cancel — not an error

        case .pending:
            break   // Ask to Buy / deferred

        @unknown default:
            break
        }
    }

    // MARK: - Restore

    func restorePurchases() async throws {
        guard FeatureFlags.iapEnabled else { return }
        isProcessing = true
        defer { isProcessing = false }
        try await AppStore.sync()
        await refreshEntitlements()
    }

    /// Re-syncs with the App Store (asks the user to sign in) and returns a message to show.
    /// A cancelled sign-in returns nil: the user backed out, so there is nothing to say.
    func restorePurchasesWithMessage(isEnglish: Bool) async -> String? {
        guard FeatureFlags.iapEnabled else { return nil }
        isProcessing = true
        defer { isProcessing = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return nil
        } catch {
            return error.localizedDescription
        }
        await refreshEntitlements()
        let titles = ownedTitles()
        if titles.isEmpty {
            return isEnglish ? "No purchases were found on this Apple ID."
                             : "Không tìm thấy giao dịch nào trên Apple ID này."
        }
        let list = titles.joined(separator: ", ")
        return isEnglish ? "Restored: \(list). Your content is ready."
                         : "Đã khôi phục: \(list). Nội dung đã sẵn sàng."
    }

    /// Names of what this Apple ID owns, for the restore message.
    private func ownedTitles() -> [String] {
        var titles = PremiumSong.catalog.filter { hasPurchased($0) }.map(\.title)
        if hasPurchasedCourse { titles.append("Khóa học") }
        if hasPurchased(Book.coTranh) { titles.append(Book.coTranh.title) }
        return titles
    }

    // MARK: - Check Access

    func hasPurchased(_ productID: String) -> Bool {
        purchasedProductIDs.contains(productID)
    }

    /// A premium song is unlocked by its own product or by the lifetime pass.
    func hasPurchased(_ song: PremiumSong) -> Bool {
        guard FeatureFlags.iapEnabled else { return false }
        #if DEBUG
        if debugForceLocked { return false }
        // Launch argument for previewing the unlocked screen without a StoreKit purchase.
        if ProcessInfo.processInfo.arguments.contains("-simulatePurchased") { return true }
        #endif
        return purchasedProductIDs.contains(song.productID) ||
            purchasedProductIDs.contains(IAPProductID.lifetimeAll)
    }

    /// A book is unlocked only by its own product: no bundle or lifetime pass includes it.
    func hasPurchased(_ book: Book) -> Bool {
        guard FeatureFlags.iapEnabled else { return false }
        #if DEBUG
        if debugForceLocked { return false }
        if ProcessInfo.processInfo.arguments.contains("-simulatePurchased") { return true }
        #endif
        return purchasedProductIDs.contains(book.productID)
    }

    /// Deletes the downloaded pages of a refunded book. An empty entitlement list is not enough:
    /// it can also mean the App Store has not answered yet.
    private func removeRefundedBooks() async {
        for book in [Book.coTranh] where !purchasedProductIDs.contains(book.productID) {
            guard case .verified(let latest) = await Transaction.latest(for: book.productID),
                  latest.revocationDate != nil else { continue }
            try? await BookPageStore.shared(for: book).removeAll()
        }
    }

    // MARK: - Private

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw PaymentError.verificationFailed
        case .verified(let safe):
            return safe
        }
    }

    func refreshEntitlements() async {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil else { continue }
            ids.insert(transaction.productID)
        }
        purchasedProductIDs = ids
        await removeRefundedBooks()
    }

    private func observeTransactions() async {
        for await result in Transaction.updates {
            guard case .verified(let transaction) = result else { continue }
            await transaction.finish()
            await refreshEntitlements()
        }
    }

    // MARK: - Errors

    enum PaymentError: LocalizedError {
        case productNotFound
        case verificationFailed
        case purchaseFailed

        var errorDescription: String? {
            switch self {
            case .productNotFound:      return "Sản phẩm không tồn tại"
            case .verificationFailed:   return "Xác minh giao dịch thất bại"
            case .purchaseFailed:       return "Không thể hoàn tất giao dịch"
            }
        }
    }
}
