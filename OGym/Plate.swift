import SwiftUI
import UIKit
import CoreMotion

// Podpis appky: logo O'GYM jako kovový kotouč. Zbývající vstup je dílek, který vystupuje
// z plochy, použitý zapadne. Kotouč se naklání s telefonem, jde roztočit prstem a z tečky mu jde tep.

// MARK: - Kov

struct RGB {
    let r, g, b: Double

    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    private init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    func mixed(_ other: RGB, _ t: Double) -> RGB {
        RGB(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    var color: Color { Color(red: r, green: g, blue: b) }
}

struct PlatePalette {
    let track: Color
    let groove: Color
    let edge: Color
    let line: Color
    let shadow: Color
    /// Odlesk po obvodu. Dva protilehlé, jako na soustruženém kovu.
    let sheen: Gradient
    let sideLow: RGB
    let sideTop: RGB

    init(track: Color, groove: Color, lo: UInt32, mid: UInt32, hi: UInt32, edge: UInt32,
         line: Color, shadow: Color, sideLow: UInt32, sideTop: UInt32) {
        self.track = track
        self.groove = groove
        self.edge = RGB(edge).color
        self.line = line
        self.shadow = shadow
        self.sideLow = RGB(sideLow)
        self.sideTop = RGB(sideTop)
        let (l, m, h) = (RGB(lo).color, RGB(mid).color, RGB(hi).color)
        sheen = Gradient(stops: [
            .init(color: m, location: 0), .init(color: h, location: 0.09), .init(color: m, location: 0.17),
            .init(color: l, location: 0.36), .init(color: m, location: 0.5), .init(color: h, location: 0.585),
            .init(color: m, location: 0.66), .init(color: l, location: 0.86), .init(color: m, location: 1)
        ])
    }

    static let light = PlatePalette(track: RGB(0xE3E5E4).color, groove: RGB(0xD3D6D5).color,
                                    lo: 0x343837, mid: 0x464A49, hi: 0x7D8381, edge: 0x9AA09E,
                                    line: .white, shadow: RGB(0x141816).color.opacity(0.30),
                                    sideLow: 0x161817, sideTop: 0x2B2E2D)
    static let dark = PlatePalette(track: RGB(0x282C2A).color, groove: RGB(0x1A1D1C).color,
                                   lo: 0xB2B8B5, mid: 0xDDE1DF, hi: 0xFFFFFF, edge: 0xFFFFFF,
                                   line: .black, shadow: .black.opacity(0.55),
                                   sideLow: 0x4A4F4D, sideTop: 0x7F8582)
    /// Na kartě na vstup: stříbro na antracitu v obou režimech.
    static let card = PlatePalette(track: .white.opacity(0.13), groove: .black.opacity(0.22),
                                   lo: 0xC3C9C6, mid: 0xECEFED, hi: 0xFFFFFF, edge: 0xFFFFFF,
                                   line: .black, shadow: .black.opacity(0.32),
                                   sideLow: 0x5C6260, sideTop: 0x8D9391)
}

// MARK: - Snímek

struct PlateFrame {
    struct Arc {
        var r: Double
        var a0: Double
        var a1: Double
        /// 0 = zapadlý, 1 = vystouplý. Při tepu a nárazu krátce víc.
        var lift: Double
    }

    var slots: [Arc] = []
    var outer: [Arc] = []
    var inner = Arc(r: 0, a0: 0, a1: 0, lift: 1)
    var dot = 1.0
    var tiltX = 0.0
    var tiltY = 0.0
    var light = 0.0
    var wave: (r: Double, alpha: Double)?
}

enum PlateDot: Equatable { case button, on, off }

// MARK: - Fyzika

/// Drží stav kotouče a počítá ho po snímcích. Pružiny jdou kdykoliv přerušit.
final class PlateEngine {
    private struct Spring {
        var x: Double
        var v = 0.0
        var to: Double

        init(_ value: Double) { x = value; to = value }

        mutating func step(_ dt: Double, _ stiffness: Double, _ damping: Double) {
            v += (stiffness * (to - x) - damping * v) * dt
            x += v * dt
        }

        mutating func finish() { x = to; v = 0 }
    }

    private struct Segment {
        var lift = Spring(0)
        /// Odsazení od místa na obvodu. Záporné = blíž ke středu.
        var reach = Spring(0)
        var next = 0.0
        var due: Double?
    }

    private enum Spin { case rest, held, free, homing(Double) }

    var haptics = false
    var heart = false
    var follows = true
    var endless = false

    private var segments: [Segment] = []
    private var isArc = false
    private var arc = Spring(0)
    private var inner = Spring(0)
    private var open = Spring(1)
    private var dot = Spring(0)
    private var stand = Spring(0)
    private var ready = false
    private var whole = false

    private var clock = 0.0
    private var spin: Spin = .rest
    private var angle = 0.0
    private var speed = 0.0
    private var spread = 0.0
    private var detent = 0
    private var lastTick = 0.0
    private var pulseAt = -100.0

    private var gravityBase: (x: Double, z: Double)?
    private var lean = (x: 0.0, y: 0.0)

    // MARK: Vstupy

    /// Zvedne kotouč z polohy naležato. Jen při startu appky.
    func standUp() {
        stand = Spring(1.3)
        stand.to = 0
    }

    func set(_ ring: RingFill, inner innerValue: Double, dot dotOn: Bool, whole nowWhole: Bool) {
        let first = !ready
        if clock == 0 { clock = Date().timeIntervalSinceReferenceDate / Slow.factor }
        let opening = whole && !nowWhole
        ready = true
        whole = nowWhole
        inner.to = nowWhole ? 1 : min(1, max(0, innerValue))
        dot.to = nowWhole || dotOn ? 1 : 0
        open.to = nowWhole ? 0 : 1

        switch ring {
        case .progress(let value):
            if !isArc || segments.count != 1 { segments = [Segment()] }
            isArc = true
            arc.to = nowWhole ? 1 : min(1, max(0, value))
            segments[0].lift.to = 1
            segments[0].reach.to = 0
        case .segments(let total, let filled):
            let count = max(1, total)
            let rebuilt = isArc || segments.count != count
            isArc = false
            if rebuilt {
                // Jiný počet dílků: nové vyletí od středu na svoje místo.
                segments = (0..<count).map { _ in
                    var s = Segment()
                    s.reach = Spring(-0.22)
                    return s
                }
            }
            let gap = min(0.05, 0.5 / Double(count))
            for i in segments.indices {
                let target = nowWhole || i < filled ? 1.0 : 0.0
                if rebuilt || opening {
                    segments[i].next = target
                    segments[i].due = clock + Double(i) * gap
                } else {
                    segments[i].due = nil
                    segments[i].lift.to = target
                    segments[i].reach.to = 0
                }
            }
        }

        if first && nowWhole { finish() }
        if !first && !opening && !nowWhole { pulse() }
    }

    func pulse() { pulseAt = clock }

    /// Bez animace, pro omezení pohybu.
    func finish() {
        arc.finish(); inner.finish(); open.finish(); dot.finish(); stand.to = 0; stand.finish()
        for i in segments.indices {
            if segments[i].due != nil { segments[i].lift.to = segments[i].next }
            segments[i].due = nil
            segments[i].reach.to = 0
            segments[i].lift.finish()
            segments[i].reach.finish()
        }
        angle = 0; speed = 0; spin = .rest
    }

    // MARK: Prst

    func grab() { spin = .held; speed = 0 }

    func turn(by delta: Double, speed newSpeed: Double) {
        angle += delta
        speed = newSpeed
    }

    func release(speed newSpeed: Double) {
        speed = min(18, max(-18, newSpeed))
        spin = .free
    }

    // MARK: Krok

    func frame(at time: Double, still: Bool) -> PlateFrame? {
        guard ready else { return nil }
        if still {
            clock = time
            finish()
            return snapshot(still: true)
        }
        let dt = min(0.05, max(0, time - clock))
        // Po pauze se nesmí přeskočit, co mělo teprve přijít.
        let missed = time - clock
        if missed > 0.25 {
            for i in segments.indices {
                if let due = segments[i].due { segments[i].due = due + missed }
            }
            pulseAt += missed
        }
        clock = time
        let steps = max(1, Int((dt / 0.004).rounded(.up)))
        for _ in 0..<steps { advance(dt / Double(steps)) }
        follow(dt)
        ticks()
        if heart, !whole, case .rest = spin, time - pulseAt > 5.2 { pulseAt = time }
        return snapshot(still: false)
    }

    private func advance(_ dt: Double) {
        arc.step(dt, 62, 13.5)
        inner.step(dt, 62, 13.5)
        open.step(dt, 170, 22)
        dot.step(dt, 260, 20)
        stand.step(dt, 74, 11.5)

        for i in segments.indices {
            if let due = segments[i].due, clock >= due {
                segments[i].due = nil
                segments[i].lift.to = segments[i].next
                segments[i].reach.to = 0
                if segments[i].next > 0.5 { segments[i].lift.v += 7 }
                tick(0.55)
            }
            if segments[i].lift.to > 0 {
                segments[i].lift.step(dt, 270, 19)
            } else {
                // Použitý dílek dosedne bez odskoku. S pružinou by se na okamžik vynořil znovu a problikl.
                segments[i].lift.step(dt, 230, 31)
                if segments[i].lift.x < 0 { segments[i].lift.finish() }
            }
            segments[i].reach.step(dt, 210, 21)
        }

        if endless {
            speed += (5 - speed) * min(1, dt * 4)
            angle += speed * dt
        } else {
            switch spin {
            case .rest, .held:
                break
            case .free:
                speed *= exp(-1.5 * dt)
                angle += speed * dt
                if abs(speed) < 2.4 {
                    let turn = 2 * Double.pi
                    let ahead = angle + (speed >= 0 ? 0.9 : -0.9)
                    spin = .homing((ahead / turn).rounded() * turn)
                }
            case .homing(let home):
                speed += (26 * (home - angle) - 7.6 * speed) * dt
                angle += speed * dt
                if abs(home - angle) < 0.0006, abs(speed) < 0.004 {
                    angle = 0; speed = 0; spin = .rest; pulseAt = clock
                }
            }
        }
        // Rychlý kotouč se odstředivě roztáhne.
        spread += (min(0.024, abs(speed) * 0.0019) - spread) * min(1, dt * 9)
    }

    /// Náklon telefonu proti tomu, jak ho člověk drží posledních pár vteřin.
    private func follow(_ dt: Double) {
        guard follows, let g = MotionSource.shared.gravity else {
            lean.x += (0 - lean.x) * min(1, dt * 8)
            lean.y += (0 - lean.y) * min(1, dt * 8)
            return
        }
        var base = gravityBase ?? g
        let k = 1 - exp(-dt / 2.6)
        base.x += (g.x - base.x) * k
        base.z += (g.z - base.z) * k
        gravityBase = base
        let limit = 0.26
        let wantY = min(limit, max(-limit, (g.x - base.x) * 0.9))
        let wantX = min(limit, max(-limit, (g.z - base.z) * 0.9))
        let s = 1 - exp(-dt * 13)
        lean.x += (wantX - lean.x) * s
        lean.y += (wantY - lean.y) * s
    }

    private func ticks() {
        let step = 2 * Double.pi / Double(max(8, segments.count))
        let now = Int((angle / step).rounded(.down))
        guard now != detent else { return }
        detent = now
        if case .rest = spin { return }
        tick(min(1, 0.35 + abs(speed) * 0.05))
    }

    private func tick(_ strength: Double) {
        guard haptics, !endless, clock - lastTick > 0.028 else { return }
        lastTick = clock
        DispatchQueue.main.async { Haptics.tick(strength) }
    }

    // MARK: Výsledek

    private func bump(_ delay: Double) -> Double {
        let x = (clock - pulseAt - delay) / 0.1
        return abs(x) > 4 ? 0 : exp(-x * x)
    }

    private func snapshot(still: Bool) -> PlateFrame {
        var f = PlateFrame()
        let t = still ? 0 : clock
        f.tiltX = 0.157 + sin(t * 0.7) * 0.034 + lean.x + stand.x
        f.tiltY = -0.087 + sin(t * 0.53 + 1) * 0.05 + lean.y
        f.light = 0.5 + f.tiltY * 2.4 + (f.tiltX - stand.x) * 1.4 + sin(t * 0.23) * 0.22 + stand.x * 1.6

        let turned = angle / (2 * Double.pi)
        let radius = 0.5 - Double(LogoGeometry.outerWidth) / 2
        let count = segments.count
        let gapSize = count > 1 && !isArc ? 0.016 / (2 * Double.pi * radius) * max(0, open.x) : 0

        if isArc {
            let lift = max(0, segments[0].lift.x) + bump(0.26) * 0.35
            f.slots = [.init(r: radius, a0: 0, a1: 1, lift: 0)]
            f.outer = [.init(r: radius + spread, a0: turned, a1: turned + min(1, max(0, arc.x)), lift: lift)]
        } else if gapSize < 0.00016, segments.allSatisfy({ $0.lift.x > 0.98 }) {
            // Celé logo bez spár.
            f.outer = [.init(r: radius + spread, a0: 0, a1: 1, lift: 1)]
        } else {
            var order = 0
            for i in 0..<count {
                let s = segments[i]
                let a0 = Double(i) / Double(count) + gapSize / 2 + turned
                let a1 = Double(i + 1) / Double(count) - gapSize / 2 + turned
                f.slots.append(.init(r: radius + spread, a0: a0, a1: a1, lift: 0))
                // Tep slábne s dílkem, ať při zápisu vstupu neskočí.
                let up = max(0, s.lift.x)
                let lift = up + bump(0.24 + Double(order) * 0.045) * 0.5 * min(1, up)
                if s.lift.to > 0.5 { order += 1 }
                let twist = s.reach.x * 0.3
                f.outer.append(.init(r: radius + spread + s.reach.x, a0: a0 + twist, a1: a1 + twist, lift: lift))
            }
        }

        let innerRadius = Double(LogoGeometry.innerDiameter - LogoGeometry.innerWidth) / 2
        f.inner = .init(r: innerRadius, a0: turned, a1: turned + min(1, max(0, inner.x)), lift: 1 + bump(0.2) * 0.55)
        f.dot = max(0, dot.x) + bump(0.04) * 0.18

        let p = (clock - pulseAt) / 0.5
        if !still, p > 0, p < 1 {
            let eased = 1 - pow(1 - p, 3)
            f.wave = (0.1 + 0.27 * eased, (1 - p) * 0.4)
        }
        return f
    }
}

/// Náklon telefonu. Běží, jen když je na obrazovce kotouč.
final class MotionSource {
    static let shared = MotionSource()
    private let manager = CMMotionManager()
    private var users = 0

    var gravity: (x: Double, z: Double)? {
        guard let g = manager.deviceMotion?.gravity else { return nil }
        return (x: g.x, z: g.z)
    }

    func start() {
        users += 1
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1 / 60
        manager.startDeviceMotionUpdates()
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates() }
    }
}

// MARK: - Kreslení

enum PlateRenderer {
    /// Přidá oblouk do společné cesty. Bez vlastního `move` by SwiftUI spojil konec předchozího se začátkem dalšího čarou.
    private static func add(_ a: PlateFrame.Arc, _ size: Double, _ c: CGPoint, radius offset: Double = 0, to path: inout Path) {
        let r = max(0.1, (a.r + offset) * size)
        if a.a1 - a.a0 >= 0.9999 {
            path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            return
        }
        let from = a.a0 * 2 * Double.pi - Double.pi / 2
        let to = a.a1 * 2 * Double.pi - Double.pi / 2
        // Z křivek, ne přes addArc. Ten by od pera k začátku oblouku přidal nepatrnou čárku a z ní při tlustém tahu trčí špička.
        let parts = max(1, Int(((to - from) / (Double.pi / 4)).rounded(.up)))
        let step = (to - from) / Double(parts)
        let k: Double = 4.0 / 3.0 * tan(step / 4)
        /// Bod na kružnici, posunutý o `t` poloměrů ve směru tečny.
        func point(_ angle: Double, _ t: Double) -> CGPoint {
            let x: Double = cos(angle) - t * sin(angle)
            let y: Double = sin(angle) + t * cos(angle)
            return CGPoint(x: Double(c.x) + r * x, y: Double(c.y) + r * y)
        }
        path.move(to: point(from, 0))
        for i in 0..<parts {
            let u = from + step * Double(i)
            let w = u + step
            path.addCurve(to: point(w, 0), control1: point(u, k), control2: point(w, -k))
        }
    }

