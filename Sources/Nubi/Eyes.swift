import SwiftUI

// Nubi's eyes, carried over from the mockup. They are drawn in a 40 by 40 box.
enum Mood: String { case idle, locked, thinking, working, needsYou = "needs you", done, error, asleep }

struct Eye {
    var x = 0.0, y = 20.0, w = 12.8, h = 23.5
    var bend = 0.0, cut = 0.0, r = 1.0, px = 0.0, py = 0.0, cross = 0.0, tilt = 0.0, spin = 0.0
}

private func ease(_ t: Double) -> Double { t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t) }
private func out(_ t: Double) -> Double { 1 - pow(1 - min(1, max(0, t)), 3) }
private func bump(_ t: Double, _ at: Double, _ len: Double) -> Double {
    let k = (t - at) / len
    return k <= 0 || k >= 1 ? 0 : sin(.pi * k)
}
private func wrap(_ t: Double, _ n: Double) -> Double { t.truncatingRemainder(dividingBy: n) }

// Eyes jump between points and rest on them.
private func look(_ time: Double, _ keys: [(Double, Double, Double)], _ loop: Double, _ glide: Double) -> (Double, Double) {
    let t = wrap(time, loop)
    let i = keys.lastIndex { t >= $0.0 } ?? 0
    let q = keys[i], p = keys[i > 0 ? i - 1 : keys.count - 1]
    let k = ease((t - q.0) / glide)
    return (p.1 + (q.1 - p.1) * k, p.2 + (q.2 - p.2) * k)
}

func pose(_ mood: Mood, _ t: Double) -> [Eye] {
    var a = Eye(x: 11.4), b = Eye(x: 28.6)
    var blink = 0.0, hop = 0.0, squash = 0.0

    func both(_ change: (inout Eye) -> Void) { change(&a); change(&b) }
    func to(_ p: Double, _ q: Double) {
        func move(_ e: inout Eye, _ side: Double) {
            e.x += p * 0.42; e.y += q * 0.6; e.px += p * 0.62; e.py += q * 0.75
            let near = side * p / 6
            e.w *= 1 - 0.16 * max(0, near)
            e.h *= 1 - 0.13 * max(0, near) + 0.05 * max(0, -near)
        }
        move(&a, -1); move(&b, 1)
    }

    switch mood {
    case .idle:
        let l = look(t, [(0, 0, 0), (2.6, -4.4, 0.4), (3.7, 4.4, 0.4), (4.9, 0, 0)], 8, 0.7)
        to(l.0, l.1)
        both { $0.r = 0.5 + 0.16 * sin(t * 1.1) }
        blink = max(bump(wrap(t, 8), 1.3, 0.42), bump(wrap(t, 8), 6.4, 0.5))
    case .locked:
        // Thin closed lids. Every 9 s one eye opens for a moment.
        let n = sin(t * 1.3), u = wrap(t, 9), open = ease((u - 4.6) / 0.35) - ease((u - 6.9) / 0.3)
        a.x = 10.4; b.x = 29.6
        both { $0.r = 0; $0.w = 12.6; $0.h = 2.9; $0.bend = -3.9 - n * 0.25; $0.y += 3.5 + n * 0.5 }
        b.h += 15.1 * open; b.y -= 1.5 * open; b.r = 0.75 * open; b.px = u > 5.7 ? -2.2 : 1.8
    case .thinking:
        let u = wrap(t, 3.6), s = ease(u / 0.3) - ease((u - 1.8) / 0.3)
        a.h *= 1 - 0.36 * s; b.h *= 0.64 + 0.36 * s
        let l = look(t, [(0, -4.4, -4.6), (0.8, -2, -5.8), (1.8, 4.4, -4.6), (2.7, 2, -5.8)], 3.6, 0.4)
        to(l.0, l.1)
        both { $0.r = 0.62; $0.spin = t * 2.6 }
        a.tilt = -5 * (1 - s); b.tilt = 5 * s
        blink = bump(u, 1.72, 0.18)
    case .working:
        let u = wrap(t, 1.7), line = Int(t / 1.7) % 3
        let step = min(4, floor(u / 0.27)), k = out((u - step * 0.27) / 0.09)
        let across = u < 1.35 ? -5 + 2.5 * max(0, step - 1 + k) : 5 - 10 * ease((u - 1.35) / 0.28)
        both { $0.cut = 0.3; $0.y -= 1.6; $0.py = 2.4; $0.r = 0.55 }
        to(across, Double(line) * 0.9 - 0.6)
        blink = line == 2 ? bump(u, 1.4, 0.18) : 0
    case .needsYou:
        let u = wrap(t, 2.2)
        func jump(_ at: Double, _ len: Double, _ n: Double) -> Double {
            let k = (u - at) / len
            return k > 0 && k < 1 ? n * 4 * k * (1 - k) : 0
        }
        hop = jump(0.12, 0.36, 4.4) + jump(0.54, 0.28, 2.2)
        squash = bump(u, 0, 0.16) * 0.24 + bump(u, 0.46, 0.12) * 0.22 + bump(u, 0.8, 0.16) * 0.15 - hop / 5 * 0.12
        both { $0.y += 2.2; $0.w = 14.2; $0.h = 28.5; $0.r = 1.15 }
    case .done:
        let k = exp(-t * 3.2) * sin(t * 15) * 2.4, n = bump(wrap(t, 5), 2.4, 0.5)
        a.x = 10.6; b.x = 29.4
        both { $0.r = 0; $0.w = 13.6; $0.h = 5; $0.bend = 7 + n * 2; $0.y += 1 - k - 2.2 * n }
    case .error:
        let s = ease(t / 0.15) * exp(-t * 3.4) * sin(t * 34) * 2.8
        a.x = 10.8; b.x = 29.2
        both { $0.r = 0; $0.w = 16; $0.h = 4.8; $0.cross = 45; $0.x += s }
    case .asleep:
        let z = sin(t * 1.35)
        a.x = 9.4; b.x = 24.6
        both { $0.r = 0; $0.w = 12.6; $0.h = 2.9; $0.bend = -3.9 - z * 0.3; $0.y += 6.5 + z * 0.9 }
    }
    both {
        $0.h = max(3.4, $0.h * (1 - 0.9 * blink)); $0.w *= 1 + 0.14 * blink; $0.y -= hop
        let full = $0.h
        $0.h *= 1 - squash; $0.w *= 1 + squash * 0.8; $0.y += (full - $0.h) / 2
    }
    return [a, b]
}

