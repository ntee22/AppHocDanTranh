//
//  PremiumSongShelf.swift
//  Dan Thanh Guzheng
//
//  The "Premium" row at the top of the Video tab.
//

import SwiftUI

struct PremiumSongShelf: View {
    let songs: [PremiumSong]
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    PremiumBadge()
                    Text(isEnglish ? "Full song tutorials" : "Bài hát độc quyền")
                        .font(.system(size: 22, weight: .medium, design: .serif))
                        .foregroundColor(Color.inkDark)
                }
                Spacer()
            }
            .padding(.horizontal, 24)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(songs) { song in
                        NavigationLink(value: song) {
                            PremiumSongCard(song: song, fillsWidth: songs.count == 1)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
            }
        }
        .padding(.bottom, 18)
    }
}

// MARK: - Card

struct PremiumSongCard: View {
    let song: PremiumSong
    @ObservedObject private var payment = PaymentManager.shared
    private var isOwned: Bool { payment.hasPurchased(song) }
    /// With a single song the card spans the row instead of leaving it half empty.
    let fillsWidth: Bool
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    var body: some View {
        HStack(spacing: 14) {
            PremiumCover(song: song)
                .frame(width: 112, height: 199)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .bottomLeading) {
                    Label(isOwned ? (isEnglish ? "Owned" : "Đã sở hữu") : "Trailer",
                          systemImage: isOwned ? "checkmark.seal.fill" : "play.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color.paper)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(isOwned ? Color.woodDark.opacity(0.9) : Color.inkDark.opacity(0.7))
                        .clipShape(Capsule())
                        .padding(7)
                }

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if isOwned { PremiumBadge(owned: true).padding(.bottom, 4) }
                    Text(song.title)
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                        .foregroundColor(Color.inkDark)
                        .lineLimit(2)
                    Text(song.originalTitle)
                        .font(.system(size: 14, design: .serif))
                        .foregroundColor(Color.inkMuted)
                }

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(song.includes, id: \.self) { item in
                        Label(item.title, systemImage: item.icon)
                            .font(.system(size: 12))
                            .foregroundColor(Color.inkSoft)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 4) {
                    Text(isOwned ? (isEnglish ? "Watch now" : "Xem ngay")
                                 : (isEnglish ? "View details" : "Xem chi tiết"))
                    Image(systemName: "chevron.right")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color.woodDark)
            }
            .padding(.vertical, 6)

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(height: 223)
        .containerRelativeFrame(.horizontal, alignment: .leading) { length, _ in
            fillsWidth ? length - 36 : 320
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.paper)
                .shadow(color: Color.inkDark.opacity(0.08), radius: 8, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.premiumGold.opacity(isOwned ? 0.55 : 0), lineWidth: 1.2)
        )
        .breathingGlow(RoundedRectangle(cornerRadius: 16), active: !isOwned)
    }
}

// MARK: - Shared pieces

struct PremiumBadge: View {
    var owned = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: owned ? "checkmark.seal.fill" : "crown.fill")
            Text(owned ? "ĐÃ SỞ HỮU" : "PREMIUM")
                .kerning(1.5)
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundColor(Color.woodDark)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.premiumGold.opacity(0.25))
        .clipShape(Capsule())
    }
}

struct PremiumCover: View {
    let song: PremiumSong

    var body: some View {
        AsyncImage(url: song.coverURL) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            case .failure:
                AsyncImage(url: song.fallbackCoverURL) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.woodSoft.opacity(0.4)
                }
            default:
                Color.woodSoft.opacity(0.4)
                    .overlay(ProgressView().tint(Color.inkMuted))
            }
        }
        .clipped()
    }
}
