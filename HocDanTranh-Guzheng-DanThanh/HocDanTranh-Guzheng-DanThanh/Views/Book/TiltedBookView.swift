import SwiftUI
import UIKit

/// The printed book as a solid object: cover, spine and page edges share one 3D space, so it can
/// stand tilted on the Sheet tab and then straighten up and open.
struct TiltedBookView: UIViewRepresentable {
    struct Pose: Equatable {
        /// 1 is the resting tilt, 0 faces the reader.
        var tilt: CGFloat
        /// 0 is closed, 1 has the cover folded all the way back.
        var open: CGFloat

        static let resting = Pose(tilt: 1, open: 0)
        static let facing = Pose(tilt: 0, open: 0)
        static let opened = Pose(tilt: 0, open: 1)
    }

    static let aspect: CGFloat = 122.0 / 172.0
    /// Share of the view's height taken by the cover; the rest leaves room for the tilt.
    static let coverShare: CGFloat = 0.8

    var pose: Pose = .resting
    var duration: Double = 0

    func makeUIView(context: Context) -> BookBoxView { BookBoxView() }
    func updateUIView(_ view: BookBoxView, context: Context) { view.set(pose, duration: duration) }
}

final class BookBoxView: UIView {
    /// Measurements of the approved drawing; everything is laid out in these units and scaled.
    private static let width: CGFloat = 122, height: CGFloat = 172, depth: CGFloat = 9

    private let stage = CALayer()
    private let book = CATransformLayer()
    private let cover = CATransformLayer()
    private var pose = TiltedBookView.Pose.resting

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func build() {
        let w = Self.width, h = Self.height, d = Self.depth
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 1100
        stage.sublayerTransform = perspective
        layer.addSublayer(stage)
        book.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        stage.addSublayer(book)

        add(face(w, h, UIColor(red: 0.73, green: 0.54, blue: 0.22, alpha: 1)), at: (w / 2, h / 2, -d / 2))
        add(edges(width: d, height: h - 6, vertical: true), at: (w - 3, h / 2, 0), turn: (.pi / 2, 0, 1))
        add(edges(width: w - 4, height: d, vertical: false), at: (w / 2 - 1, h - 3, 0), turn: (-.pi / 2, 1, 0))
        add(edges(width: w - 4, height: d, vertical: false), at: (w / 2 - 1, 3, 0), turn: (.pi / 2, 1, 0))
        add(gradient(d, h, [UIColor(red: 0.55, green: 0.40, blue: 0.14, alpha: 1),
                            UIColor(red: 0.83, green: 0.63, blue: 0.29, alpha: 1),
                            UIColor(red: 0.64, green: 0.47, blue: 0.17, alpha: 1)]), at: (0, h / 2, 0), turn: (-.pi / 2, 0, 1))

        let firstPage = face(w - 3, h - 6, .white)
        if let url = Book.coTranh.previewURL(page: 1) { firstPage.contents = UIImage(contentsOfFile: url.path)?.cgImage }
        add(firstPage, at: ((w - 3) / 2, h / 2, d / 2 - 1))

        // The cover turns around its left edge, like a real hinge.
        cover.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        cover.anchorPoint = CGPoint(x: 0, y: 0.5)
        cover.position = CGPoint(x: 0, y: h / 2)
        cover.zPosition = d / 2
        book.addSublayer(cover)

        let front = face(w, h, UIColor(Color.woodSoft))
        front.contents = UIImage(named: "BookCover")?.cgImage
        front.isDoubleSided = false
        front.position = CGPoint(x: w / 2, y: h / 2)
        let crease = gradient(w, h, [UIColor.black.withAlphaComponent(0.27), UIColor.white.withAlphaComponent(0.2),
                                     UIColor.black.withAlphaComponent(0.13), .clear])
        crease.locations = [0, 0.03, 0.06, 0.1]
        crease.frame = front.bounds
        front.addSublayer(crease)
        front.masksToBounds = true
        cover.addSublayer(front)

        let inside = gradient(w, h, [UIColor(red: 0.97, green: 0.94, blue: 0.87, alpha: 1),
                                     UIColor(red: 0.85, green: 0.80, blue: 0.69, alpha: 1)])
        inside.locations = [0.88, 1]
        inside.isDoubleSided = false
        inside.position = CGPoint(x: w / 2, y: h / 2)
        inside.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        cover.addSublayer(inside)
    }

    private func face(_ width: CGFloat, _ height: CGFloat, _ color: UIColor) -> CALayer {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        layer.backgroundColor = color.cgColor
        layer.cornerRadius = 2
        layer.allowsEdgeAntialiasing = true
        return layer
    }

    private func gradient(_ width: CGFloat, _ height: CGFloat, _ colors: [UIColor]) -> CAGradientLayer {
        let layer = CAGradientLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        layer.colors = colors.map(\.cgColor)
        layer.startPoint = CGPoint(x: 0, y: 0.5)
        layer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.allowsEdgeAntialiasing = true
        return layer
    }

    /// A block of paper seen from the side.
    private func edges(width: CGFloat, height: CGFloat, vertical: Bool) -> CALayer {
        let size = CGSize(width: width, height: height)
        let layer = face(width, height, .white)
        layer.cornerRadius = 0
        layer.contents = UIGraphicsImageRenderer(size: size).image { context in
            UIColor(red: 0.98, green: 0.96, blue: 0.90, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.85, green: 0.80, blue: 0.69, alpha: 1).setFill()
            for line in stride(from: CGFloat(0.5), to: vertical ? width : height, by: 1.5) {
                context.fill(vertical ? CGRect(x: line, y: 0, width: 0.6, height: height)
                                      : CGRect(x: 0, y: line, width: width, height: 0.6))
            }
        }.cgImage
        return layer
    }

    private func add(_ layer: CALayer, at point: (CGFloat, CGFloat, CGFloat), turn: (CGFloat, CGFloat, CGFloat)? = nil) {
        layer.position = CGPoint(x: point.0, y: point.1)
        layer.zPosition = point.2
        if let turn { layer.transform = CATransform3DMakeRotation(turn.0, turn.1, turn.2, 0) }
        book.addSublayer(layer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.frame = bounds
        book.position = CGPoint(x: bounds.midX, y: bounds.midY)
        applyPose()
        CATransaction.commit()
    }

    func set(_ pose: TiltedBookView.Pose, duration: Double) {
        guard pose != self.pose else { return }
        self.pose = pose
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        applyPose()
        CATransaction.commit()
    }

    private func applyPose() {
        let scale = bounds.height * TiltedBookView.coverShare / Self.height
        let degrees = { (value: CGFloat) in value * self.pose.tilt * .pi / 180 }
        var transform = CATransform3DMakeScale(scale, scale, scale)
        transform = CATransform3DRotate(transform, degrees(-7), 0, 0, 1)
        transform = CATransform3DRotate(transform, degrees(6), 1, 0, 0)
        transform = CATransform3DRotate(transform, degrees(-32), 0, 1, 0)
        book.transform = transform
        cover.transform = CATransform3DMakeRotation(-.pi * 0.99 * pose.open, 0, 1, 0)
    }
}
