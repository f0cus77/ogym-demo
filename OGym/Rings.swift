import SwiftUI

// Podpis appky: logo O'GYM jako ukazatel. Poměry jsou změřené z jejich SVG
// (průměr vnějšího kruhu = 1).
enum LogoGeometry {
    static let outerWidth: CGFloat = 0.091
    static let innerDiameter: CGFloat = 0.547
    static let innerWidth: CGFloat = 0.044
    static let dot: CGFloat = 0.189
}

enum RingFill: Equatable {
    case segments(total: Int, filled: Int)
    case progress(Double)
}

/// Výseč kruhu se zadanou tloušťkou. Začíná nahoře, jde po směru hodin.
struct ArcSegment: Shape {
    var start: Double
    var end: Double
    var lineWidth: CGFloat

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(start, end) }
        set { start = newValue.first; end = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        guard end > start else { return Path() }
        var arc = Path()
        arc.addArc(center: CGPoint(x: rect.midX, y: rect.midY),
                   radius: min(rect.width, rect.height) / 2 - lineWidth / 2,
                   startAngle: .degrees(start * 360 - 90),
                   endAngle: .degrees(end * 360 - 90),
                   clockwise: false)
        return arc.strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
    }
}

struct LogoRings<Dot: View>: View {
    let size: CGFloat
    let outer: RingFill
    let inner: Double
    let on: Color
    let off: Color
    let dot: Dot

    init(size: CGFloat, outer: RingFill, inner: Double, on: Color = .brand, off: Color = .track, @ViewBuilder dot: () -> Dot) {
        self.size = size
        self.outer = outer
        self.inner = inner
        self.on = on
        self.off = off
        self.dot = dot()
    }

    var body: some View {
        ZStack {
            outerRing
                .frame(width: size, height: size)
            innerRing
                .frame(width: size * LogoGeometry.innerDiameter, height: size * LogoGeometry.innerDiameter)
            dot
                .frame(width: size * LogoGeometry.dot, height: size * LogoGeometry.dot)
        }
        .frame(width: size, height: size)
    }

    private var outerLine: CGFloat { size * LogoGeometry.outerWidth }

    @ViewBuilder private var outerRing: some View {
        switch outer {
        case .segments(let total, let filled):
            SegmentRing(total: max(1, total), filled: filled, size: size, lineWidth: outerLine, on: on, off: off)
        case .progress(let value):
            ZStack {
                ArcSegment(start: 0, end: 1, lineWidth: outerLine).fill(off)
                ArcSegment(start: 0, end: min(1, max(0, value)), lineWidth: outerLine).fill(on)
            }
        }
    }

    private var innerRing: some View {
        let line = size * LogoGeometry.innerWidth
        return ZStack {
            ArcSegment(start: 0, end: 1, lineWidth: line).fill(off)
            ArcSegment(start: 0, end: min(1, max(0, inner)), lineWidth: line).fill(on)
        }
    }
}

/// Vnější kruh rozdělený na dílky: jeden vstup nebo jeden měsíc = jeden dílek.
private struct SegmentRing: View {
    let total: Int
    let filled: Int
    let size: CGFloat
    let lineWidth: CGFloat
    let on: Color
    let off: Color

    private var gap: Double {
        guard total > 1 else { return 0 }
        let circumference = Double.pi * Double(size - lineWidth)
        return Double(max(1.4, size * 0.016)) / circumference
    }

    var body: some View {
        ZStack {
            ForEach(0..<total, id: \.self) { index in
                segment(index)
            }
        }
    }

    private func segment(_ index: Int) -> some View {
        let step = 1 / Double(total)
        return ArcSegment(start: Double(index) * step + gap / 2,
                          end: Double(index + 1) * step - gap / 2,
                          lineWidth: lineWidth)
            .fill(index < filled ? on : off)
            .transition(.opacity)
    }
}

/// Plná nebo prázdná tečka uprostřed.
struct DotMark: View {
    let on: Bool
    var color: Color = .brand
    var body: some View { Circle().fill(on ? color : Color.track) }
}

/// Klíč k číslu: který kruh ho ukazuje.
struct RingKey: View {
    enum Which { case outer, inner }
    let which: Which

    var body: some View {
        LogoRings(size: 20,
                  outer: .progress(which == .outer ? 1 : 0),
                  inner: which == .inner ? 1 : 0,
                  off: Color.ink.opacity(0.16)) { Color.clear }
            .accessibilityHidden(true)
    }
}
