import SwiftUI
import UIKit

// Světlý a tmavý režim. Dokud člověk nepřepne, appka jede podle telefonu.

@MainActor
final class ThemeController {
    static let shared = ThemeController()
    private static let key = "ogym.vzhled"

    private weak var window: UIWindow?
    private var running = false

    func attach(to window: UIWindow) {
        self.window = window
        switch UserDefaults.standard.string(forKey: Self.key) {
        case "dark": window.overrideUserInterfaceStyle = .dark
        case "light": window.overrideUserInterfaceStyle = .light
        default: window.overrideUserInterfaceStyle = .unspecified
        }
    }

    /// Nový režim se rozlije z přepínače a na jeho hraně jede jejich logo.
    func toggle(from origin: CGPoint, reduceMotion: Bool) {
        guard let window, !running else { return }
        let next: UIUserInterfaceStyle = window.traitCollection.userInterfaceStyle == .dark ? .light : .dark
        UserDefaults.standard.set(next == .dark ? "dark" : "light", forKey: Self.key)
        Haptics.tick(0.8)

        guard let old = window.snapshotView(afterScreenUpdates: false) else {
            window.overrideUserInterfaceStyle = next
            return
        }
        running = true
        old.frame = window.bounds
        old.isUserInteractionEnabled = false
        window.addSubview(old)
        window.overrideUserInterfaceStyle = next

        if reduceMotion {
            UIView.animate(withDuration: 0.25) { old.alpha = 0 } completion: { _ in
                old.removeFromSuperview()
                self.running = false
            }
            return
        }

        let bounds = window.bounds
        let reach = [CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY),
                     CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY)]
            .map { hypot($0.x - origin.x, $0.y - origin.y) }.max() ?? bounds.height
        let from: CGFloat = 11
        let to = reach * 1.12

        func circle(_ r: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: origin.x - r, y: origin.y - r, width: r * 2, height: r * 2), transform: nil)
        }
        func hole(_ r: CGFloat) -> CGPath {
            let path = CGMutablePath()
            path.addRect(bounds.insetBy(dx: -8, dy: -8))
            path.addPath(circle(r))
            return path
        }

        // Vnější a vnitřní kruh ve stejném poměru jako v logu, jen o něco tenčí.
        let wave = UIView(frame: bounds)
        wave.isUserInteractionEnabled = false
        window.addSubview(wave)
        let steel = UIColor(red: 0.275, green: 0.290, blue: 0.286, alpha: 1)
        let outer = ring(steel, bounds)
        let inner = ring(steel.withAlphaComponent(0.55), bounds)
        wave.layer.addSublayer(inner)
        wave.layer.addSublayer(outer)

        let mask = CAShapeLayer()
        mask.fillRule = .evenOdd
        mask.path = hole(to)
        old.layer.mask = mask

        let duration = 0.82 * Slow.factor
        let curve = CAMediaTimingFunction(controlPoints: 0.5, 0.02, 0.18, 1)
        func animate(_ layer: CALayer, _ key: String, _ a: Any, _ b: Any) {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = a
            animation.toValue = b
            animation.duration = duration
            animation.timingFunction = curve
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            layer.add(animation, forKey: key)
        }

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            old.removeFromSuperview()
            wave.removeFromSuperview()
            self.running = false
        }
        animate(mask, "path", hole(from), hole(to))
        let share = LogoGeometry.innerDiameter
        animate(outer, "path", circle(from), circle(to))
        animate(outer, "lineWidth", from * 0.13, to * 0.13)
        animate(inner, "path", circle(from * share), circle(to * share))
        animate(inner, "lineWidth", from * 0.06, to * 0.06)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.5, 0.92]
        fade.duration = duration
        fade.fillMode = .both
        fade.isRemovedOnCompletion = false
        wave.layer.add(fade, forKey: "opacity")
        CATransaction.commit()
    }

    private func ring(_ color: UIColor, _ bounds: CGRect) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.frame = bounds
        layer.fillColor = nil
        layer.strokeColor = color.cgColor
        return layer
    }
}

/// Najde okno dřív, než se poprvé vykreslí, ať appka neproblikne v opačném režimu.
struct ThemeAnchor: UIViewRepresentable {
    func makeUIView(context: Context) -> Anchor { Anchor() }
    func updateUIView(_ view: Anchor, context: Context) {}

    final class Anchor: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { ThemeController.shared.attach(to: window) }
        }
    }
}

/// Přepínač v horní liště. Slunce jsou jejich kruhy, měsíc z nich vznikne zakrytím.
struct ThemeSwitch: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var center = CGPoint.zero

    var body: some View {
        let dark = scheme == .dark
        Button {
            ThemeController.shared.toggle(from: center, reduceMotion: reduceMotion)
        } label: {
            SwitchFace(progress: dark ? 1 : 0)
                .frame(width: 58, height: 32)
                .animation(reduceMotion ? nil : .spring(duration: 0.62 * Slow.factor, bounce: 0.26), value: dark)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            center = CGPoint(x: frame.midX, y: frame.midY)
        }
        .accessibilityLabel("Tmavý režim")
        .accessibilityValue(dark ? "Zapnutý" : "Vypnutý")
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("theme")
    }
}

private struct SwitchFace: View, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let p = progress
            let t = min(1, max(0, p))
            let h = size.height
            let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: h / 2)
            ctx.fill(track, with: .color(.track))

            let x = h / 2 + (size.width - h) * p
            let c = CGPoint(x: x, y: h / 2)
            func disc(_ r: Double, _ at: CGPoint) -> Path {
                Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2))
            }

            // Vnější kruh loga se při stmívání rozplyne ven.
            let halo = 10.4 + 5 * t
            ctx.stroke(disc(halo, c), with: .color(Color.brand.opacity(1 - min(1, t * 1.6))), lineWidth: 2.6 * (1 - 0.6 * t))

            // Tečka vyroste a zakrytím z ní vznikne srpek.
            ctx.drawLayer { layer in
                layer.fill(disc(4.4 + 6.4 * t, c), with: .color(.brand))
                layer.blendMode = .destinationOut
                let away = 20 - 14.6 * t
                layer.fill(disc(9.2, CGPoint(x: c.x + away, y: c.y - away * 0.72)), with: .color(.black))
            }
        }
    }
}
