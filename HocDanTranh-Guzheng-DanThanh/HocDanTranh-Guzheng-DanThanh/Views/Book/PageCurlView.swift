import SwiftUI
import UIKit

/// The open book: turns pages with the system page curl, zooms, and reports the page on screen.
struct PageCurlView: UIViewControllerRepresentable {
    @Binding var page: Int
    let layout: BookLayout
    let lastReadablePage: Int
    /// Drawn over every page when set; the trial has none.
    let watermarkID: String?
    /// What VoiceOver says for a page.
    let pageLabel: (Int) -> String
    let loadPage: (Int) async throws -> UIImage
    let onTap: () -> Void
    let paywall: () -> AnyView

    func makeUIViewController(context: Context) -> PageCurlController {
        PageCurlController(pageCount: layout.pageCount, loadPage: loadPage, paywall: paywall)
    }

    func updateUIViewController(_ controller: PageCurlController, context: Context) {
        controller.onPageChange = { page = $0 }
        controller.onTap = onTap
        controller.pageLabel = pageLabel
        controller.show(page: page, layout: layout, lastReadablePage: lastReadablePage,
                        watermarkID: watermarkID, animated: true)
    }
}

final class PageCurlController: UIViewController {
    /// Width ÷ height of the scanned pages.
    private static let pageAspect: CGFloat = 1700.0 / 2404.0
    private static let doubleTapZoom: CGFloat = 2.5

    var onPageChange: (Int) -> Void = { _ in }
    var onTap: () -> Void = {}
    var pageLabel: (Int) -> String = { BookText.page($0) }

    private let loadPage: (Int) async throws -> UIImage
    private let paywall: () -> AnyView

    private let scrollView = UIScrollView()
    /// Holds the page controller; this is what gets zoomed, so both pages of a spread zoom together.
    private let bookView = UIView()
    private var pages: UIPageViewController?

    private var sequence: BookSequence
    private var watermarkID: String?
    private var currentPage = 1
    /// Quick swipes overlap, so turns are counted: one ending does not mean the pages are at rest.
    private var activeTurns = 0
    private var isTurning: Bool { activeTurns > 0 }
    private var pendingPage: Int?

    var visibleSides: [Int] { pages?.viewControllers?.compactMap { ($0 as? BookPageController)?.side } ?? [] }
    var visibleContents: [BookPageContent] { pages?.viewControllers?.compactMap { ($0 as? BookPageController)?.content } ?? [] }

    init(pageCount: Int, loadPage: @escaping (Int) async throws -> UIImage, paywall: @escaping () -> AnyView) {
        self.loadPage = loadPage
        self.paywall = paywall
        sequence = BookSequence(layout: BookLayout(pageCount: pageCount, size: .zero), lastReadablePage: pageCount)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        scrollView.frame = view.bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.delegate = self
        scrollView.maximumZoomScale = 5
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        view.addSubview(scrollView)
        scrollView.addSubview(bookView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(didDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        let tap = UITapGestureRecognizer(target: self, action: #selector(didTap))
        tap.require(toFail: doubleTap)
        for recognizer in [doubleTap, tap] {
            recognizer.delegate = self
            scrollView.addGestureRecognizer(recognizer)
        }
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(didSwipe))
            swipe.direction = direction
            view.addGestureRecognizer(swipe)
            plainSwipes.append(swipe)
        }
        updateGestures()
    }

    /// With Reduce Motion on, a swipe changes the page without the curl.
    private var plainSwipes: [UISwipeGestureRecognizer] = []

    private var laidOutSize = CGSize.zero
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard laidOutSize != view.bounds.size else { return }
        laidOutSize = view.bounds.size
        layoutBook()
    }

    /// Whether pages are drawn without their white margins; set by the layout.
    private var trimsMargins = false

