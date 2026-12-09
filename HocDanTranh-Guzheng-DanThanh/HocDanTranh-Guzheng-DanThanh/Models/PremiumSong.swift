//
//  PremiumSong.swift
//  Dan Thanh Guzheng
//
//  A paid song tutorial: a free YouTube trailer, plus a full tutorial video and a
//  backing beat that unlock with an in-app purchase.
//
//  Phase 1 (now): catalogue + trailer only. Nothing is sold yet — `fullVideoID` and
//  `beatURL` stay nil and the buy button reads "coming soon" until FeatureFlags.iapEnabled
//  is on and the product exists in App Store Connect.
//

import Foundation

struct PremiumSong: Identifiable, Hashable {
    let id: String
    let title: String
    /// Original title, shown small under the Vietnamese one.
    let originalTitle: String
    /// Free preview on YouTube (a Short).
    let trailerVideoID: String
    let description: String
    /// What the buyer gets, in display order.
    let includes: [PremiumInclude]
    /// StoreKit non-consumable product ID (not created in App Store Connect yet).
    let productID: String

    /// Portrait cover the YouTube Short exposes at 1080×1920.
    var coverURL: URL? { URL(string: "https://i.ytimg.com/vi/\(trailerVideoID)/oar2.jpg") }
    /// 16:9 fallback, always present.
    var fallbackCoverURL: URL? { URL(string: "https://i.ytimg.com/vi/\(trailerVideoID)/hqdefault.jpg") }
}

struct PremiumInclude: Hashable {
    let icon: String       // SF Symbol
    let title: String
    let detail: String
    /// What the row says once the song is unlocked (where to find it on the page).
    var ownedDetail: String? = nil
}

extension PremiumSong {
    static let catalog: [PremiumSong] = [
        PremiumSong(
            id: "su_thanh_hoa",
            title: "Sứ Thanh Hoa",
            originalTitle: "青花瓷",
            trailerVideoID: "f-XGlH7zils",
            description: "Hướng dẫn đánh trọn bài \"Sứ Thanh Hoa\" trên đàn tranh Guzheng. Cô đi từng câu nhạc, sheet chạy theo nhịp ngay trên video, rồi ghép cả bài với nhạc beat.",
            includes: [
                PremiumInclude(icon: "play.rectangle.fill",
                               title: "Video hướng dẫn đầy đủ",
                               detail: "Từng câu nhạc, xem lại không giới hạn",
                               ownedDetail: "Đang xem ở khung phía trên"),
                PremiumInclude(icon: "music.note.list",
                               title: "Sheet chạy theo nhịp",
                               detail: "Bản nhạc số hiện ngay trên video",
                               ownedDetail: "Chạy theo nhịp ngay trong video"),
                PremiumInclude(icon: "waveform",
                               title: "Nhạc beat để đánh theo",
                               detail: "Tập cùng beat như biểu diễn thật",
                               ownedDetail: "Phát ở thẻ Nhạc beat phía trên"),
            ],
            productID: "song_suthanhhoa_combo"
        ),
    ]
}
