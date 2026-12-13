import StoreKit
import SwiftUI

/// The page after the trial: what the book costs and how to buy it.
struct BookPaywallPage: View {
    let book: Book

    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }
    @ObservedObject private var payment = PaymentManager.shared
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image("BookCover")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .shadow(color: Color.inkDark.opacity(0.25), radius: 8, y: 4)
                    .accessibilityHidden(true)

                Text(isEnglish ? "Keep reading" : "Đọc tiếp cả quyển")
                    .font(.system(.title2, design: .serif).weight(.medium))
                    .foregroundStyle(Color.inkDark)

                Text(isEnglish ? "\(book.pageCount) pages of lessons, exercises and songs. Works offline once downloaded."
                               : "\(book.pageCount) trang bài học, bài tập và bản nhạc. Tải về rồi đọc được cả khi không có mạng.")
                    .font(.callout)
                    .foregroundStyle(Color.inkSoft)

                BookBuyButton(book: book, isEnglish: isEnglish) { message = $0 }

                Button(isEnglish ? "Restore purchases" : "Khôi phục giao dịch") {
                    Task { message = await payment.restorePurchasesWithMessage(isEnglish: isEnglish) }
                }
                .font(.footnote)
                .foregroundStyle(Color.woodDark)
                .frame(minHeight: 44)
                .disabled(payment.isProcessing)

                VStack(spacing: 4) {
                    Text(isEnglish ? "Buy once, read on up to 3 devices" : "Mua một lần, đọc trên tối đa 3 thiết bị")
                    // App Review (2.3.10) does not allow naming other platforms in the app.
                    Text(isEnglish ? "Opens on iPhone and iPad only" : "Chỉ mở được trên iPhone và iPad")
                }
                .font(.caption)
                .foregroundStyle(Color.inkMuted)
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }
}

/// Buys the book, or fetches its price again when the store has not answered.
struct BookBuyButton: View {
    let book: Book
    let isEnglish: Bool
    let onMessage: (String) -> Void
    /// Called once the store confirms this purchase; not after a cancel or "Ask to Buy".
    var onBought: () -> Void = {}

    @ObservedObject private var payment = PaymentManager.shared

    private var price: String? { payment.product(for: book.productID)?.displayPrice }
    private var isBusy: Bool { payment.isProcessing || (payment.isLoadingProducts && price == nil) }

    var body: some View {
        Button(action: tapped) {
            HStack(spacing: 8) {
                if isBusy { ProgressView().tint(Color.paper) }
                Text(title)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.paper)
            .padding(.horizontal, 20)
            .frame(minHeight: 44)
            .background(Color(hex: "5C6C50"), in: Capsule())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isBusy)
    }

    private var title: String {
        if let price { return (isEnglish ? "Buy · " : "Mua · ") + price }
        if payment.isLoadingProducts { return isEnglish ? "Loading…" : "Đang tải…" }
        return isEnglish ? "Retry price" : "Thử lại"
    }

    private func tapped() {
        Task {
            guard let product = payment.product(for: book.productID) else {
                await payment.loadProducts()
                return
            }
            do {
                try await payment.purchase(product)
                if payment.hasPurchased(book) { onBought() }
            } catch {
                onMessage(error.localizedDescription)
            }
        }
    }
}
