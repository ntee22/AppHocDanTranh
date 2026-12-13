import SwiftUI
import UIKit

/// The layer iOS draws password fields in. Whatever is inside it is left out of screenshots,
/// recordings and mirroring, while staying visible on the device itself.
enum SecureLayer {
    /// `nil` when a future iOS no longer has such a layer; callers then show content normally.
    static func make() -> UIView? {
        let field = UITextField()
        field.isSecureTextEntry = true
        guard let layer = field.subviews.first(where: { String(describing: type(of: $0)).contains("Canvas") })
        else { return nil }
        layer.subviews.forEach { $0.removeFromSuperview() }
        layer.removeFromSuperview()
        layer.isUserInteractionEnabled = true
        return layer
    }
}

/// Shows `content` so that it cannot be captured while `isProtected` is true.
struct SecureContainer<Content: View>: View {
    private let isProtected: Bool
    private let content: Content
    @State private var isCaptured = ScreenCapture.isCaptured

    init(isProtected: Bool, @ViewBuilder content: () -> Content) {
        self.isProtected = isProtected
        self.content = content()
    }

    var body: some View {
        SecureHost(isProtected: isProtected, content: content)
            .overlay {
                if isProtected && isCaptured {
                    VStack(spacing: 12) {
                        Image(systemName: "record.circle").font(.system(size: 36))
                        Text("Không thể xem khi đang quay màn hình")
                            .font(.callout)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.ignoresSafeArea())
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
                isCaptured = ScreenCapture.isCaptured
            }
    }
}

private struct SecureHost<Content: View>: UIViewControllerRepresentable {
    let isProtected: Bool
    let content: Content

    func makeUIViewController(context: Context) -> SecureHostController<Content> {
        SecureHostController(content: content)
    }

    func updateUIViewController(_ controller: SecureHostController<Content>, context: Context) {
        controller.host.rootView = content
        controller.setProtected(isProtected)
    }
}

private final class SecureHostController<Content: View>: UIViewController {
    let host: UIHostingController<Content>
    private let secureLayer = SecureLayer.make()

    init(content: Content) {
        host = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        host.view.backgroundColor = .clear
        addChild(host)
        place(host.view, in: view)
        host.didMove(toParent: self)
    }

    func setProtected(_ isProtected: Bool) {
        loadViewIfNeeded()
        guard let secureLayer else { return }
        if isProtected, host.view.superview !== secureLayer {
            place(secureLayer, in: view)
            place(host.view, in: secureLayer)
        } else if !isProtected, host.view.superview !== view {
            place(host.view, in: view)
            secureLayer.removeFromSuperview()
        }
    }

    private func place(_ child: UIView, in parent: UIView) {
        child.frame = parent.bounds
        child.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        parent.addSubview(child)
    }
}
