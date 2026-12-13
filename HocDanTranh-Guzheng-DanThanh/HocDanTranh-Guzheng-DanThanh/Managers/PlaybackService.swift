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
import UIKit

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
    case tooManyDevices
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notPurchased: return "Bạn chưa mở khóa bài này."
        case .tooManyDevices: return "Gói này đã dùng trên quá 3 thiết bị. Liên hệ hỗ trợ nếu bạn đổi máy."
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

/// Asks the `getPlaybackToken` Cloud Function for a short-lived signed Cloudflare Stream URL.
/// The server verifies Apple's signature on the purchase; video/beat IDs never reach the app.
/// (Callable-function protocol over HTTPS: POST {"data": …} → {"result": …}.)
struct RemotePlaybackService: PlaybackService {
    private struct Result: Decodable {
        let url: URL
        let watermarkID: String
    }

    func grant(songId: String, kind: PlaybackKind) async throws -> PlaybackGrant {
        guard let song = PremiumSong.catalog.first(where: { $0.id == songId }) else {
            throw PlaybackError.unavailable
        }
        let result: Result = try await PurchaseBackend.call("getPlaybackToken", productID: song.productID, [
            "songId": songId,
            "kind": kind == .video ? "video" : "beat",
        ])
        return PlaybackGrant(url: result.url, watermarkID: result.watermarkID)
    }
}

/// Calls a Cloud Function with proof of purchase. The server checks Apple's signature and the
/// device limit before answering.
enum PurchaseBackend {
    private static let root = URL(string: "https://asia-southeast1-apphocdantranh.cloudfunctions.net")!

    static func call<Result: Decodable>(
        _ function: String, productID: String, _ fields: [String: String]
    ) async throws -> Result {
        guard let jws = await signedTransaction(forProductID: productID) else {
            throw PlaybackError.notPurchased
        }
        let deviceId = UIDevice.current.identifierForVendor?.uuidString ?? ""

        var request = URLRequest(url: root.appending(path: function), timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data":
            fields.merging(["signedTransaction": jws, "deviceId": deviceId]) { $1 }])

        let (data, _) = try await URLSession.shared.data(for: request)
        return try decode(data)
    }

    /// Callable-function replies: {"result": …} or {"error": {"status": …}}.
    static func decode<Result: Decodable>(_ data: Data) throws -> Result {
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let object = body?["result"] as? [String: Any],
           let json = try? JSONSerialization.data(withJSONObject: object),
           let result = try? JSONDecoder().decode(Result.self, from: json) {
            return result
        }
        switch (body?["error"] as? [String: Any])?["status"] as? String {
        case "RESOURCE_EXHAUSTED": throw PlaybackError.tooManyDevices
        case "PERMISSION_DENIED", "UNAUTHENTICATED": throw PlaybackError.notPurchased
        default: throw PlaybackError.unavailable
        }
    }

    /// The App Store's signed (JWS) copy of the purchase, which the server can verify.
    private static func signedTransaction(forProductID productID: String) async -> String? {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == productID,
                  transaction.revocationDate == nil else { continue }
            return result.jwsRepresentation
        }
        return nil
    }
}

enum PlaybackServiceProvider {
    static var current: PlaybackService {
        #if DEBUG
        // Xcode's local StoreKit testing signs purchases with a local certificate, which the
        // server (rightly) rejects. Default to the mock; launch with `-remotePlayback` to hit
        // the real backend with a TestFlight/sandbox purchase.
        if ProcessInfo.processInfo.arguments.contains("-remotePlayback") {
            return RemotePlaybackService()
        }
        return MockPlaybackService()
        #else
        return RemotePlaybackService()
        #endif
    }
}
