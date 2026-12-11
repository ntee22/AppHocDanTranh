//
//  PremiumSongDetailView.swift
//  Dan Thanh Guzheng
//
//  Detail for a paid song. Not purchased: free trailer, what's included, buy bar.
//  Purchased: the full video replaces the trailer, the beat sits under it, the buy bar goes away.
//

import SwiftUI
import StoreKit

struct PremiumSongDetailView: View {
    let song: PremiumSong
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    @ObservedObject private var payment = PaymentManager.shared
    @State private var errorMessage: String?
    @State private var showFireworks = false
    @State private var restoreMessage: String?

    /// Selling turns on with the IAP flag; until then the button only says "coming soon".
    private var isOnSale: Bool { FeatureFlags.iapEnabled }
    private var isPurchased: Bool { payment.hasPurchased(song) }
    private var storeProduct: Product? { payment.product(for: song.productID) }

    var body: some View {
        ZStack {
            PaperBackground()

            GeometryReader { geo in
                if geo.size.width >= WideLayout.twoPaneMinWidth {
                    twoPane(in: geo.size)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            hero(maxWidth: 230)
                                .padding(.top, 16)
                            if isPurchased {
                                BeatPlayerCard(song: song)
                                    .padding(.horizontal, 18)
                                    .padding(.top, 16)
                            }
                            details
                        }
                        .readableContentWidth()
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { if !isPurchased { buyBar } }
        .overlay {
            if showFireworks {
                UnlockCelebrationView(
                    title: isEnglish ? "Unlocked!" : "Đã mở khóa!",
                    subtitle: isEnglish ? "The full video and the beat are ready"
                                        : "Video đầy đủ và nhạc beat đã sẵn sàng")
                    .transition(.opacity)
            }
        }
        .alert(isEnglish ? "Restore purchases" : "Khôi phục giao dịch",
               isPresented: Binding(get: { restoreMessage != nil },
                                    set: { if !$0 { restoreMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restoreMessage ?? "")
        }
        .alert(isEnglish ? "Purchase failed" : "Không mua được",
               isPresented: Binding(get: { errorMessage != nil },
                                    set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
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

    // MARK: - Layout

    /// Width at which the trailer moves beside the details: the unfolded iPhone Duo or an iPad.
    /// A 9:16 trailer stacked above the text would otherwise fill the whole open screen.

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleBlock
            BrushDivider()
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            includesBlock
            Spacer(minLength: 24)
        }
    }

    private func twoPane(in size: CGSize) -> some View {
        // The open Duo is wider than tall, so size the trailer from the height (leaving
        // room for its caption) and cap it so it never dominates the row.
        let trailerWidth = min(320, max(160, (size.height - 60) * 9 / 16))
        return HStack(alignment: .top, spacing: 8) {
            hero(maxWidth: trailerWidth)
                .frame(width: size.width * 0.42)
                .padding(.top, 16)

            ScrollView {
                if isPurchased {
                    BeatPlayerCard(song: song)
                        .padding(.horizontal, 18)
                        .padding(.top, 16)
                        .frame(maxWidth: 560)
                }
                details
                    .frame(maxWidth: 560, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
    }

    // MARK: - Hero (trailer, or the full video once unlocked)

    @ViewBuilder
    private func hero(maxWidth: CGFloat) -> some View {
        if isPurchased {
            fullVideo(maxWidth: maxWidth)
        } else {
            trailer(maxWidth: maxWidth)
        }
    }

    private func fullVideo(maxWidth: CGFloat) -> some View {
        VStack(spacing: 8) {
            SecureVideoPlayer(songId: song.id, isPortrait: true)
                .aspectRatio(9 / 16, contentMode: .fit)
                .frame(maxWidth: maxWidth)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: Color.inkDark.opacity(0.18), radius: 12, y: 6)

            Text(isEnglish ? "Full tutorial" : "Video hướng dẫn đầy đủ")
                .font(.system(size: 12, design: .serif))
                .italic()
                .foregroundColor(Color.inkMuted)
        }
        .frame(maxWidth: .infinity)
    }

    private func trailer(maxWidth: CGFloat) -> some View {
        VStack(spacing: 8) {
            LessonVideoPlayer(videoID: song.trailerVideoID)
                .aspectRatio(9 / 16, contentMode: .fit)
                .frame(maxWidth: maxWidth)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: Color.inkDark.opacity(0.18), radius: 12, y: 6)

            Text(isEnglish ? "Free trailer · full version in the app" : "Trailer miễn phí · bản full chỉ có trên app")
                .font(.system(size: 12, design: .serif))
                .italic()
                .foregroundColor(Color.inkMuted)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Title

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            PremiumBadge(owned: isPurchased)
                // Debug builds only: hold the badge to flip between locked and unlocked.
                .onLongPressGesture(minimumDuration: 1.2) { debugToggleLock() }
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
            OverlineLabel(text: isPurchased ? (isEnglish ? "You own this" : "Bạn đã sở hữu")
                                           : (isEnglish ? "What you get" : "Gói bao gồm"))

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
                Text(isPurchased ? (item.ownedDetail ?? item.detail) : item.detail)
                    .font(.system(size: 12))
                    .foregroundColor(Color.inkMuted)
            }

            Spacer()

            Image(systemName: isPurchased ? "checkmark.circle.fill" : "lock.fill")
                .font(.system(size: 13))
                .foregroundColor(isPurchased ? Color.woodDark : Color.inkMuted.opacity(0.7))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: - Celebration

    private func celebrate() {
        Celebration.haptic()
        withAnimation(.easeIn(duration: 0.2)) { showFireworks = true }
        Task {
            try? await Task.sleep(nanoseconds: 4_800_000_000)
            withAnimation(.easeOut(duration: 0.5)) { showFireworks = false }
        }
    }

    // MARK: - Buy bar logic

    /// The price on the button. Debug builds can pass `-mockPrice` to show it without StoreKit
    /// (e.g. in the simulator, to capture the purchase screen).
    private var priceText: String? {
        if let product = storeProduct { return product.displayPrice }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-mockPrice") { return "299.000 ₫" }
        #endif
        return nil
    }

    private var buyIcon: String {
        isOnSale ? "lock.open.fill" : "clock"
    }

    private var buyTitle: String {
        if !isOnSale { return isEnglish ? "Coming soon" : "Sắp mở bán" }
        if let price = priceText {
            return (isEnglish ? "Unlock · " : "Mở khóa · ") + price
        }
        if payment.productsUnavailable {
            return isEnglish ? "Unavailable, tap to retry" : "Chưa tải được giá, bấm thử lại"
        }
        return isEnglish ? "Loading…" : "Đang tải…"
    }

    private func debugToggleLock() {
        #if DEBUG
        withAnimation { payment.debugForceLocked.toggle() }
        #endif
    }

    private func buyTapped() {
        #if DEBUG
        // Already owns it but "locked" for testing: replay the success path.
        if payment.debugForceLocked {
            withAnimation { payment.debugForceLocked = false }
            celebrate()
            return
        }
        #endif
        guard let product = storeProduct else {
            Task { await payment.loadProducts() }
            return
        }
        Task {
            do {
                try await payment.purchase(product)
                // Cancelled or pending ("Ask to Buy") leaves it locked: no celebration then.
                if payment.hasPurchased(song) { celebrate() }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Buy bar

    private var buyBar: some View {
        VStack(spacing: 6) {
            Button {
                buyTapped()
            } label: {
                HStack(spacing: 8) {
                    if payment.isProcessing || (isOnSale && payment.isLoadingProducts && storeProduct == nil) {
                        ProgressView().tint(Color.paper)
                    } else {
                        Image(systemName: buyIcon)
                    }
                    Text(buyTitle)
                }
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color.paper)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(isOnSale ? Color.woodDark : Color.inkMuted)
                .clipShape(Capsule())
                .breathingGlow(Capsule(), active: isOnSale && priceText != nil && !payment.isProcessing)
            }
            .buttonStyle(.plain)
            // Not .disabled: that dims the button and lets the page show through it.
            .allowsHitTesting(isOnSale && !payment.isProcessing)

            if isOnSale {
                Button(isEnglish ? "Restore purchases" : "Khôi phục giao dịch") {
                    Task {
                        restoreMessage = await payment.restorePurchasesWithMessage(isEnglish: isEnglish)
                    }
                }
                .font(.system(size: 12))
                .foregroundColor(Color.inkMuted)
            }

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
