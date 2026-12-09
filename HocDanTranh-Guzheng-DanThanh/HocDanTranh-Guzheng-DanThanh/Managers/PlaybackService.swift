//
//  PlaybackService.swift
//  Dan Thanh Guzheng
//
//  Where the app gets a playable URL for a purchased premium song.
//
//  The real implementation (Task 7) calls a Cloud Function that verifies the purchase and
//  returns a short-lived signed Cloudflare Stream URL; video/beat UIDs live only on that
//  server. Until it exists, DEBUG builds use `MockPlaybackService` (a public sample stream)
//  so the whole buy-and-watch flow can be tested for free.
//
import Foundation
import StoreKit
import CryptoKit

enum PlaybackKind {
    case video
    case beat
}

struct PlaybackGrant {
    let url: URL
    /// Anonymous, per-purchase tag drawn over the video so a leak can be traced.
    let watermarkID: String
}

enum PlaybackError: LocalizedError {
    case notPurchased
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notPurchased: return "Bạn chưa mở khóa bài này."
        case .unavailable:  return "Chưa thể phát video lúc này. Vui lòng thử lại sau."
        }
    }
}

protocol PlaybackService {
    func grant(songId: String, kind: PlaybackKind) async throws -> PlaybackGrant
}

/// 8 hex chars of SHA-256 over the purchase's `originalID`: stable per buyer, not reversible.
enum AnonymousBuyerID {
    static func make(forProductID productID: String) async -> String {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == productID,
                  transaction.revocationDate == nil else { continue }
            return hash(String(transaction.originalID))
        }
        return "unknown"
    }

    static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8))
            .prefix(4)
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

#if DEBUG
/// Public Apple sample stream, for testing the flow with no backend and no cost.
struct MockPlaybackService: PlaybackService {
    private static let sample = URL(string:
        "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8")!

    func grant(songId: String, kind: PlaybackKind) async throws -> PlaybackGrant {
        guard let song = PremiumSong.catalog.first(where: { $0.id == songId }) else {
            throw PlaybackError.unavailable
        }
        let owned = await MainActor.run { PaymentManager.shared.hasPurchased(song) }
        guard owned else { throw PlaybackError.notPurchased }
        try await Task.sleep(nanoseconds: 300_000_000)
        let id = await AnonymousBuyerID.make(forProductID: song.productID)
        return PlaybackGrant(url: Self.sample, watermarkID: id)
    }
}
#endif

/// Release builds have no backend yet, so they refuse to play (and IAP is off there anyway).
struct UnconfiguredPlaybackService: PlaybackService {
    func grant(songId: String, kind: PlaybackKind) async throws -> PlaybackGrant {
        throw PlaybackError.unavailable
    }
}

enum PlaybackServiceProvider {
    static var current: PlaybackService {
        #if DEBUG
        return MockPlaybackService()
        #else
        return UnconfiguredPlaybackService()
        #endif
    }
}
