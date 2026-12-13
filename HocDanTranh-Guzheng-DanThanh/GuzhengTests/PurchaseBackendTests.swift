import Foundation
import Testing
@testable import HocDanTranh_Guzheng_DanThanh

/// Replies of the Cloud Functions, shared by the premium song and the book.
@MainActor
struct PurchaseBackendTests {
    private struct Reply: Decodable { let url: URL; let watermarkID: String }

    private func decode(_ json: String) throws -> Reply { try PurchaseBackend.decode(Data(json.utf8)) }

    @Test func readsAGrant() throws {
        let reply = try decode(#"{"result":{"url":"https://a.test/x.m3u8","watermarkID":"abcd1234"}}"#)
        #expect(reply.url.absoluteString == "https://a.test/x.m3u8")
        #expect(reply.watermarkID == "abcd1234")
    }

    @Test(arguments: [
        ("RESOURCE_EXHAUSTED", PlaybackError.tooManyDevices),
        ("PERMISSION_DENIED", .notPurchased),
        ("UNAUTHENTICATED", .notPurchased),
        ("INTERNAL", .unavailable),
    ])
    func namesTheRefusal(status: String, error: PlaybackError) {
        #expect(throws: error) { try decode(#"{"error":{"status":"\#(status)"}}"#) }
    }

    @Test func rubbishIsUnavailable() {
        #expect(throws: PlaybackError.unavailable) { try decode("<html>") }
    }

    /// The system's network cache would keep a readable copy of every paid page.
    @Test func pagesAreNotKeptByTheNetworkCache() {
        #expect(BookPageStore.makeSession().configuration.urlCache == nil)
    }
}