    private static func disc(_ r: Double, _ c: CGPoint) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    static func draw(_ f: PlateFrame, size s: Double, dot: PlateDot, palette: PlatePalette, in ctx: inout GraphicsContext) {
        let height = 0.085 * s
        let dir = CGPoint(x: sin(f.tiltY), y: -sin(f.tiltX))
        func at(_ z: Double) -> CGPoint { CGPoint(x: dir.x * z, y: dir.y * z) }
        ctx.scaleBy(x: cos(f.tiltY), y: max(0.05, cos(f.tiltX)))

        let outerWidth = Double(LogoGeometry.outerWidth) * s
        let innerWidth = Double(LogoGeometry.innerWidth) * s
        let dotRadius = Double(LogoGeometry.dot) * s / 2
        let outerDepth = height, innerDepth = height * 0.62, dotDepth = height * 0.8
        let visible = f.outer.filter { $0.lift > 0.001 && $0.a1 > $0.a0 + 0.0005 }
        /// Nízký dílek mizí celý najednou: stín, boky i vršek stejnou průhledností, bez skoku na konci.
        func strength(_ a: PlateFrame.Arc) -> Double {
            let t = min(1, a.lift / 0.45)
            return t * t * (3 - 2 * t)
        }
        let solid = visible.filter { strength($0) >= 1 }
        let fading = visible.filter { strength($0) < 1 }
        let inner = f.inner.a1 > f.inner.a0 + 0.0005 ? [f.inner] : []
        let inset = max(0.6, s * 0.0045)

        // Prázdná místa
        func slots(_ arcs: [PlateFrame.Arc], _ width: Double, _ depth: Double) {
            let c = at(-depth)
            var groove = Path(), floor = Path()
            for a in arcs {
                add(a, s, c, to: &groove)
                add(a, s, CGPoint(x: c.x, y: c.y + inset * 0.7), to: &floor)
            }
            ctx.stroke(groove, with: .color(palette.groove), style: StrokeStyle(lineWidth: width))
            ctx.stroke(floor, with: .color(palette.track), style: StrokeStyle(lineWidth: width - inset))
        }
        slots(f.slots, outerWidth, outerDepth)
        slots([.init(r: f.inner.r, a0: 0, a1: 1, lift: 0)], innerWidth, innerDepth)
        if dot != .button { ctx.fill(disc(dotRadius, at(-dotDepth)), with: .color(palette.track)) }

        // Tep
        if let wave = f.wave {
            ctx.stroke(disc(wave.r * s, at(-innerDepth)), with: .color(palette.sideTop.color.opacity(wave.alpha)),
                       lineWidth: max(1, s * 0.006))
        }

        // Stín
        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: s * 0.022))
            var big = Path(), small = Path()
            func shade(_ a: PlateFrame.Arc, _ path: inout Path) {
                let c = at(-outerDepth * 1.2)
                add(a, s, CGPoint(x: c.x, y: c.y + s * 0.02 * min(1.5, a.lift)), to: &path)
            }
            for a in solid { shade(a, &big) }
            for a in fading {
                var one = Path()
                shade(a, &one)
                layer.stroke(one, with: .color(palette.shadow.opacity(strength(a))), style: StrokeStyle(lineWidth: outerWidth * 0.92))
            }
            for a in inner {
                let c = at(-innerDepth * 1.2)
                add(a, s, CGPoint(x: c.x, y: c.y + s * 0.014), to: &small)
            }
            layer.stroke(big, with: .color(palette.shadow), style: StrokeStyle(lineWidth: outerWidth * 0.92))
            layer.stroke(small, with: .color(palette.shadow), style: StrokeStyle(lineWidth: innerWidth))
        }

        // Boky
        let slope = Double(hypot(dir.x, dir.y))
        func sides(_ g: GraphicsContext, _ arcs: [PlateFrame.Arc], _ width: Double, _ depth: Double) {
            guard let tallest = arcs.map(\.lift).max() else { return }
            let count = min(40, max(1, Int((depth * tallest * slope / 0.7).rounded(.up))))
            for i in 0..<count {
                let k = Double(i) / Double(count)
                var path = Path()
                for a in arcs { add(a, s, at(-depth + depth * a.lift * k), to: &path) }
                g.stroke(path, with: .color(palette.sideLow.mixed(palette.sideTop, k).color), style: StrokeStyle(lineWidth: width))
            }
        }
        func sideOfDot() {
            guard f.dot > 0.01 else { return }
            let count = min(30, max(1, Int((dotDepth * f.dot * slope / 0.7).rounded(.up))))
            for i in 0..<count {
                let k = Double(i) / Double(count)
                ctx.fill(disc(dotRadius, at(-dotDepth + dotDepth * f.dot * k)),
                         with: .color(palette.sideLow.mixed(palette.sideTop, k).color))
            }
        }

        // Vršky
        let metal = GraphicsContext.Shading.conicGradient(palette.sheen, center: .zero, angle: .radians(f.light))
        func tops(_ g: GraphicsContext, _ arcs: [PlateFrame.Arc], _ width: Double, _ depth: Double, _ lines: [Double]) {
            guard !arcs.isEmpty else { return }
            var face = Path(), turned = Path(), rim = Path()
            for a in arcs {
                let c = at(-depth + depth * a.lift)
                add(a, s, c, to: &face)
                for q in lines { add(a, s, c, radius: width / s * q, to: &turned) }
                add(a, s, c, radius: width / s / 2 - 0.5 / s, to: &rim)
            }
            g.stroke(face, with: metal, style: StrokeStyle(lineWidth: width))
            g.stroke(turned, with: .color(palette.line.opacity(0.13)), lineWidth: max(0.4, s * 0.0022))
            g.stroke(rim, with: .color(palette.edge.opacity(0.55)), lineWidth: max(0.5, s * 0.0027))
        }
        let turning = [-0.3, -0.06, 0.18]
        for a in fading {
            var faded = ctx
            faded.opacity = strength(a)
            faded.drawLayer { layer in
                sides(layer, [a], outerWidth, outerDepth)
                tops(layer, [a], outerWidth, outerDepth, turning)
            }
        }
        sides(ctx, inner, innerWidth, innerDepth)
        sides(ctx, solid, outerWidth, outerDepth)
        sideOfDot()
        tops(ctx, inner, innerWidth, innerDepth, [-0.12])
        tops(ctx, solid, outerWidth, outerDepth, turning)
        if dot != .button, f.dot > 0.01 {
            let face = disc(dotRadius, at(-dotDepth + dotDepth * f.dot))
            ctx.opacity = min(1, f.dot / 0.34)
            ctx.fill(face, with: metal)
            ctx.stroke(face, with: .color(palette.edge.opacity(0.5)), lineWidth: max(0.5, s * 0.0027))
            ctx.opacity = 1
        }
    }
}

