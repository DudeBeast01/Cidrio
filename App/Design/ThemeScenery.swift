import SwiftUI

// Every picture here is drawn with paths, so themes cost no image files and
// stay sharp at any size.

/// A number between 0 and 1 that is always the same for the same inputs.
private func rnd(_ i: Int, _ salt: Double = 0) -> CGFloat {
    let v = sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453
    return CGFloat(v - floor(v))
}

private func starPath(center: CGPoint, radius: CGFloat) -> Path {
    var path = Path()
    for i in 0..<10 {
        let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
        let r = i % 2 == 0 ? radius : radius * 0.45
        let point = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    path.closeSubpath()
    return path
}

private func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
}

// MARK: - The whole picture

/// A theme's sky, scenery and (optionally) moving particles.
struct ThemeScene: View {
    let theme: AppTheme
    var animated: Bool = true

    var body: some View {
        ZStack {
            LinearGradient(colors: ThemeScene.sky(theme), startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                var c = ctx
                switch theme {
                case .cidrio: break
                case .christmas: ThemeScene.drawChristmas(&c, size)
                case .beach: ThemeScene.drawBeach(&c, size)
                case .future: ThemeScene.drawFuture(&c, size)
                }
            }
            if animated { ThemeParticles(theme: theme) }
        }
        .accessibilityHidden(true)
    }

    static func sky(_ theme: AppTheme) -> [Color] {
        switch theme {
        case .cidrio: [Color(hex: "0A84FF"), Color(hex: "5E5CE6")]
        case .christmas: [Color(hex: "0A1A2E"), Color(hex: "123B3A"), Color(hex: "1B5546")]
        case .beach: [Color(hex: "BFEFFF"), Color(hex: "FFF3D6"), Color(hex: "7FD6DE")]
        case .future: [Color(hex: "07021A"), Color(hex: "1A0845"), Color(hex: "5A116B")]
        }
    }

    // MARK: Christmas

    private static func fir(_ c: inout GraphicsContext, x: CGFloat, base: CGFloat, h: CGFloat, shade: Double, seed: Int) {
        c.fill(
            Path(CGRect(x: x - h * 0.04, y: base - h * 0.12, width: h * 0.08, height: h * 0.12)),
            with: .color(Color(hex: "4A2C1A"))
        )
        for tier in 0..<3 {
            let top = base - h * 0.92 + CGFloat(tier) * h * 0.26
            let bottom = top + h * 0.5
            let half = h * (0.2 + 0.1 * CGFloat(tier))
            var triangle = Path()
            triangle.move(to: CGPoint(x: x, y: top))
            triangle.addLine(to: CGPoint(x: x - half, y: bottom))
            triangle.addLine(to: CGPoint(x: x + half, y: bottom))
            triangle.closeSubpath()
            c.fill(triangle, with: .color(Color(hex: "1F7A44").opacity(shade)))
            // Snow along the lower edge of the tier.
            var snow = Path()
            snow.move(to: CGPoint(x: x - half, y: bottom))
            snow.addLine(to: CGPoint(x: x + half, y: bottom))
            c.stroke(snow, with: .color(.white.opacity(0.85 * shade)), lineWidth: max(2, h * 0.02))
            // Fairy lights.
            for k in 0..<5 {
                let t = rnd(seed * 31 + tier * 7 + k, 1)
                let y = top + (bottom - top) * (0.35 + 0.6 * t)
                let reach = half * ((y - top) / (bottom - top))
                let px = x + (rnd(seed * 17 + tier * 5 + k, 2) * 2 - 1) * reach * 0.85
                let colours = ["FFD84D", "FF4D5E", "FFFFFF", "6EC1FF"]
                let colour = Color(hex: colours[(seed + tier + k) % colours.count])
                c.fill(ellipse(px, y, h * 0.018, h * 0.018), with: .color(colour.opacity(shade)))
            }
        }
        c.fill(starPath(center: CGPoint(x: x, y: base - h * 0.94), radius: h * 0.06),
               with: .color(Color(hex: "FFD84D").opacity(shade)))
    }

