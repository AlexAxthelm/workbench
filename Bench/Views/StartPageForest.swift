import BenchKit
import SwiftUI

/// A hint of the website's night forest along the foot of a start page: a
/// mist in the project's color, pines cut out of it, a few birches at each
/// side, and fireflies over them.
///
/// It's drawn from the theme's own colors, not from the site's painting, so
/// it sits in a light theme as well as a dark one. Only the fireflies move.
struct StartPageForest: View {
    let palette: CompanionPalette
    /// The project's color, which the mist takes.
    let tint: Color

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.motionLevel) private var motionLevel

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        GeometryReader { proxy in
            // A short page has no room under its buttons.
            if proxy.size.height >= 440 {
                ZStack {
                    Canvas { context, size in
                        draw(in: &context, size: size)
                    }
                    // The fireflies are small and slow enough to keep
                    // moving under Calm. Still stops them.
                    LayerMotion(kind: .fireflies(NSColor(firefly), moving: motionLevel != .still))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Warm lamplight on a dark page, a deeper amber on a light one.
    private var firefly: Color {
        isDark ? RGB(hex: 0xFFDCA8).color : RGB(hex: 0xD9861F).color
    }

    // MARK: Drawing

    /// The design is 230 points tall. A shorter page gets a smaller forest.
    private static func height(in size: CGSize) -> CGFloat {
        min(230, size.height * 0.27)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let height = Self.height(in: size)
        let unit = height / 230
        let floor = size.height

        let mist = Gradient(stops: [.init(color: tint.opacity(isDark ? 0.16 : 0.13), location: 0),
                                    .init(color: tint.opacity(isDark ? 0.07 : 0.05), location: 0.45),
                                    .init(color: tint.opacity(0), location: 1)])
        context.fill(Path(CGRect(x: 0, y: floor - height, width: size.width, height: height)),
                     with: .linearGradient(mist, startPoint: CGPoint(x: 0, y: floor), endPoint: CGPoint(x: 0, y: floor - height)))

        // The far pines let the mist through; the near ones stand in front
        // of it. On a dark page they are the page's own color and darker,
        // on a light one a wash of its ink.
        let far = pines(layer: 0, spacing: 31, heights: 28...54, sides: 0.5, ground: 38, size: size, unit: unit)
        let near = pines(layer: 1, spacing: 67, heights: 46...82, sides: 1.3, ground: 16, size: size, unit: unit)
        if isDark {
            context.fill(far, with: .color(palette.canvas.opacity(0.72)))
        } else {
            context.fill(far, with: .color(palette.ink.opacity(0.06)))
        }
        // Three birches at each side, among the pines and above them.
        let stand: [(x: CGFloat, height: CGFloat, lean: CGFloat)] = [
            (38, 176, 7), (66, 142, -5), (101, 118, 6), (-93, 126, -6), (-58, 168, 5), (-29, 138, -7),
        ]
        for (index, tree) in stand.enumerated() {
            birch(index, x: tree.x < 0 ? size.width + tree.x * unit : tree.x * unit, base: floor - 5 * unit,
                  height: tree.height * unit, lean: tree.lean * unit, unit: unit, in: &context)
        }
        if isDark {
            context.fill(near, with: .color(palette.canvas))
            context.fill(near, with: .color(.black.opacity(0.24)))
        } else {
            context.fill(near, with: .color(palette.canvas))
            context.fill(near, with: .color(palette.ink.opacity(0.13)))
        }
    }

    /// A row of pines on gently rolling ground, as one shape. The trees
    /// are placed by their number in the row, so widening the window adds
    /// trees at the end and leaves the others where they were.
    private func pines(layer: Int, spacing: CGFloat, heights: ClosedRange<CGFloat>, sides: CGFloat, ground: CGFloat,
                       size: CGSize, unit: CGFloat) -> Path {
        func groundLine(_ x: CGFloat) -> CGFloat {
            size.height - (ground + 3 * sin(x / 90 + CGFloat(layer) * 2.1) + 2 * sin(x / 37 + CGFloat(layer))) * unit
        }
        // The ground runs right to left so it winds the same way as the
        // trees. The other way, a tree's foot would cut a hole in it.
        var path = Path()
        path.move(to: CGPoint(x: size.width + 12, y: size.height))
        for x in stride(from: size.width + 12, through: -12, by: -12) {
            path.addLine(to: CGPoint(x: x, y: groundLine(x)))
        }
        path.addLine(to: CGPoint(x: -12, y: size.height))
        path.closeSubpath()

        let step = spacing * max(unit, 0.6)
        for index in 0...Int(size.width / step) {
            let random = Chance(index, layer)
            let x = (CGFloat(index) + random.next(0.1, 0.9)) * step
            // Taller toward the sides, like the trees that frame the
            // site's hero.
            let side = pow(abs(x / size.width - 0.5) * 2, 1.6)
            let height = random.next(heights.lowerBound, heights.upperBound) * (1 + sides * min(side, 1)) * unit
            path.addPath(pine(x: x, base: groundLine(x) + 2 * unit, height: height, random: random))
        }
        return path
    }

    /// One pine: stacked tiers, each wider than the one above.
    private func pine(x: CGFloat, base: CGFloat, height: CGFloat, random: Chance) -> Path {
        let tiers = max(4, Int((height / 13).rounded()))
        let half = height * 0.31
        var left: [CGPoint] = [], right: [CGPoint] = []
        for tier in 0..<tiers {
            let top = base - height + height * CGFloat(tier) / CGFloat(tiers)
            let bottom = base - height + height * (CGFloat(tier) + 1.25) / CGFloat(tiers)
            let reach = half * (0.25 + 0.75 * CGFloat(tier + 1) / CGFloat(tiers)) * random.next(0.85, 1.12)
            left += [CGPoint(x: x - reach * 0.35, y: top), CGPoint(x: x - reach, y: bottom)]
            right += [CGPoint(x: x + reach * 0.35, y: top), CGPoint(x: x + reach, y: bottom)]
        }
        var path = Path()
        path.addLines([CGPoint(x: x, y: base - height - 4)] + left
            + [CGPoint(x: x - 2, y: base + 4), CGPoint(x: x + 2, y: base + 4)] + right.reversed())
        path.closeSubpath()
        return path
    }

    /// A birch: a pale, slightly leaning trunk with dark marks, fine
    /// branches, and leaves hanging from their ends.
    private func birch(_ index: Int, x: CGFloat, base: CGFloat, height: CGFloat, lean: CGFloat, unit: CGFloat,
                       in context: inout GraphicsContext) {
        let random = Chance(index, 7)
        // 0 at the foot, 1 at the tip.
        func spot(_ t: CGFloat) -> CGPoint { CGPoint(x: x + lean * t * t, y: base - height * t) }
        func width(_ t: CGFloat) -> CGFloat { (5.6 - 4.2 * t) * unit }

        var twigs = Path(), leaves = Path()
        for twig in 0..<7 {
            let t = random.next(0.45, 0.97), from = spot(t)
            let out = (twig % 2 == 0 ? -1 : 1) * random.next(0.5, 1)
            let reach = random.next(16, 34) * (1.25 - t * 0.6) * unit
            let end = CGPoint(x: from.x + out * reach, y: from.y - reach * random.next(0.5, 0.9))
            twigs.move(to: from)
            twigs.addQuadCurve(to: end, control: CGPoint(x: from.x + out * reach * 0.3, y: from.y - reach * 0.55))
            // Leaves gather under the end of the twig, where a birch's
            // thin shoots hang down.
            for _ in 0..<11 {
                let center = CGPoint(x: end.x + random.next(-12, 12) * unit, y: end.y + random.next(-9, 17) * unit)
                let long = random.next(1.7, 2.9) * unit
                let leaf = Path(ellipseIn: CGRect(x: -long / 2, y: -long * 0.3, width: long, height: long * 0.6))
                leaves.addPath(leaf, transform: CGAffineTransform(translationX: center.x, y: center.y)
                    .rotated(by: random.next(0.9, 2.2)))
            }
        }

        var trunk = Path()
        let steps = stride(from: CGFloat(0), through: 1, by: 0.1)
        trunk.addLines(steps.map { CGPoint(x: spot($0).x - width($0) / 2, y: spot($0).y) }
            + steps.reversed().map { CGPoint(x: spot($0).x + width($0) / 2, y: spot($0).y) })
        trunk.closeSubpath()

        var marks = Path()
        var t = random.next(0.03, 0.08), side: CGFloat = 1
        while t < 0.9 {
            let center = spot(t), from = center.x + side * width(t) / 2
            marks.move(to: CGPoint(x: from, y: center.y))
            marks.addLine(to: CGPoint(x: from - side * width(t) * random.next(0.4, 0.75), y: center.y + random.next(-0.6, 0.6)))
            t += random.next(0.035, 0.075)
            side = -side
        }

        let line = StrokeStyle(lineWidth: max(0.9 * unit, 0.6), lineCap: .round)
        if isDark {
            context.fill(leaves, with: .color(palette.ink.opacity(0.2)))
            context.stroke(twigs, with: .color(palette.ink.opacity(0.3)), style: line)
            // Over the page's own color first, so the trees behind the
            // trunk don't show through it.
            context.fill(trunk, with: .color(palette.canvas))
            context.fill(trunk, with: .color(palette.ink.opacity(0.42)))
            context.stroke(marks, with: .color(palette.canvas.opacity(0.9)), style: StrokeStyle(lineWidth: 1.3 * unit, lineCap: .round))
        } else {
            context.fill(leaves, with: .color(palette.ink.opacity(0.16)))
            context.stroke(twigs, with: .color(palette.ink.opacity(0.26)), style: line)
            context.fill(trunk, with: .color(.white))
            context.stroke(trunk, with: .color(palette.ink.opacity(0.22)), lineWidth: 0.6)
            context.stroke(marks, with: .color(palette.ink.opacity(0.5)), style: StrokeStyle(lineWidth: 1.2 * unit, lineCap: .round))
        }
    }
}

/// Numbers that look random but are the same every time for the same tree,
/// so the forest doesn't change between one drawing and the next.
private final class Chance {
    private var state: UInt64

    init(_ index: Int, _ salt: Int) {
        state = UInt64(truncatingIfNeeded: index) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(truncatingIfNeeded: salt) &* 0xD1B5_4A32_D192_ED03 &+ 0x2545_F491
    }

    func next(_ low: CGFloat, _ high: CGFloat) -> CGFloat {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return low + (high - low) * CGFloat(z >> 11) / CGFloat(1 << 53)
    }
}
