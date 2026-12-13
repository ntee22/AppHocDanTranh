import SwiftUI

/// The book at the top of the Sheet tab: read, try or buy it.
struct BookHeroCard: View {
    let book: Book

    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }
    @ObservedObject private var payment = PaymentManager.shared
    @AppStorage private var lastPage: Int
    @State private var bookFrame = CGRect.zero
    @State private var isReading = false
    @State private var message: String?
    @State private var showsFireworks = false

    init(book: Book) {
        self.book = book
        _lastPage = AppStorage(wrappedValue: 0, BookReaderModel.lastPageKey(for: book))
    }

    private var isOwned: Bool { payment.hasPurchased(book) }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: open) {
                TiltedBookView()
                    .frame(width: 150, height: 215)
                    .background(alignment: .bottom) {
                        Ellipse()
                            .fill(Color(hex: "2A1C0A").opacity(0.38))
                            .frame(width: 112, height: 20)
                            .rotationEffect(.degrees(-5))
                            .blur(radius: 10)
                            .offset(x: 6, y: -8)
                    }
                    .opacity(isReading ? 0 : 1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { bookFrame = $0 }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(readTitle + ", " + book.title)

            VStack(alignment: .leading, spacing: 0) {
                Text(book.title)
                    .font(.system(size: 20, weight: .medium, design: .serif))
                    .foregroundStyle(Color.inkDark)
                    .fixedSize(horizontal: false, vertical: true)
                Text(isEnglish ? "\(book.pageCount) pages · Đan Thanh" : "\(book.pageCount) trang · Đan Thanh")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.inkSoft)
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                if !isOwned && FeatureFlags.iapEnabled {
                    BookBuyButton(book: book, isEnglish: isEnglish, onMessage: { message = $0 }, onBought: celebrate)
                        .padding(.bottom, 8)
                }
                Button(action: open) {
                    Text(readTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isOwned ? Color.paper : Color(hex: "45533B"))
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(isOwned ? Color(hex: "5C6C50") : .clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.sageDark.opacity(isOwned ? 0 : 0.5), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // On the text column: the reader's cover is already on the card.
            .fullScreenCover(isPresented: $showsFireworks) {
                UnlockCelebrationView(
                    title: isEnglish ? "Unlocked!" : "Đã mở khóa!",
                    subtitle: isEnglish ? "The whole book is yours, enjoy reading" : "Cả quyển sách đã mở, chúc bạn đọc vui")
                    .allowsHitTesting(false)
                    .presentationBackground(.clear)
            }
        }
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .background(
            LinearGradient(colors: [Color.paperWarm, Color.paperDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.vintagGold.opacity(0.4), lineWidth: 1))
        .fullScreenCover(isPresented: $isReading) {
            BookOpeningView(book: book, startFrame: bookFrame) { isReading = false }
                .presentationBackground(.clear)
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private var readTitle: String {
        guard isOwned else { return isEnglish ? "Read a sample" : "Đọc thử" }
        if lastPage > 1 { return isEnglish ? "Continue · page \(lastPage)" : "Đọc tiếp · trang \(lastPage)" }
        return isEnglish ? "Read the book" : "Đọc sách"
    }

    /// Fireworks over the whole screen, as for Sứ Thanh Hoa, then the card says "Read the book".
    private func celebrate() {
        Celebration.haptic()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { showsFireworks = true }
        Task {
            try? await Task.sleep(for: .milliseconds(4800))
            withTransaction(transaction) { showsFireworks = false }
        }
    }

    /// No system slide: the book itself travels from the card into the reader.
    private func open() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { isReading = true }
    }
}

/// The book leaves the card, faces the reader and opens, then the reader takes over.
private struct BookOpeningView: View {
    let book: Book
    let startFrame: CGRect
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCentred = false
    @State private var pose = TiltedBookView.Pose.resting
    @State private var showsReader = false

    var body: some View {
        GeometryReader { geo in
            // Drawn at its final size and shrunk onto the card, so the cover stays sharp.
            let coverHeight = min(geo.size.height * 0.72, geo.size.width * 0.8 / TiltedBookView.aspect)
            let height = coverHeight / TiltedBookView.coverShare
            let origin = geo.frame(in: .global).origin

            ZStack {
                Color.paperDeep.opacity(isCentred || reduceMotion ? 1 : 0)
                if !reduceMotion {
                    TiltedBookView(pose: pose, duration: pose == .opened ? 0.55 : 0.5)
                        .frame(width: height, height: height)
                        .scaleEffect(isCentred ? 1 : startFrame.height / height)
                        .position(isCentred ? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                                            : CGPoint(x: startFrame.midX - origin.x, y: startFrame.midY - origin.y))
                        .opacity(showsReader ? 0 : 1)
                        .accessibilityHidden(true)
                }
            }
        }
        .ignoresSafeArea()
        .overlay {
            if showsReader { BookReaderView(book: book, onClose: onClose).transition(.opacity) }
        }
        .task {
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 0.5)) { isCentred = true }
                pose = .facing
                try? await Task.sleep(for: .milliseconds(480))
                pose = .opened
                try? await Task.sleep(for: .milliseconds(470))
            }
            withAnimation(.easeOut(duration: 0.3)) { showsReader = true }
        }
    }
}