    private static func drawChristmas(_ c: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        // Stars and a pale moon.
        for i in 0..<28 {
            c.fill(ellipse(rnd(i) * w, rnd(i, 1) * h * 0.45, 1.2, 1.2), with: .color(.white.opacity(0.5 + 0.4 * rnd(i, 2))))
        }
        c.fill(ellipse(w * 0.8, h * 0.14, w * 0.07, w * 0.07), with: .color(Color(hex: "F4F1DE").opacity(0.9)))
        // Snowy hills.
        c.fill(ellipse(w * 0.2, h * 1.02, w * 0.75, h * 0.16), with: .color(Color(hex: "C9DDF0")))
        c.fill(ellipse(w * 0.85, h * 1.04, w * 0.7, h * 0.15), with: .color(Color(hex: "E8F2FB")))
        // Trees, small and far first.
        let groundY = h * 0.93
        let row: [(CGFloat, CGFloat, Double)] = [(0.08, 0.26, 0.6), (0.9, 0.3, 0.6), (0.3, 0.22, 0.7), (0.72, 0.24, 0.7)]
        for (i, t) in row.enumerated() {
            fir(&c, x: w * t.0, base: groundY - h * 0.05, h: h * t.1, shade: t.2, seed: i)
        }
        fir(&c, x: w * 0.18, base: groundY, h: h * 0.4, shade: 1, seed: 11)
        fir(&c, x: w * 0.62, base: groundY + h * 0.01, h: h * 0.46, shade: 1, seed: 12)
        fir(&c, x: w * 0.93, base: groundY, h: h * 0.34, shade: 1, seed: 13)
        // Presents under the big tree.
        let gifts: [(CGFloat, CGFloat, String)] = [(0.52, 0.05, "FF4D5E"), (0.58, 0.04, "6EC1FF"), (0.7, 0.055, "FFD84D")]
        for g in gifts {
            let side = h * g.1
            let rect = CGRect(x: w * g.0, y: groundY - side + h * 0.04, width: side, height: side)
            c.fill(Path(rect), with: .color(Color(hex: g.2)))
            c.fill(Path(CGRect(x: rect.midX - side * 0.07, y: rect.minY, width: side * 0.14, height: side)), with: .color(.white.opacity(0.9)))
        }
    }

    // MARK: Beach and reef

    private static func coral(_ c: inout GraphicsContext, x: CGFloat, base: CGFloat, h: CGFloat, colour: Color) {
        for j in -2...2 {
            let tip = CGPoint(x: x + CGFloat(j) * h * 0.28, y: base - h * (0.7 + 0.08 * CGFloat(2 - abs(j))))
            var branch = Path()
            branch.move(to: CGPoint(x: x, y: base))
            branch.addQuadCurve(to: tip, control: CGPoint(x: x + CGFloat(j) * h * 0.05, y: base - h * 0.5))
            c.stroke(branch, with: .color(colour), style: StrokeStyle(lineWidth: h * 0.09, lineCap: .round))
            c.fill(ellipse(tip.x, tip.y, h * 0.07, h * 0.07), with: .color(colour))
        }
    }

