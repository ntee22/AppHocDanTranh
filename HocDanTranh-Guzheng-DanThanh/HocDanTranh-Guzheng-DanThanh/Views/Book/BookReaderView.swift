import SwiftUI

/// Full-screen reader. Tap the page to show or hide the bars.
struct BookReaderView: View {
    private let book: Book
    private let onClose: () -> Void

    @ObservedObject private var payment = PaymentManager.shared
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    @State private var model: BookReaderModel
    @State private var showsBars = true
    @State private var showsContents = false
    @State private var isTypingPage = false
    @State private var typedPage = ""
    /// Where the thumb is while dragging; the book only moves when it is let go.
    @State private var draggedPage: Double?
    @State private var justBought = false
    @State private var showsFireworks = false
    @State private var isSpread = false
    @Environment(\.scenePhase) private var scenePhase

    init(book: Book, onClose: @escaping () -> Void) {
        self.book = book
        self.onClose = onClose
        _model = State(initialValue: BookReaderModel(
            book: book, store: .shared(for: book), isOwned: PaymentManager.shared.hasPurchased(book)))
    }

    var body: some View {
        ZStack {
            Color.paperDeep.ignoresSafeArea()
            if model.isOwned && model.watermarkID == nil {
                openingState
            } else {
                pages
            }
            if showsBars { bars.transition(.opacity) }
            if showsFireworks {
                UnlockCelebrationView(
                    title: isEnglish ? "Unlocked!" : "Đã mở khóa!",
                    subtitle: isEnglish ? "The whole book is yours, enjoy reading" : "Cả quyển sách đã mở, chúc bạn đọc vui")
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        // Typing a page number must not squeeze the book into the space above the keyboard.
        .ignoresSafeArea(.keyboard)
        .statusBarHidden(!showsBars)
        .persistentSystemOverlays(showsBars ? .automatic : .hidden)
        .task(id: model.isOwned) { await model.openPurchasedBook() }
        .task(id: model.page) {
            try? await Task.sleep(for: .milliseconds(250))
            if !Task.isCancelled { await model.prefetch() }
        }
        .onChange(of: payment.hasPurchased(book)) { _, owned in
            guard owned else { return }
            // Not on the paywall: an old purchase was confirmed late, so there is nothing to celebrate.
            if model.isOnPaywall {
                justBought = true
                celebrate()
            }
            model.unlock()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            if model.accessError != nil { retryOpening() } else { Task { await model.resumeDownload() } }
        }
        .sheet(isPresented: $showsContents) {
            BookTOCView(entries: model.toc, currentEntry: BookTOC.current(in: model.toc, page: model.page),
                        lastReadablePage: model.lastReadablePage) { model.jump(to: $0) }
        }
        .alert(isEnglish ? "Go to page" : "Tới trang", isPresented: $isTypingPage) {
            TextField("1–\(model.pageCount)", text: $typedPage).keyboardType(.numberPad)
            Button(isEnglish ? "Go" : "Tới") {
                if let page = BookReaderModel.pageNumber(from: typedPage) { model.jump(to: page) }
            }
            Button(isEnglish ? "Cancel" : "Hủy", role: .cancel) {}
        }
    }

    // MARK: - Pages

    private var pages: some View {
        GeometryReader { geo in
            SecureContainer(isProtected: model.isOwned) {
                PageCurlView(
                    page: $model.page,
                    layout: BookLayout(pageCount: model.pageCount, size: geo.size),
                    lastReadablePage: model.lastReadablePage,
                    watermarkID: model.isOwned ? model.watermarkID : nil,
                    pageLabel: label,
                    loadPage: { try await model.image(for: $0) },
                    onTap: { withAnimation(.easeOut(duration: 0.2)) { showsBars.toggle() } },
                    paywall: { AnyView(BookPaywallPage(book: book)) }
                )
            }
            .onChange(of: BookLayout(pageCount: model.pageCount, size: geo.size).isSpread, initial: true) { isSpread = $1 }
        }
    }

    private func label(for page: Int) -> String {
        [BookText.page(page), BookTOC.current(in: model.toc, page: page)?.title].compactMap { $0 }.joined(separator: ", ")
    }

    /// A bought book waits here for the server: pages are never shown without their tag.
    private var openingState: some View {
        VStack(spacing: 16) {
            if let error = model.accessError {
                Text(BookText.openingMessage(for: error, justBought: justBought))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.inkSoft)
                Button(BookText.retry, action: retryOpening)
                    .buttonStyle(.bordered)
                    .tint(Color.woodDark)
            } else {
                ProgressView()
                Text(isEnglish ? "Opening the book…" : "Đang mở sách…")
                    .foregroundStyle(Color.inkSoft)
            }
        }
        .padding(32)
        .frame(maxWidth: 420)
    }

    /// Fireworks over the page that was locked a moment ago, as for Sứ Thanh Hoa.
    private func celebrate() {
        Celebration.haptic()
        withAnimation(.easeIn(duration: 0.2)) { showsFireworks = true }
        Task {
            try? await Task.sleep(for: .milliseconds(4800))
            withAnimation(.easeOut(duration: 0.5)) { showsFireworks = false }
        }
    }

    private func retryOpening() {
        Task { await model.openPurchasedBook() }
    }

    // MARK: - Bars

    private var bars: some View {
        VStack(spacing: 0) {
            HStack {
                barButton(isEnglish ? "Close" : "Đóng", "xmark", action: onClose)
                Spacer()
                barButton(isEnglish ? "Contents" : "Mục lục", "list.bullet") { showsContents = true }
            }
            // Screens without a top inset (iPhone Duo unfolded) would put these on the very edge.
            .padding(.horizontal, 20)
            .padding(.top, 16)
            Spacer()
            if !(model.isOwned && model.watermarkID == nil) { bottomBar }
        }
    }

    private var shownPage: Int { min(Int((draggedPage ?? Double(model.page)).rounded()), model.pageCount) }

    private var bottomBar: some View {
        VStack(spacing: 2) {
            if let title = BookTOC.current(in: model.toc, page: shownPage)?.title {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(Color.inkSoft)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 4) {
                barButton(isEnglish ? "Previous page" : "Trang trước", "chevron.left", isFloating: false) { model.jump(to: model.page - step) }
                    .disabled(model.page <= 1)
                Slider(value: Binding(get: { draggedPage ?? Double(min(model.page, model.pageCount)) }, set: { draggedPage = $0 }),
                       in: 1...Double(model.pageCount)) { isDragging in
                    guard !isDragging, let target = draggedPage else { return }
                    draggedPage = nil
                    model.jump(to: Int(target.rounded()))
                }
                .tint(Color.sageDark)
                .accessibilityValue(label(for: shownPage))
                barButton(isEnglish ? "Next page" : "Trang sau", "chevron.right", isFloating: false) { model.jump(to: model.page + step) }
                    .disabled(model.page >= (model.isOwned ? model.pageCount : model.lastReadablePage + 1))
                Button {
                    typedPage = ""
                    isTypingPage = true
                } label: {
                    Text("\(shownPage) / \(model.pageCount)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.inkDark)
                        .frame(minWidth: 64, minHeight: 44)
                }
                .accessibilityHint(isEnglish ? "Type a page number" : "Gõ số trang muốn tới")
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .frame(maxWidth: 560)
        .background(Color.paperWarm.opacity(0.96), in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: Color.inkDark.opacity(0.12), radius: 8, y: 2)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    /// Two facing pages move together.
    private var step: Int { isSpread ? 2 : 1 }

    private func barButton(_ title: String, _ icon: String, isFloating: Bool = true, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: icon, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.inkDark)
            .frame(width: 44, height: 44)
            .background(Color.paperWarm.opacity(isFloating ? 0.96 : 0), in: Circle())
    }
}
