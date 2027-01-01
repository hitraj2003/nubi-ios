import SwiftUI

struct RGB {
    var r, g, b: Double
    init(_ hex: UInt32) { r = Double(hex >> 16 & 255) / 255; g = Double(hex >> 8 & 255) / 255; b = Double(hex & 255) / 255 }
    var color: Color { Color(red: r, green: g, blue: b) }
    func mixed(_ to: RGB, _ k: Double) -> RGB {
        var it = self
        it.r += (to.r - r) * k; it.g += (to.g - g) * k; it.b += (to.b - b) * k
        return it
    }
}

/// The colors to choose from for the arc of a PC.
let arcs: [(name: String, hex: UInt32)] = [("Orange", 0xdd7755), ("Green", 0x3f9d8f), ("Blue", 0x6a8fdc), ("Yellow", 0xe0b02e), ("Pink", 0xd9698f), ("Violet", 0x9b7bf3)]

// The PC with Nubi's ghost on its screen, from `scene` in docs/mockups/2026-12-30-phone-app.html. Drawn in a box of 120 by 88.
struct Picture: View {
    /// `card`: only the ghost, on a light card.
    enum Kind { case laptop, desk, card }
    let mood: Mood
    var width: CGFloat
    var kind = Kind.card
    var lit = true
    var grey = false
    var arc = arcs[0].hex
    @State private var brain = EyeBrain()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: still)) { line in
            let eyes = brain.frame(mood, at: line.date, still: still, lit: lit, grey: grey)
            let now = Now(eyes: eyes, time: brain.time, sleep: brain.sleep, lit: brain.lit, grey: brain.grey, day: scheme == .light)
            Canvas { g, box in
                var g = g
                g.scaleBy(x: box.width / 120, y: box.width / 120)
                paint(g, now)
            }
        }
        .frame(width: width, height: width * 88 / 120)
        .accessibilityElement()
        .accessibilityLabel("Nubi, \(mood.rawValue)")
    }

    private struct Now { let eyes: [Eye]; let time, sleep, lit, grey: Double; let day: Bool }

    private func paint(_ g: GraphicsContext, _ now: Now) {
        let lit = now.lit, t = now.time
        func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> Path { Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r) }
        let glass = kind == .card ? box(13, 4, 94, 80, 18) : box(13, 4, 94, 70, 6.5)
        if kind != .card {
            let metal = RGB(now.day ? 0xc6bba8 : 0x4d463d).color
            var foot = Path()
            if kind == .laptop {
                foot.move(to: CGPoint(x: 12, y: 77)); foot.addLine(to: CGPoint(x: 108, y: 77)); foot.addLine(to: CGPoint(x: 117, y: 84))
                foot.addQuadCurve(to: CGPoint(x: 114, y: 86.5), control: CGPoint(x: 117, y: 86.5)); foot.addLine(to: CGPoint(x: 6, y: 86.5))
                foot.addQuadCurve(to: CGPoint(x: 3, y: 84), control: CGPoint(x: 3, y: 86.5)); foot.closeSubpath()
                g.fill(foot, with: .color(metal))
                g.fill(box(50, 78.5, 20, 2.2, 1.1), with: .color(RGB(now.day ? 0xa99e8a : 0x2f2a24).color))
            } else {
                foot.addLines([CGPoint(x: 52, y: 76), CGPoint(x: 68, y: 76), CGPoint(x: 70, y: 84), CGPoint(x: 50, y: 84)]); foot.closeSubpath()
                g.fill(foot, with: .color(metal))
                g.fill(box(40, 83, 40, 3.5, 1.75), with: .color(metal))
            }
            g.fill(box(10, 1, 100, 76, 9), with: .color(RGB(now.day ? 0x1d1b17 : 0x0a0908).color))
            if !now.day { g.stroke(box(10.5, 1.5, 99, 75, 8.5), with: .color(RGB(0x5a5248).color), lineWidth: 1) }
        }
        var s = g
        s.clip(to: glass)
        s.fill(glass, with: .color(RGB(0x1b1815).mixed(RGB(0xfdfbf6), lit).color))

        let e = now.eyes, dip = (e[0].y + e[1].y) / 2 - 20, rise = mood == .needsYou || mood == .done ? min(0, dip) : 0, breath = sin(t * 1.6) * 0.5
        let x = 60 + (e[0].px + e[1].px) / 2 * 0.35, y = 44 + rise * 0.9 + (1 - lit) * 4
        // The arc is the notch over its head. It runs round while the PC is being reached.
        let part = mood == .thinking && !still ? min(1, t.truncatingRemainder(dividingBy: 1.8) / 1.2) : 1
        var round = Path()
        round.addArc(center: CGPoint(x: 60, y: 46), radius: 35, startAngle: .radians(.pi), endAngle: .radians(.pi * (1 + max(0.001, part))), clockwise: false)
        s.stroke(round, with: .color(RGB(arc).mixed(RGB(0x6d665b), now.grey).color.opacity(0.38 + 0.62 * lit)), style: StrokeStyle(lineWidth: 5.4, lineCap: .round))

        let wob = sin(t * 2.1) * 0.7, l = x - 25 - breath * 0.3, r = x + 25 + breath * 0.3, top = y - 24 - breath
        var ghost = Path()
        ghost.move(to: CGPoint(x: x - 31 + wob, y: 92))
        ghost.addQuadCurve(to: CGPoint(x: x - 25, y: 72), control: CGPoint(x: x - 25, y: 84))
        ghost.addLine(to: CGPoint(x: l, y: y + 3))
        ghost.addCurve(to: CGPoint(x: x, y: top), control1: CGPoint(x: l, y: y - 13), control2: CGPoint(x: x - 14, y: top))
        ghost.addCurve(to: CGPoint(x: r, y: y + 3), control1: CGPoint(x: x + 14, y: top), control2: CGPoint(x: r, y: y - 13))
        ghost.addLine(to: CGPoint(x: x + 25, y: 72))
        ghost.addQuadCurve(to: CGPoint(x: x + 31 + wob, y: 92), control: CGPoint(x: x + 25, y: 84))
        ghost.closeSubpath()
        s.fill(ghost, with: .color(RGB(0x0d0b0a).mixed(RGB(0x0a0908), lit).color))

        var face = s
        face.translateBy(x: 60 - 20 * 0.88, y: 46 - 20 * 0.88 + (1 - lit) * 3 + rise * 0.25)
        face.scaleBy(x: 0.88, y: 0.88)
        let ink = RGB(0xf5c842).mixed(RGB(0xffffff), lit).mixed(RGB(0x8b8375), now.grey)
        paintEyes(face, e, ink: ink.color, lidWidth: width <= 80 ? 2 : 1.7, time: t, sleep: now.sleep)
        // Light falls on the screen while it turns on.
        if kind != .card && lit > 0.02 && lit < 0.98 { s.fill(glass, with: .color(.white.opacity(sin(lit * .pi) * 0.5))) }
    }
}