    private static func fan(_ c: inout GraphicsContext, x: CGFloat, base: CGFloat, r: CGFloat, colour: Color) {
        for k in 0..<9 {
            let a = Double.pi + Double.pi * Double(k) / 8
            var ray = Path()
            ray.move(to: CGPoint(x: x, y: base))
            ray.addLine(to: CGPoint(x: x + CGFloat(cos(a)) * r, y: base + CGFloat(sin(a)) * r))
            c.stroke(ray, with: .color(colour), style: StrokeStyle(lineWidth: max(2, r * 0.07), lineCap: .round))
        }
        var rim = Path()
        rim.addArc(center: CGPoint(x: x, y: base), radius: r, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        c.stroke(rim, with: .color(colour), lineWidth: max(2, r * 0.06))
    }

    private static func fish(_ c: inout GraphicsContext, x: CGFloat, y: CGFloat, s: CGFloat, colour: Color, facingRight: Bool) {
        let d: CGFloat = facingRight ? 1 : -1
        c.fill(ellipse(x, y, s, s * 0.55), with: .color(colour))
        var tail = Path()
        tail.move(to: CGPoint(x: x - d * s * 0.8, y: y))
        tail.addLine(to: CGPoint(x: x - d * s * 1.5, y: y - s * 0.55))
        tail.addLine(to: CGPoint(x: x - d * s * 1.5, y: y + s * 0.55))
        tail.closeSubpath()
        c.fill(tail, with: .color(colour))
        c.fill(Path(CGRect(x: x + d * s * 0.2 - s * 0.08, y: y - s * 0.5, width: s * 0.16, height: s * 1.0)), with: .color(.white.opacity(0.8)))
        c.fill(ellipse(x + d * s * 0.62, y - s * 0.12, s * 0.09, s * 0.09), with: .color(.black))
    }

    private static func drawBeach(_ c: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        let horizon = h * 0.5
        // Sun and its glow.
        let sun = CGPoint(x: w * 0.78, y: h * 0.17)
        c.fill(
            ellipse(sun.x, sun.y, w * 0.3, w * 0.3),
            with: .radialGradient(Gradient(colors: [Color(hex: "FFE08A").opacity(0.7), .clear]), center: sun, startRadius: 0, endRadius: w * 0.3)
        )
        c.fill(ellipse(sun.x, sun.y, w * 0.09, w * 0.09), with: .color(Color(hex: "FFC83D")))
        // Sea, then the underwater part going deeper.
        c.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)),
               with: .linearGradient(Gradient(colors: [Color(hex: "35C7D6"), Color(hex: "0E7C9B"), Color(hex: "073B5C")]),
                                     startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: h)))
        for row in 0..<3 {
            var wave = Path()
            let y = horizon + CGFloat(row) * h * 0.012 + 2
            wave.move(to: CGPoint(x: 0, y: y))
            var x: CGFloat = 0
            while x < w {
                wave.addQuadCurve(to: CGPoint(x: x + w * 0.08, y: y), control: CGPoint(x: x + w * 0.04, y: y - h * 0.008))
                x += w * 0.08
            }
            c.stroke(wave, with: .color(.white.opacity(0.55 - 0.15 * Double(row))), lineWidth: 1.5)
        }
        // A little island with a palm.
        c.fill(ellipse(w * 0.16, horizon + 2, w * 0.2, h * 0.02), with: .color(Color(hex: "F2D49B")))
        let foot = CGPoint(x: w * 0.15, y: horizon)
        let crown = CGPoint(x: w * 0.2, y: horizon - h * 0.2)
        var trunk = Path()
        trunk.move(to: foot)
        trunk.addQuadCurve(to: crown, control: CGPoint(x: w * 0.11, y: horizon - h * 0.1))
        c.stroke(trunk, with: .color(Color(hex: "7A4B2A")), style: StrokeStyle(lineWidth: max(5, w * 0.018), lineCap: .round))
        for angle in [-165.0, -130.0, -95.0, -55.0, -20.0, 10.0] {
            let a = angle * .pi / 180
            let len = w * 0.17
            var frond = Path()
            frond.move(to: crown)
            frond.addQuadCurve(
                to: CGPoint(x: crown.x + CGFloat(cos(a)) * len, y: crown.y + CGFloat(sin(a)) * len + len * 0.35),
                control: CGPoint(x: crown.x + CGFloat(cos(a)) * len * 0.6, y: crown.y + CGFloat(sin(a)) * len * 0.9 - len * 0.1)
            )
            c.stroke(frond, with: .color(Color(hex: "2E9E4F")), style: StrokeStyle(lineWidth: max(4, w * 0.016), lineCap: .round))
        }
        c.fill(ellipse(crown.x - 4, crown.y + 6, 5, 5), with: .color(Color(hex: "5B3A1E")))
        c.fill(ellipse(crown.x + 5, crown.y + 8, 5, 5), with: .color(Color(hex: "5B3A1E")))
        // The reef.
        let sand = h * 0.985
        c.fill(ellipse(w * 0.5, h * 1.03, w * 0.7, h * 0.07), with: .color(Color(hex: "D9B77A").opacity(0.9)))
        let corals: [(CGFloat, CGFloat, String)] = [
            (0.1, 0.16, "FF6F91"), (0.3, 0.12, "FFA94D"), (0.52, 0.19, "B66DFF"),
            (0.74, 0.14, "FF6F91"), (0.9, 0.17, "FFA94D"),
        ]
        for item in corals {
            coral(&c, x: w * item.0, base: sand, h: h * item.1, colour: Color(hex: item.2))
        }
        fan(&c, x: w * 0.4, base: sand, r: h * 0.09, colour: Color(hex: "FF5C8A"))
        fan(&c, x: w * 0.64, base: sand, r: h * 0.07, colour: Color(hex: "7B6DFF"))
        fish(&c, x: w * 0.3, y: h * 0.72, s: w * 0.04, colour: Color(hex: "FF9F1C"), facingRight: true)
        fish(&c, x: w * 0.7, y: h * 0.66, s: w * 0.032, colour: Color(hex: "FFD166"), facingRight: false)
        fish(&c, x: w * 0.55, y: h * 0.78, s: w * 0.025, colour: Color(hex: "4CC9F0"), facingRight: true)
    }

    // MARK: 2099

    private static func drawFuture(_ c: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        for i in 0..<40 {
            c.fill(ellipse(rnd(i, 3) * w, rnd(i, 4) * h * 0.5, 1, 1), with: .color(.white.opacity(0.35 + 0.5 * rnd(i, 5))))
        }
        // The ringed planet.
        let planet = CGPoint(x: w * 0.27, y: h * 0.2)
        let pr = w * 0.13
        c.fill(
            ellipse(planet.x, planet.y, pr, pr),
            with: .linearGradient(Gradient(colors: [Color(hex: "FF8A5B"), Color(hex: "C0267E")]),
                                  startPoint: CGPoint(x: planet.x, y: planet.y - pr), endPoint: CGPoint(x: planet.x, y: planet.y + pr))
        )
        var ringContext = c
        ringContext.translateBy(x: planet.x, y: planet.y)
        ringContext.rotate(by: .degrees(-18))
        ringContext.stroke(ellipse(0, 0, pr * 1.9, pr * 0.42), with: .color(Color(hex: "5EF3FF").opacity(0.85)), lineWidth: 3)
        ringContext.stroke(ellipse(0, 0, pr * 1.6, pr * 0.34), with: .color(Color(hex: "FFFFFF").opacity(0.35)), lineWidth: 1.5)

        // Skyline, far then near.
        let ground = h * 0.78
        c.fill(
            Path(CGRect(x: 0, y: ground - h * 0.1, width: w, height: h * 0.1)),
            with: .linearGradient(Gradient(colors: [.clear, Color(hex: "FF3DCB").opacity(0.45)]),
                                  startPoint: CGPoint(x: 0, y: ground - h * 0.1), endPoint: CGPoint(x: 0, y: ground))
        )
        for layer in 0..<2 {
            let body = layer == 0 ? Color(hex: "1A0B3D") : Color(hex: "0E0626")
            var x: CGFloat = layer == 0 ? -10 : 0
            var i = layer * 100
            while x < w {
                let bw = w * (0.05 + 0.06 * rnd(i, 6))
                let bh = h * (layer == 0 ? 0.14 + 0.2 * rnd(i, 7) : 0.08 + 0.16 * rnd(i, 7))
                let rect = CGRect(x: x, y: ground - bh, width: bw, height: bh)
                c.fill(Path(rect), with: .color(body))
                if layer == 1 {
                    var wy = rect.minY + 6
                    var row = 0
                    while wy < ground - 6 {
                        var wx = rect.minX + 4
                        var col = 0
                        while wx < rect.maxX - 6 {
                            if rnd(i * 13 + row * 7 + col, 8) > 0.55 {
                                let colours = ["5EF3FF", "FF3DCB", "FFE066"]
                                let colour = Color(hex: colours[Int(rnd(i + row + col, 9) * 3) % 3])
                                c.fill(Path(CGRect(x: wx, y: wy, width: 3, height: 4)), with: .color(colour.opacity(0.9)))
                            }
                            wx += 8; col += 1
                        }
                        wy += 10; row += 1
                    }
                }
                if rnd(i, 10) > 0.6 {
                    var mast = Path()
                    mast.move(to: CGPoint(x: rect.midX, y: rect.minY))
                    mast.addLine(to: CGPoint(x: rect.midX, y: rect.minY - h * 0.05))
                    c.stroke(mast, with: .color(body), lineWidth: 2)
                    c.fill(ellipse(rect.midX, rect.minY - h * 0.05, 2.5, 2.5), with: .color(Color(hex: "FF3D6E")))
                }
                x += bw + w * 0.004
                i += 1
            }
        }
        // The neon grid floor.
        c.fill(Path(CGRect(x: 0, y: ground, width: w, height: h - ground)), with: .color(Color(hex: "0B0220")))
        let grid = Color(hex: "5EF3FF")
        for k in 1...8 {
            let t = CGFloat(k) / 8
            let y = ground + (h - ground) * t * t
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: w, y: y))
            c.stroke(line, with: .color(grid.opacity(0.55)), lineWidth: 1)
        }
        for k in -9...9 {
            var line = Path()
            line.move(to: CGPoint(x: w / 2, y: ground))
            line.addLine(to: CGPoint(x: w / 2 + CGFloat(k) * w * 0.16, y: h))
            c.stroke(line, with: .color(grid.opacity(0.45)), lineWidth: 1)
        }
    }
}

