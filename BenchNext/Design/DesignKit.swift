import BenchKit
import SwiftUI

/// The new app's look: colors from a palette (the app's own, a built-in
/// theme, or the Mac's terminal theme), DM Sans for headings, the system
/// font for reading, and a handful of shared pieces.
enum DK {
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let control: CGFloat = 12
        static let card: CGFloat = 18
        static let field: CGFloat = 22
    }

    static let standard = CompanionPalette(
        accent: CompanionPalette.ownAccent, onAccent: CompanionPalette.onOwnAccent,
        working: Color(red: 0.85, green: 0.47, blue: 0.34), remote: Color(red: 0.34, green: 0.55, blue: 0.82),
        waiting: Color(red: 0.95, green: 0.68, blue: 0.15), done: Color(red: 0.2, green: 0.75, blue: 0.4), attention: .blue,
        canvas: Color(light: Color(red: 0.945, green: 0.949, blue: 0.957), dark: Color(red: 0.082, green: 0.090, blue: 0.106)),
        surface: Color(light: .white, dark: Color(red: 0.118, green: 0.129, blue: 0.153)),
        raised: Color(light: Color(red: 0.965, green: 0.967, blue: 0.972), dark: Color(red: 0.149, green: 0.161, blue: 0.188)),
        ink: Color(light: Color(red: 0.106, green: 0.102, blue: 0.094), dark: Color(red: 0.925, green: 0.914, blue: 0.890)),
        inkMuted: Color(light: Color(red: 0.43, green: 0.42, blue: 0.40), dark: Color(red: 0.60, green: 0.59, blue: 0.56)),
        hairline: Color(light: Color.black.opacity(0.07), dark: Color.white.opacity(0.08)))

    static let error = Color(light: Color(red: 0.80, green: 0.20, blue: 0.17), dark: Color(red: 0.96, green: 0.42, blue: 0.38))
    static let added = Color(light: Color(red: 0.10, green: 0.53, blue: 0.26), dark: Color(red: 0.2, green: 0.75, blue: 0.4))

    /// Headings in Workbench's display face, scaled with Dynamic Type.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .custom("DM Sans", size: size, relativeTo: style).weight(.semibold)
    }
}

/// Where the colors come from. Matches the Mac unless changed in Settings.
@MainActor
@Observable
final class Appearance {
    enum Source: String, CaseIterable, Identifiable {
        case mac, builtIn, standard
        var id: String { rawValue }
        var title: String {
            switch self {
            case .mac: "Match Mac"
            case .builtIn: "Themes"
            case .standard: "Standard"
            }
        }
    }

    private(set) var macColors: TerminalColors?
    var source: Source { didSet { save() } }
    var lightThemeID: String { didSet { save() } }
    var darkThemeID: String { didSet { save() } }
    private(set) var palette: CompanionPalette = DK.standard

    /// Light or dark to match the Mac, or nil to follow the device.
    var colorScheme: ColorScheme? {
        guard source == .mac, let macColors else { return nil }
        return macColors.isDark ? .dark : .light
    }

    init() {
        let defaults = UserDefaults.standard
        source = defaults.string(forKey: "appearance.source").flatMap(Source.init(rawValue:)) ?? .mac
        lightThemeID = defaults.string(forKey: "appearance.light") ?? BuiltInTheme.defaultLightID
        darkThemeID = defaults.string(forKey: "appearance.dark") ?? BuiltInTheme.defaultDarkID
        macColors = defaults.data(forKey: "appearance.macColors").flatMap { try? JSONDecoder().decode(TerminalColors.self, from: $0) }
        rebuild()
    }

    func update(fromMac colors: TerminalColors?) {
        guard colors != macColors else { return }
        macColors = colors
        UserDefaults.standard.set(colors.flatMap { try? JSONEncoder().encode($0) }, forKey: "appearance.macColors")
        rebuild()
    }

    private func save() {
        let defaults = UserDefaults.standard
        defaults.set(source.rawValue, forKey: "appearance.source")
        defaults.set(lightThemeID, forKey: "appearance.light")
        defaults.set(darkThemeID, forKey: "appearance.dark")
        rebuild()
    }