// The pose already moves. A spring carries only the change from one mood to the next.
@MainActor
final class EyeBrain {
    private static let keys: [(WritableKeyPath<Eye, Double>, Double, Double)] = [
        (\.x, 330, 20), (\.y, 330, 20), (\.w, 330, 20), (\.h, 330, 20), (\.bend, 330, 20), (\.cut, 420, 38), (\.r, 420, 38),
        (\.px, 330, 20), (\.py, 330, 20), (\.cross, 260, 22), (\.tilt, 330, 20),
    ]
    private var mood: Mood?
    private var t = 0.0
    private var last: Date?
    private var gap = [[(x: Double, v: Double)]](repeating: .init(repeating: (0, 0), count: 11), count: 2)
    private var now: [Eye] = []
    private(set) var sleep = 0.0
    /// How far the screen is on, and how far the color is gone: 0 to 1.
    private(set) var lit = 0.0, grey = 0.0
    var time: Double { t }

    func frame(_ next: Mood, at date: Date, still: Bool, lit on: Bool, grey off: Bool) -> [Eye] {
        let on = on ? 1.0 : 0, off = off ? 1.0 : 0
        if still { sleep = next == .asleep ? 1 : 0; lit = on; grey = off; t = 0.6; return pose(next, 0.6) }
        if last == nil { lit = on; grey = off }
        let dt = min(0.05, max(0, last.map { date.timeIntervalSince($0) } ?? 0))
        lit += (on - lit) * min(1, dt * 6); grey += (off - grey) * min(1, dt * 6)
        last = date
        if let mood, mood != next {
            let start = pose(next, 0)
            for i in 0..<2 { for (n, key) in Self.keys.enumerated() { gap[i][n] = (now[i][keyPath: key.0] - start[i][keyPath: key.0], 0) } }
            t = 0
        }
        mood = next
        t += dt
        sleep += ((next == .asleep ? 1 : 0) - sleep) * min(1, dt * 5)
        let h = dt / 4
        for _ in 0..<4 {
            for i in 0..<2 {
                for (n, key) in Self.keys.enumerated() {
                    gap[i][n].v += (-key.1 * gap[i][n].x - key.2 * gap[i][n].v) * h
                    gap[i][n].x += gap[i][n].v * h
                }
            }
        }
        now = pose(next, t).enumerated().map { i, eye in
            var e = eye
            for (n, key) in Self.keys.enumerated() { e[keyPath: key.0] += gap[i][n].x }
            e.r = max(0, e.r); e.h = max(2.5, e.h); e.w = max(4, e.w)
            return e
        }
        return now
    }
}

