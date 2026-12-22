#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import BenchKit

@MainActor struct LinkSiteTests {
    private func icon(_ url: String) -> String? { URL(string: url).flatMap(LinkSite.assetName(for:)) }

    private func prose(_ markdown: String) -> NSAttributedString {
        let fonts = ProseFonts(textFamily: nil, codeFamily: nil, bodySize: 13, codeSize: 12,
                               heading1Size: 20, heading2Size: 17, heading3Size: 15, lineSpacing: 2, scale: 1)
        let colors = ProseColors(ink: .white, muted: .gray, code: .orange, link: .blue)
        return ProseBuilder(fonts: fonts, colors: colors).build(MarkdownText.blocks(in: markdown))
    }

    @Test func hostsAndTheirSubdomainsGetALogo() {
        #expect(icon("https://github.com/a/b/pull/251") == "site.github")
        #expect(icon("https://GIST.github.com/a") == "site.github")
        #expect(icon("https://docs.google.com/document/d/1") == "site.googledocs")
        #expect(icon("https://mail.google.com") == "site.google")
        #expect(icon("https://my-app.vercel.app") == "site.vercel")
    }

    @Test func otherLinksGetNone() {
        for url in ["https://notgithub.com", "https://netflix.com", "https://github.com.evil.test", "http://localhost:3000",
                    "mailto:a@github.com", "bench-copy://0", "README.md"] {
            #expect(icon(url) == nil, "\(url)")
        }
    }

    /// Run scripts/site-symbols.py if this fails.
    @Test func everyLogoIsInTheCatalog() {
        #expect(LinkSite.assetNames.filter { Bundle.module.image(forResource: $0) == nil }.isEmpty)
    }

    @Test func aLinkInSeveralStylesGetsOneLogo() {
        let line = MarkdownText.parseInline("[**PR** 12](https://github.com/a/b/pull/12) and [x](https://example.com)")
        #expect(LinkSite.icons(in: line).count == 1)
    }

    @Test func copyingLeavesTheLogoOut() {
        let source = "Merged [#251](https://github.com/a/b/pull/251) today"
        let text = prose(source)
        #expect(text.string.contains("\u{FFFC}"))
        #expect(ProseCopy.copied(in: text, range: NSRange(location: 0, length: text.length)) == .init(text: source, isMarkdown: true))
        let link = (text.string as NSString).range(of: "\u{FFFC}\(LinkSite.gap)#251")
        #expect(ProseCopy.copied(in: text, range: link) == .init(text: "#251", isMarkdown: false))
    }

    /// Built twice, as while a reply streams in, it's still the same text.
    @Test func theSameLogoComparesEqual() {
        #expect(prose("[a](https://github.com)").isEqual(to: prose("[a](https://github.com)")))
    }

    @Test func findingRunsAcrossALogo() {
        let marked = MarkdownFind(query: "live. #251", current: 0).highlighted(prose("It's live. [#251](https://github.com/a) here"))
        var lit = ""
        marked.enumerateAttribute(.backgroundColor, in: NSRange(location: 0, length: marked.length)) { value, range, _ in
            if value != nil { lit += (marked.string as NSString).substring(with: range) }
        }
        #expect(lit == "live. \u{FFFC}\(LinkSite.gap)#251")
    }

    @Test func codeAndLinksMovePastTheLogosBeforeThem() {
        let styled = InlineStyle(MarkdownText.parseInline("[ab](https://github.com) `cd`"), codeFont: nil, codeColor: .blue)
        #expect(styled.drawnLinks == [0..<4])
        #expect(styled.drawnCode.map(\.range) == [5..<7])
    }

    /// Set LINK_SHOT to a path to look at the logos in both kinds of text.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LINK_SHOT"] != nil)) func picture() throws {
        let sites = LinkSite.hosts.keys.sorted().map { "[\($0)](https://\($0))" }.joined(separator: ", ")
        let text = "The fix is live. [#251](https://github.com/a/b/pull/251) passed CI, then `make build` and [BIR-9](https://linear.app/x) shipped.\n- **Full articles:** see [`README.md`](https://github.com/a) and `code`\n\n\(sites)"
        let fonts = ProseFonts(textFamily: nil, codeFamily: nil, bodySize: 13.5, codeSize: 12, heading1Size: 20,
                               heading2Size: 17, heading3Size: 15, lineSpacing: 2, scale: 1)
        var mac = MarkdownFonts.standard
        mac.prose = fonts
        let view = VStack(alignment: .leading, spacing: 20) {
            MarkdownText(text: text).environment(\.markdownFonts, mac)
            MarkdownText(text: text)
        }
        .padding(16).frame(width: 560).background(Color(red: 0.12, green: 0.13, blue: 0.18)).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: .now + 0.5)
        let size = host.bounds.size
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        let path = ProcessInfo.processInfo.environment["LINK_SHOT"]!
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
#endif
