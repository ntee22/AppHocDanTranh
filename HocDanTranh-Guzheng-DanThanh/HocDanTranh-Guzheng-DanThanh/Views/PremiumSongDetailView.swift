//
//  PremiumSongDetailView.swift
//  Dan Thanh Guzheng
//
//  Detail for a paid song: free trailer up top, what's included, and the buy button.
//  Phase 1: the buy button reads "coming soon" — see PremiumSong.swift.
//

import SwiftUI

struct PremiumSongDetailView: View {
    let song: PremiumSong
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    /// Selling turns on with the IAP flag; until then the button only says "coming soon".
    private var isOnSale: Bool { FeatureFlags.iapEnabled }

    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    trailer
                    titleBlock
                    BrushDivider()
                        .padding(.horizontal, 24)
                        .padding(.vertical, 18)
                    includesBlock
                    Spacer(minLength: 24)
                }
                .readableContentWidth()
            }
        }
        .safeAreaInset(edge: .bottom) { buyBar }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Color.paper.opacity(0.95), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                OverlineLabel(text: "Premium · \(song.title)")
            }
        }
    }

    // MARK: - Trailer

    private var trailer: some View {
        VStack(spacing: 8) {
            LessonVideoPlayer(videoID: song.trailerVideoID)
                .aspectRatio(9 / 16, contentMode: .fit)
                .frame(maxWidth: 230)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: Color.inkDark.opacity(0.18), radius: 12, y: 6)

            Text(isEnglish ? "Free trailer · full version in the app" : "Trailer miễn phí · bản full chỉ có trên app")
                .font(.system(size: 12, design: .serif))
                .italic()
                .foregroundColor(Color.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }

    // MARK: - Title

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            PremiumBadge()
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(song.title)
                    .font(.system(size: 30, weight: .medium, design: .serif))
                    .foregroundColor(Color.inkDark)
                Text(song.originalTitle)
                    .font(.system(size: 18, design: .serif))
                    .foregroundColor(Color.inkMuted)
            }
            Text(song.description)
                .font(.system(size: 15))
                .foregroundColor(Color.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
    }

    // MARK: - Includes

    private var includesBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            OverlineLabel(text: isEnglish ? "What you get" : "Gói bao gồm")

            VStack(spacing: 0) {
                ForEach(Array(song.includes.enumerated()), id: \.element) { index, item in
                    includeRow(item)
                    if index < song.includes.count - 1 {
                        Divider().padding(.leading, 58)
                    }
                }
            }
            .background(Color.paper)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.premiumGold.opacity(0.4), lineWidth: 1)
            )
        }
        .padding(.horizontal, 18)
    }

    private func includeRow(_ item: PremiumInclude) -> some View {
        HStack(spacing: 14) {
            Image(systemName: item.icon)
                .font(.system(size: 17))
                .foregroundColor(Color.woodDark)
                .frame(width: 30, height: 30)
                .background(Color.premiumGold.opacity(0.2))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color.inkDark)
                Text(item.detail)
                    .font(.system(size: 12))
                    .foregroundColor(Color.inkMuted)
            }

            Spacer()

            Image(systemName: "lock.fill")
                .font(.system(size: 13))
                .foregroundColor(Color.inkMuted.opacity(0.7))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: - Buy bar

    private var buyBar: some View {
        VStack(spacing: 6) {
            Button {
                // Phase 3: PaymentManager.purchase(song.productID)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isOnSale ? "lock.open.fill" : "clock")
                    Text(isOnSale
                         ? (isEnglish ? "Unlock this song" : "Mở khóa bài hát")
                         : (isEnglish ? "Coming soon" : "Sắp mở bán"))
                }
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color.paper)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(isOnSale ? Color.woodDark : Color.inkMuted)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            // Not .disabled: that dims the button and lets the page show through it.
            .allowsHitTesting(isOnSale)

            Text(isEnglish ? "Buy once, watch forever" : "Mua một lần, xem mãi mãi")
                .font(.system(size: 12))
                .foregroundColor(Color.inkMuted)
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(
            Color.paper
                .shadow(color: Color.inkDark.opacity(0.08), radius: 6, y: -2)
                .ignoresSafeArea(edges: .bottom)
        )
    }
}