// Open eyes are tall ovals; flat ones become round-ended bars around a middle line that can bend.
private func outline(_ e: Eye, turn: Double) -> Path {
    let r = min(e.w, e.h) / 2, soft = ease((e.h - 5) / 5), bend = e.bend * (1 - soft), lid = -e.h / 2 + e.h * max(0, e.cut)
    var top: [CGPoint] = [], bottom: [CGPoint] = []
    for i in 0...36 {
        let u = -cos(.pi * Double(i) / 36), x = u * e.w / 2
        let over = max(0, abs(x) - (e.w / 2 - r))
        let bar = max(0, (e.h / 2 - r) + max(0, r * r - over * over).squareRoot())
        let oval = e.h / 2 * pow(max(0, 1 - pow(abs(u), 2.15)), 1 / 2.15)
        let half = (1 - soft) * bar + soft * oval
        let middle = bend * (u * u - 0.45), slope = 2 * bend * u / (e.w / 2), length = (1 + slope * slope).squareRoot()
        let dx = slope / length * half, dy = half / length
        top.append(CGPoint(x: x + dx, y: middle - dy))
        bottom.append(CGPoint(x: x - dx, y: middle + dy))
    }
    let points = (top + bottom.reversed()).map { p -> CGPoint in
        guard e.cut > 0.01 else { return p }
        let k = 2 * p.x / e.w, edge = lid + e.h * 0.17 * min(1, e.cut * 4) * k * k
        return CGPoint(x: p.x, y: max(p.y, min(e.h / 2, edge)))
    }
    var path = Path()
    path.addLines(points)
    path.closeSubpath()
    return path.applying(CGAffineTransform(translationX: e.x, y: e.y).rotated(by: (turn + e.tilt) * .pi / 180))
}

/// Draws in a 40 by 40 box. The eyes are light on a dark body, in both themes.
func paintEyes(_ g: GraphicsContext, _ eyes: [Eye], ink: Color, lidWidth: Double, time: Double, sleep: Double) {
    if sleep > 0.03 {
        for o in [0.0, 0.5] {
            let v = wrap(time / 3.4 + o, 1), q = 1.9 + 3 * v, x = 27.5 + 8.5 * v + sin(v * 6) * 0.6, y = 19 - 14.5 * v
            var z = Path()
            z.move(to: CGPoint(x: x - q * 0.6, y: y - q * 0.62)); z.addLine(to: CGPoint(x: x + q * 0.6, y: y - q * 0.62))
            z.addLine(to: CGPoint(x: x - q * 0.6, y: y + q * 0.62)); z.addLine(to: CGPoint(x: x + q * 0.6, y: y + q * 0.62))
            let alpha = sleep * min(1, v * 5) * min(1, (1 - v) * 3.2)
            g.stroke(z, with: .color(ink.opacity(alpha)), style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
        }
    }
    for e in eyes {
        let open = ease((e.h - 5) / 6), white = outline(e, turn: e.cross)
        g.fill(white, with: .color(ink))
        if abs(e.cross) > 0.5 { g.fill(outline(e, turn: -e.cross), with: .color(ink)) }
        if open < 0.02 || e.r < 0.05 { continue }
        var c = g
        c.clip(to: white)
        let wide = min(1.2, e.r), grown = 0.4 + 0.6 * open
        let rx = min(3.3 + 1.1 * wide, e.w * 0.37) * grown, ry = min(5.6 + 1.3 * wide, e.h * 0.34) * grown
        let mx = max(0, e.w / 2 - rx - 1), my = max(0, e.h / 2 - ry - 1.4)
        let x = e.x + max(-mx, min(mx, e.px)), y = e.y + max(-my, min(my, e.py))
        c.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(RGB(0x14110e).color))
        if open > 0.6 {
            // The glint is a small moon with a star beside it.
            let u = e.spin == 0 ? -0.8 : e.spin - 0.8, m = 1.35 + 0.35 * wide
            var moon = c
            moon.translateBy(x: x + cos(u) * rx * 0.3, y: y + sin(u) * ry * 0.44)
            moon.rotate(by: .radians(-0.6))
            var crescent = Path()
            crescent.addArc(center: .zero, radius: m, startAngle: .radians(-1.9), endAngle: .radians(1.9), clockwise: false)
            crescent.addArc(center: CGPoint(x: -m * 0.75, y: 0), radius: m * 1.05, startAngle: .radians(1.12), endAngle: .radians(-1.12), clockwise: true)
            crescent.closeSubpath()
            moon.fill(crescent, with: .color(ink))
            let q = (0.62 + 0.18 * sin(time * 2.2)) * (0.7 + 0.3 * wide)
            let sx = x - cos(u) * rx * 0.42, sy = y - sin(u) * ry * 0.4
            var star = Path()
            star.addLines((0..<8).map { i in
                let l = i % 2 == 0 ? q : q * 0.36, v = Double(i) * .pi / 4
                return CGPoint(x: sx + sin(v) * l, y: sy - cos(v) * l)
            })
            c.fill(star, with: .color(ink))
        }
        // The upper lid as a line, so that a half-closed eye does not look like a cup.
        guard e.cut > 0.05 else { continue }
        let lid = -e.h / 2 + e.h * e.cut, curve = e.h * 0.17 * min(1, e.cut * 4)
        var u = 1.0
        while u > 0.3 && abs(lid + curve * u * u) > e.h / 2 * (1 - u * u).squareRoot() { u -= 0.02 }
        var line = Path()
        line.addLines((0...16).map { i in
            let v = -u + u * Double(i) / 8
            return CGPoint(x: e.x + v * e.w / 2, y: e.y + lid + curve * v * v)
        })
        g.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: lidWidth, lineCap: .round))
    }
}