    private func layoutBook() {
        scrollView.zoomScale = 1
        let bounds = view.bounds
        let trims = PageMargins.trims(in: bounds.size, isSpread: sequence.layout.isSpread, scanAspect: Self.pageAspect)
        let pageAspect = trims ? PageMargins.trimmedAspect(Self.pageAspect) : Self.pageAspect
        let aspect = pageAspect * (sequence.layout.isSpread ? 2 : 1)
        let width = min(bounds.width, bounds.height * aspect).rounded(.down)
        let height = min(bounds.height, width / aspect).rounded(.down)
        bookView.frame = CGRect(x: 0, y: 0, width: width, height: height)
        scrollView.contentSize = bookView.frame.size
        pages?.view.frame = bookView.bounds
        centerBook()
        updateGestures()
        if trims != trimsMargins {
            trimsMargins = trims
            // Redraw the pages on screen with or without their margins.
            if let pages, !isTurning, !visibleSides.isEmpty {
                pages.setViewControllers(visibleSides.map(makePage), direction: .forward, animated: false)
            }
        }
    }

    /// Insets keep the book in the middle while it is smaller than the screen.
    private func centerBook() {
        let x = max(0, (scrollView.bounds.width - scrollView.contentSize.width) / 2)
        let y = max(0, (scrollView.bounds.height - scrollView.contentSize.height) / 2)
        scrollView.contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        if scrollView.zoomScale <= 1 { scrollView.contentOffset = CGPoint(x: -x, y: -y) }
    }

    // MARK: - Showing pages

    func show(page: Int, layout: BookLayout, lastReadablePage: Int, watermarkID: String?, animated: Bool) {
        loadViewIfNeeded()
        let next = BookSequence(layout: layout, lastReadablePage: lastReadablePage)
        if pages == nil || next != sequence || watermarkID != self.watermarkID {
            sequence = next
            self.watermarkID = watermarkID
            currentPage = page
            rebuild()
        } else if page != currentPage {
            currentPage = page
            go(to: page, animated: animated)
        }
    }