// MARK: - View

struct PlateView: View {
    let size: CGFloat
    let outer: RingFill
    let inner: Double
    var dot: PlateDot = .on
    /// Celé logo bez spár, jak ho mají na profilovce.
    var whole = false
    /// Karta je antracitová v obou režimech.
    var onCard = false
    /// Hlavní kotouč: tep, klapání pod prstem a zvednutí při startu.
    var hero = false
    var endless = false
    var paused = false

    @State private var engine = PlateEngine()
    @State private var revision = 0
    @State private var onScreen = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    private struct Input: Equatable {
        var outer: RingFill
        var inner: Double
        var dot: PlateDot
        var whole: Bool
    }

    private var palette: PlatePalette { onCard ? .card : (scheme == .dark ? .dark : .light) }
    private var stopped: Bool { reduceMotion || paused || !onScreen || phase == .background }

    var body: some View {
        let pad = size * 0.1
        let _ = revision
        TimelineView(.animation(paused: stopped)) { context in
            let frame = engine.frame(at: context.date.timeIntervalSinceReferenceDate / Slow.factor, still: reduceMotion)
            Canvas { ctx, canvas in
                guard let frame else { return }
                ctx.translateBy(x: canvas.width / 2, y: canvas.height / 2)
                PlateRenderer.draw(frame, size: size, dot: dot, palette: palette, in: &ctx)
            }
        }
        .frame(width: size + pad * 2, height: size + pad * 2)
        .overlay {
            if hero {
                Color.clear
                    .contentShape(Circle())
                    .gesture(SpinGesture(engine: engine, side: size + pad * 2))
                    .onTapGesture {
                        engine.pulse()
                        Haptics.light()
                    }
            }
        }
        .padding(-pad)
        .accessibilityHidden(true)
        .onAppear {
            engine.haptics = hero
            engine.heart = hero
            engine.endless = endless
            apply()
            if hero, whole, !reduceMotion { engine.standUp() }
            onScreen = true
            MotionSource.shared.start()
        }
        .onDisappear {
            onScreen = false
            MotionSource.shared.stop()
        }
        .onChange(of: Input(outer: outer, inner: inner, dot: dot, whole: whole)) { apply() }
    }

    private func apply() {
        engine.set(outer, inner: inner, dot: dot != .off, whole: whole)
        revision += 1
    }
}

/// Vodorovný tah kotouč roztočí, svislý nechá stránce na posouvání.
private struct SpinGesture: UIGestureRecognizerRepresentable {
    let engine: PlateEngine
    let side: CGFloat

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let place = context.converter.localLocation
        let p = CGPoint(x: place.x - side / 2, y: place.y - side / 2)
        let v = pan.velocity(in: pan.view)
        let last = context.coordinator.last
        switch pan.state {
        case .began:
            engine.grab()
        case .changed:
            engine.turn(by: angular(last, CGPoint(x: p.x - last.x, y: p.y - last.y)), speed: angular(p, v))
        case .ended, .cancelled, .failed:
            engine.release(speed: angular(p, v))
        default:
            break
        }
        context.coordinator.last = p
    }

    /// Úhlová rychlost z posunu. U středu se nesmí rozletět.
    private func angular(_ p: CGPoint, _ d: CGPoint) -> Double {
        let least = pow(side * 0.24, 2)
        return Double((p.x * d.y - p.y * d.x) / max(least, p.x * p.x + p.y * p.y))
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var last = CGPoint.zero

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }
    }
}
