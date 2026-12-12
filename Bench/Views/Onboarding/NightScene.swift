import BenchKit
import CoreText
import SwiftUI

/// The website's look, for the pages of the app that wear it: the colors of
/// its Sunset hero and its display face. These don't follow the theme. The
/// artwork is always night, so what sits on it is always light.
enum Brand {
    /// The sky's darkest blue, behind the artwork and under its edges.
    static let night = RGB(hex: 0x050D29).color
    static let ink = Color.white
    /// Body text on the sky.
    static let inkSoft = RGB(hex: 0xE1E7FC).color
    /// The moon, and marks that should feel lit by it.
    static let moon = RGB(hex: 0xFFE4CA).color
    /// The warm orange of the horizon.
    static let ember = RGB(hex: 0xFFB48F).color
    /// The main button: cream, with the night sky's blue for its label.
    static let button = RGB(hex: 0xFFF5EA).color
    static let onButton = RGB(hex: 0x101731).color
    /// A dark pane of glass for panels and chips that sit on the artwork.
    static let glass = RGB(hex: 0x101B45).color.opacity(0.66)
    static let glassEdge = Color.white.opacity(0.2)
    /// Under text that crosses a bright part of the sky.
    static let textShadow = RGB(hex: 0x101737).color

    private static let hasDisplayFace: Bool = {
        guard let url = Bundle.main.url(forResource: "DMSans", withExtension: "ttf") else { return false }
        return CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    /// DM Sans, the site's display face, at a weight on its variable axis
    /// (the site's titles are 650, between semibold and bold). Scales with
    /// the text size chosen in Settings like `Font.ui`.
    @MainActor
    static func display(size: CGFloat, weight: CGFloat = 650) -> Font {
        let scaled = (size * InterfaceText.shared.scale).rounded(.toNearestOrEven)
        guard hasDisplayFace else { return .system(size: scaled, weight: .bold) }
        let weightAxis = 0x7767_6874, opticalSizeAxis = 0x6F70_737A // 'wght', 'opsz'
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: "DM Sans",
            .variation: [weightAxis: weight, opticalSizeAxis: min(max(scaled, 9), 40)],
        ])
        guard let font = NSFont(descriptor: descriptor, size: scaled) else { return .system(size: scaled, weight: .bold) }
        return Font(font)
    }

    /// How tightly the site sets a display title of this size.
    @MainActor
    static func displayTracking(size: CGFloat) -> CGFloat {
        -0.04 * size * InterfaceText.shared.scale
    }
}

/// One of the website's night scenes, filling its view: the Sunset of the
/// site's hero with its rising moon and shooting stars, then the forest
/// and the lake the site scrolls through.
struct NightScene: View {
    enum Art: String {
        case sunset, forest, lake

        /// How far the artwork is enlarged past filling the view, from its
        /// top edge. The Sunset is enlarged so its horizon sits under a
        /// page's centered text rather than through it.
        var zoom: CGFloat { self == .sunset ? 1.22 : 1 }
    }

    let art: Art
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.motionLevel) private var motionLevel
    @State private var risen = false
    @State private var began = Date.now

    /// Still when the Mac asks for less motion, or the app's own Motion
    /// setting is turned down.
    private var reduceMotion: Bool { systemReduceMotion || motionLevel != .full }

    /// All the paintings are this shape.
    private static let aspect: CGFloat = 2

    private static let images: [Art: NSImage] = {
        var images: [Art: NSImage] = [:]
        for art in [Art.sunset, .forest, .lake] {
            if let url = Bundle.main.url(forResource: art.rawValue, withExtension: "webp") {
                images[art] = NSImage(contentsOf: url)
            }
        }
        return images
    }()

    var body: some View {
        GeometryReader { proxy in
            let frame = artFrame(in: proxy.size)
            ZStack(alignment: .topLeading) {
                Brand.night
                if let image = Self.images[art] {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                        // Back to the view's own size, or the painting's
                        // would become the size of everything drawn over it.
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                }
                if art == .sunset {
                    sky(frame: frame, size: proxy.size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where the painting sits: covering the view, centered across it, its
    /// top edge at the view's.
    private func artFrame(in size: CGSize) -> CGRect {
        let height = max(size.height, size.width / Self.aspect) * art.zoom
        let width = height * Self.aspect
        return CGRect(x: (size.width - width) / 2, y: 0, width: width, height: height)
    }

    /// The moon and the shooting stars. A crescent is painted into the
    /// artwork, which a narrow window would cut in half, so as on the site
    /// it's covered with a patch of sky and drawn again where it can move.
    @ViewBuilder private func sky(frame: CGRect, size: CGSize) -> some View {
        let painted = CGPoint(x: frame.minX + frame.width * 0.1333, y: frame.minY + frame.height * 0.277)
        let patch = frame.height * 0.06
        Circle()
            .fill(RadialGradient(stops: [.init(color: RGB(hex: 0x020F30).color, location: 0),
                                         .init(color: RGB(hex: 0x020F30).color, location: 0.55),
                                         .init(color: RGB(hex: 0x020F30).color.opacity(0), location: 1)],
                                 center: .center, startRadius: 0, endRadius: patch))
            .frame(width: patch * 2, height: patch * 2)
            .position(painted)
        let moon = min(max(size.width * 0.026, 26), 46)
        Crescent()
            .fill(Brand.moon)
            .frame(width: moon, height: moon)
            .shadow(color: RGB(hex: 0xFFC690).color.opacity(0.33), radius: 2)
            .shadow(color: RGB(hex: 0xFFA66C).color.opacity(0.4), radius: 8)
            .rotationEffect(.degrees(risen ? 9 : 0))
            .position(x: max(size.width * 0.12, moon * 2), y: painted.y)
            .offset(x: risen ? size.width * 0.05 : 0, y: risen ? -74 : 0)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.timingCurve(0.18, 0.55, 0.45, 1, duration: 55)) { risen = true }
            }
        if !reduceMotion {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSince(began)
                    for meteor in Meteor.all { meteor.draw(in: &context, size: size, at: time) }
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }
}

/// The site's crescent moon: a disc with a slightly larger one cut from it.
private nonisolated struct Crescent: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 40
        func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: rect.minX + (x - radius) * unit, y: rect.minY + (y - radius) * unit,
                                   width: radius * 2 * unit, height: radius * 2 * unit))
        }
        return disc(16.96, 16.82, 19).subtracting(disc(13.31, 14.02, 20))
    }
}