// MARK: - Moving bits

/// Snow, bubbles or neon streaks drifting across a theme. Freezes when
/// Reduce Motion is on.
struct ThemeParticles: View {
    let theme: AppTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if theme.hasParticles {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                Canvas { ctx, size in
                    let t = reduceMotion ? 0 : CGFloat(timeline.date.timeIntervalSinceReferenceDate)
                    let w = size.width, h = size.height
                    switch theme {
                    case .cidrio:
                        break
                    case .christmas:
                        for i in 0..<60 {
                            let speed = 18 + 34 * rnd(i, 3)
                            let y = (t * speed + rnd(i, 2) * h).truncatingRemainder(dividingBy: h + 20) - 10
                            let x = rnd(i) * w + sin(t * 0.6 + rnd(i, 1) * 6.28) * 16
                            let r = 1.2 + 2.2 * rnd(i, 4)
                            ctx.fill(ellipse(x, y, r, r), with: .color(.white.opacity(0.55 + 0.4 * rnd(i, 5))))
                        }
                    case .beach:
                        for i in 0..<26 {
                            let speed = 14 + 26 * rnd(i, 3)
                            let travel = (t * speed + rnd(i, 2) * h).truncatingRemainder(dividingBy: h * 0.5 + 20)
                            let y = h - travel
                            let x = rnd(i) * w + sin(t * 0.9 + rnd(i, 1) * 6.28) * 8
                            let r = 2 + 4 * rnd(i, 4)
                            ctx.stroke(ellipse(x, y, r, r), with: .color(.white.opacity(0.6)), lineWidth: 1)
                        }
                    case .future:
                        for i in 0..<14 {
                            let speed = 40 + 90 * rnd(i, 3)
                            let x = (t * speed + rnd(i, 2) * (w + 160)).truncatingRemainder(dividingBy: w + 160) - 80
                            let y = h * (0.06 + 0.5 * rnd(i, 1))
                            let length = 24 + 50 * rnd(i, 4)
                            var streak = Path()
                            streak.move(to: CGPoint(x: x - length, y: y))
                            streak.addLine(to: CGPoint(x: x, y: y))
                            let colour = i % 2 == 0 ? Color(hex: "5EF3FF") : Color(hex: "FF3DCB")
                            ctx.stroke(streak, with: .color(colour.opacity(0.75)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - On the screens

/// The active theme behind a screen. Cidrio leaves the normal background.
struct ThemeBackdrop: View {
    @Bindable private var settings = AppSettings.shared

    var body: some View {
        let theme = settings.activeTheme
        if theme == .cidrio {
            Color.clear
        } else {
            ThemeScene(theme: theme)
                // A veil keeps text readable over the scenery.
                .overlay(theme == .beach ? Color.white.opacity(0.55) : Color.black.opacity(0.4))
                .ignoresSafeArea()
        }
    }
}

extension View {
    /// Puts the current theme's scenery behind this screen.
    func themedBackdrop() -> some View {
        background { ThemeBackdrop() }
    }
}