    private func rebuild() {
        switch source {
        case .mac:
            palette = macColors.map { DK.standard.themed(with: $0) } ?? DK.standard
        case .builtIn:
            let light = BuiltInTheme.named(lightThemeID) ?? .defaultLight
            let dark = BuiltInTheme.named(darkThemeID) ?? .defaultDark
            palette = .appearance(light: DK.standard.themed(with: light.terminalColors), dark: DK.standard.themed(with: dark.terminalColors))
        case .standard:
            palette = DK.standard
        }
    }
}

// MARK: Shared pieces

/// A dot in the color of what a session is doing, pulsing while it works.
struct StateDot: View {
    let activity: ActivityKind
    var size: CGFloat = 9
    @Environment(\.companionPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        let color = palette.color(for: activity) ?? palette.inkMuted.opacity(0.5)
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                if isWorking, !reduceMotion {
                    Circle().stroke(color, lineWidth: 2)
                        .scaleEffect(pulse ? 2.2 : 1)
                        .opacity(pulse ? 0 : 0.6)
                        .animation(.easeOut(duration: 1.4).repeatForever(autoreverses: false), value: pulse)
                }
            }
            .onAppear { pulse = isWorking }
            .onChange(of: isWorking) { _, working in pulse = working }
            .accessibilityHidden(true)
    }

    private var isWorking: Bool { activity == .working || activity == .remoteWorking }
}

/// A rounded card on the canvas.
struct Card<Content: View>: View {
    var padding: CGFloat = DK.Space.l
    @ViewBuilder var content: Content
    @Environment(\.companionPalette) private var palette

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous).strokeBorder(palette.hairline))
    }
}

/// A section title over a list of cards.
struct SectionTitle: View {
    let title: String
    var count: Int?
    @Environment(\.companionPalette) private var palette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(.footnote.weight(.semibold)).textCase(.uppercase).tracking(0.6)
            if let count { Text("\(count)").font(.footnote.monospacedDigit()).foregroundStyle(palette.inkMuted.opacity(0.7)) }
            Spacer()
        }
        .foregroundStyle(palette.inkMuted)
        .padding(.horizontal, 4)
        .padding(.top, DK.Space.s)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The time since something, ticking on the phone without the Mac.
struct Elapsed: View {
    let since: Date
    var prefix: String = ""
    @Environment(\.companionPalette) private var palette

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(prefix + Self.text(context.date.timeIntervalSince(since)))
                .monospacedDigit()
        }
    }

    static func text(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return "\(seconds / 60)m \(seconds % 60)s" }
        if seconds < 86_400 { return "\(seconds / 3600)h \(seconds % 3600 / 60)m" }
        return "\(seconds / 86_400)d"
    }
}

/// A capsule with an icon and a few words.
struct Pill: View {
    let text: String
    var symbol: String?
    var tint: Color?
    @Environment(\.companionPalette) private var palette

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text).lineLimit(1)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(tint ?? palette.inkMuted)
        .background((tint ?? palette.inkMuted).opacity(0.12), in: Capsule())
    }
}

/// A full-width button in the accent color.
struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color?
    @Environment(\.companionPalette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(tint == nil ? palette.onAccent : .white)
            .background((tint ?? palette.accent).opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4),
                        in: RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous))
    }
}

/// A full-width button on the surface color.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.companionPalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(palette.ink)
            .background(palette.raised.opacity(configuration.isPressed ? 0.7 : 1),
                        in: RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous).strokeBorder(palette.hairline))
    }
}

/// An empty screen's message.
struct EmptyMessage: View {
    let symbol: String
    let title: String
    var detail: String?
    @Environment(\.companionPalette) private var palette

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(palette.inkMuted.opacity(0.6))
            Text(title).font(DK.display(19)).foregroundStyle(palette.ink)
            if let detail {
                Text(detail).font(.subheadline).foregroundStyle(palette.inkMuted).multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

extension View {
    /// The canvas color behind a whole screen.
    func canvas() -> some View { modifier(CanvasBackground()) }
}

private struct CanvasBackground: ViewModifier {
    @Environment(\.companionPalette) private var palette
    func body(content: Content) -> some View {
        content.background(palette.canvas.ignoresSafeArea())
    }
}

enum Haptics {
    @MainActor static func needsYou() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    @MainActor static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    @MainActor static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}