/// A shooting star: a streak that crosses a corner of the sky in about a
/// second, every eighteen. The three on the site, with its timings.
private struct Meteor {
    /// Where it starts, as fractions of the view.
    let start: UnitPoint
    /// Its length: a share of the view's width, up to a limit.
    let length: (share: CGFloat, limit: CGFloat)
    /// The way its tail points, clockwise from the right.
    let angle: Angle
    let delay: TimeInterval

    static let period: TimeInterval = 18
    static let all = [
        Meteor(start: UnitPoint(x: 0.94, y: 0.11), length: (0.07, 132), angle: .degrees(-27), delay: 1.2),
        Meteor(start: UnitPoint(x: 0.05, y: 0.12), length: (0.06, 98), angle: .degrees(198), delay: 6),
        Meteor(start: UnitPoint(x: 0.97, y: 0.24), length: (0.07, 110), angle: .degrees(-17), delay: 13),
    ]

    func draw(in context: inout GraphicsContext, size: CGSize, at time: TimeInterval) {
        guard time >= delay else { return }
        let phase = (time - delay).truncatingRemainder(dividingBy: Self.period) / Self.period
        guard phase < 0.06 else { return }
        // Flares as it stretches out, then fades as it shrinks away.
        let opacity, travel, stretch: CGFloat
        if phase < 0.03 {
            let t = phase / 0.03
            opacity = t < 0.5 ? 0.95 * t * 2 : 0.95 - 0.1 * (t - 0.5) * 2
            travel = 1.2 * t
            stretch = 0.15 + 0.85 * t
        } else {
            let t = (phase - 0.03) / 0.03
            opacity = 0.85 * (1 - t)
            travel = 1.2 + 1.2 * t
            stretch = 1 - 0.9 * t
        }
        let length = min(size.width * self.length.share, self.length.limit)
        var streak = context
        streak.opacity = opacity
        streak.translateBy(x: size.width * start.x, y: size.height * start.y)
        streak.rotate(by: angle)
        streak.translateBy(x: -travel * length, y: 0)
        streak.scaleBy(x: stretch, y: 1)
        streak.fill(Path(CGRect(x: 0, y: -1, width: length, height: 2)),
                    with: .linearGradient(Gradient(stops: [.init(color: RGB(hex: 0xFFF9ED).color, location: 0),
                                                           .init(color: RGB(hex: 0xAECFFF).color.opacity(0.6), location: 0.18),
                                                           .init(color: .clear, location: 1)]),
                                          startPoint: .zero, endPoint: CGPoint(x: length, y: 0)))
        streak.fill(Path(ellipseIn: CGRect(x: -9, y: -7, width: 14, height: 14)),
                    with: .radialGradient(Gradient(colors: [RGB(hex: 0xCCDEFF).color.opacity(0.7), .clear]),
                                          center: CGPoint(x: -2, y: 0), startRadius: 0, endRadius: 7))
        streak.fill(Path(ellipseIn: CGRect(x: -2, y: -2, width: 4, height: 4)), with: .color(RGB(hex: 0xFFFBEF).color))
    }
}
