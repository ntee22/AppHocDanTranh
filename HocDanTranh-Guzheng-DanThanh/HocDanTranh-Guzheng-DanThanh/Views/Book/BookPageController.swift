import SwiftUI
import UIKit

/// One side of an open book: a page, the inside of the cover, or the paywall.
///
/// The picture is a plain, non-interactive image view on purpose: no long-press menu, dragging,
/// Live Text or sharing, so a page cannot be saved from here.
final class BookPageController: UIViewController {
    static let paperColor = UIColor(Color.paperWarm)

    let side: Int
    let content: BookPageContent
    private let watermarkID: String?
    private let spineEdge: UIRectEdge?
    private let pageLabel: (Int) -> String
    private let loadPage: (Int) async throws -> UIImage
    private let paywall: () -> AnyView

    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let spineShade = CAGradientLayer()
    private var errorView: UIView?
    private var loading: Task<Void, Never>?

    /// Drawn without its white margins, on a narrow screen.
    private let trimsMargins: Bool

    init(side: Int, content: BookPageContent, watermarkID: String?, spineEdge: UIRectEdge?, trimsMargins: Bool = false,
         pageLabel: @escaping (Int) -> String, loadPage: @escaping (Int) async throws -> UIImage, paywall: @escaping () -> AnyView) {
        self.side = side
        self.content = content
        self.watermarkID = watermarkID
        self.spineEdge = spineEdge
        self.trimsMargins = trimsMargins
        self.pageLabel = pageLabel
        self.loadPage = loadPage
        self.paywall = paywall
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    deinit { loading?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Self.paperColor
        switch content {
        case .insideCover:
            view.backgroundColor = UIColor(Color.paperDeep)
        case .page(let page):
            fill(with: imageView)
            imageView.contentMode = .scaleAspectFit
            imageView.isAccessibilityElement = true
            imageView.accessibilityLabel = pageLabel(page)
            imageView.accessibilityTraits = .image
            if let watermarkID { fill(with: WatermarkView(text: watermarkID)) }
            spinner.hidesWhenStopped = true
            spinner.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
            spinner.autoresizingMask = [.flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin]
            view.addSubview(spinner)
            load(page)
        case .paywall:
            let host = UIHostingController(rootView: paywall())
            host.view.backgroundColor = .clear
            addChild(host)
            fill(with: host.view)
            host.didMove(toParent: self)
        }
        if let spineEdge {
            spineShade.colors = [UIColor.black.withAlphaComponent(0.16).cgColor, UIColor.clear.cgColor]
            spineShade.startPoint = CGPoint(x: spineEdge == .left ? 0 : 1, y: 0.5)
            spineShade.endPoint = CGPoint(x: spineEdge == .left ? 1 : 0, y: 0.5)
            view.layer.addSublayer(spineShade)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = view.bounds.width * 0.06
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spineShade.frame = CGRect(x: spineEdge == .right ? view.bounds.width - width : 0, y: 0,
                                  width: width, height: view.bounds.height)
        CATransaction.commit()
    }

    private func fill(with child: UIView) {
        child.frame = view.bounds
        child.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(child)
    }

    // MARK: - Loading

    private func load(_ page: Int) {
        errorView?.removeFromSuperview()
        errorView = nil
        spinner.startAnimating()
        loading = Task { [weak self, loadPage] in
            let result: Result<UIImage, Error>
            do { result = .success(try await loadPage(page)) } catch { result = .failure(error) }
            guard let self, !Task.isCancelled else { return }
            spinner.stopAnimating()
            switch result {
            case .success(let image): imageView.image = trimsMargins ? Self.trimmed(image) : image
            case .failure(let error): showError(error, page: page)
            }
        }
    }

    private static func trimmed(_ image: UIImage) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let rect = PageMargins.cropRect(for: CGSize(width: cg.width, height: cg.height))
        guard let cropped = cg.cropping(to: rect) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }

    private func showError(_ error: Error, page: Int) {
        let label = UILabel()
        label.text = BookText.message(for: error)
        label.font = .preferredFont(forTextStyle: .callout)
        label.textColor = UIColor(Color.inkSoft)
        label.textAlignment = .center
        label.numberOfLines = 0
        var config = UIButton.Configuration.bordered()
        config.title = BookText.retry
        config.baseForegroundColor = UIColor(Color.woodDark)
        let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in self?.load(page) })
        let stack = UIStackView(arrangedSubviews: [label, button])
        stack.axis = .vertical
        stack.spacing = 14
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.8),
        ])
        errorView = stack
    }
}

/// The purchase tag, faint and repeated across the page, so a leaked copy can be traced.
private final class WatermarkView: UIView {
    private let text: String

    init(text: String) {
        self.text = text
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: max(10, bounds.width * 0.032), weight: .medium),
            .foregroundColor: UIColor.black.withAlphaComponent(0.12),
        ]
        for row in 0..<4 {
            for column in 0..<2 {
                context.saveGState()
                context.translateBy(x: bounds.width * (0.28 + 0.46 * CGFloat(column)),
                                    y: bounds.height * (0.14 + 0.24 * CGFloat(row)))
                context.rotate(by: -.pi / 6)
                let size = (text as NSString).size(withAttributes: attributes)
                (text as NSString).draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2), withAttributes: attributes)
                context.restoreGState()
            }
        }
    }
}