    /// A page controller cannot move its spine, so folding or unfolding needs a new one.
    private func rebuild() {
        pages?.willMove(toParent: nil)
        pages?.view.removeFromSuperview()
        pages?.removeFromParent()
        activeTurns = 0
        pendingPage = nil

        let isSpread = sequence.layout.isSpread
        let spine: UIPageViewController.SpineLocation = isSpread ? .mid : .min
        let controller = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                              options: [.spineLocation: spine.rawValue])
        controller.isDoubleSided = isSpread
        controller.dataSource = self
        controller.delegate = self
        // Its taps at the edges would fight with ours.
        controller.gestureRecognizers.filter { $0 is UITapGestureRecognizer }.forEach { $0.isEnabled = false }
        addChild(controller)
        bookView.addSubview(controller.view)
        pages = controller
        layoutBook()
        controller.didMove(toParent: self)
        controller.setViewControllers(sequence.sides(showing: currentPage).map(makePage), direction: .forward, animated: false)
    }

    private func makePage(_ side: Int) -> BookPageController {
        BookPageController(
            side: side, content: sequence.content(at: side), watermarkID: watermarkID,
            spineEdge: sequence.layout.isSpread ? (side % 2 == 0 ? .right : .left) : nil,
            trimsMargins: trimsMargins,
            pageLabel: pageLabel, loadPage: loadPage, paywall: paywall
        )
    }

    private func go(to page: Int, animated: Bool) {
        // Changing pages during a turn crashes UIPageViewController: keep only the last request.
        guard !isTurning else { pendingPage = page; return }
        let target = sequence.sides(showing: page)
        let visible = visibleSides
        guard let pages, target != visible else { return }
        scrollView.setZoomScale(1, animated: false)
        let animated = animated && view.window != nil && !UIAccessibility.isReduceMotionEnabled
        if animated { beginTurn() }
        pages.setViewControllers(target.map(makePage), direction: (target.first ?? 0) > (visible.first ?? 0) ? .forward : .reverse,
                                 animated: animated) { [weak self, weak pages] _ in
            guard let self, animated, self.pages === pages else { return }
            self.finishTurn(of: pages)
        }
    }

    private func beginTurn() {
        activeTurns += 1
        updateGestures()
    }

    /// Runs a moment later: inside its own callbacks the controller is still finishing this turn.
    private func finishTurn(of controller: UIPageViewController?) {
        DispatchQueue.main.async {
            guard self.pages === controller else { return }  // folded meanwhile: a new count has started
            self.activeTurns = max(0, self.activeTurns - 1)
            self.updateGestures()
            if !self.isTurning, let page = self.pendingPage {
                self.pendingPage = nil
                self.go(to: page, animated: true)
            }
        }
    }

    private func turn(by step: Int) {
        guard !isTurning else { return }
        let visible = visibleSides
        guard let side = step > 0 ? visible.last.flatMap(sequence.side(after:)) : visible.first.flatMap(sequence.side(before:))
        else { return }
        let page = max(1, side)
        currentPage = page
        go(to: page, animated: true)
        onPageChange(page)
    }

    // MARK: - Gestures

    /// Turning and zooming never compete: no turn while zoomed in, no pinch during a turn.
    private func updateGestures() {
        let isZoomed = scrollView.zoomScale > 1.01
        scrollView.panGestureRecognizer.isEnabled = isZoomed
        scrollView.pinchGestureRecognizer?.isEnabled = !isTurning
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        pages?.gestureRecognizers.filter { $0 is UIPanGestureRecognizer }.forEach { $0.isEnabled = !isZoomed && !reduceMotion }
        plainSwipes.forEach { $0.isEnabled = !isZoomed && reduceMotion }
    }

    @objc private func didSwipe(_ swipe: UISwipeGestureRecognizer) {
        turn(by: swipe.direction == .left ? 1 : -1)
    }

    @objc private func didTap(_ tap: UITapGestureRecognizer) {
        let x = tap.location(in: view).x / max(view.bounds.width, 1)
        if scrollView.zoomScale <= 1.01, x < 0.18 { turn(by: -1) }
        else if scrollView.zoomScale <= 1.01, x > 0.82 { turn(by: 1) }
        else { onTap() }
    }

    @objc private func didDoubleTap(_ tap: UITapGestureRecognizer) {
        guard !isTurning else { return }
        if scrollView.zoomScale > 1.01 {
            scrollView.setZoomScale(1, animated: true)
        } else {
            let point = tap.location(in: bookView)
            let size = CGSize(width: scrollView.bounds.width / Self.doubleTapZoom, height: scrollView.bounds.height / Self.doubleTapZoom)
            scrollView.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                       width: size.width, height: size.height), animated: true)
        }
    }
}

extension PageCurlController: UIGestureRecognizerDelegate {
    /// Leaves taps on "Try again" and everything on the paywall to those buttons.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if touch.view is UIControl { return false }
        let paywallView = (pages?.viewControllers ?? [])
            .first { ($0 as? BookPageController)?.content == .paywall }?.view
        return !(paywallView?.bounds.contains(touch.location(in: paywallView)) ?? false)
    }
}

extension PageCurlController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { bookView }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerBook()
        updateGestures()
    }
}

extension PageCurlController: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    func pageViewController(_ controller: UIPageViewController, viewControllerBefore page: UIViewController) -> UIViewController? {
        (page as? BookPageController).flatMap { sequence.side(before: $0.side) }.map(makePage)
    }

    func pageViewController(_ controller: UIPageViewController, viewControllerAfter page: UIViewController) -> UIViewController? {
        (page as? BookPageController).flatMap { sequence.side(after: $0.side) }.map(makePage)
    }

    func pageViewController(_ controller: UIPageViewController, willTransitionTo pending: [UIViewController]) {
        guard controller === pages else { return }
        beginTurn()
    }

    func pageViewController(_ controller: UIPageViewController, didFinishAnimating finished: Bool,
                            previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        guard controller === pages else { return }
        let sides = visibleSides
        if completed, pendingPage == nil, !sides.contains(currentPage), let first = sides.first {
            currentPage = max(1, first)
            onPageChange(currentPage)
        }
        finishTurn(of: controller)
    }
}
