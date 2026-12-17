import Foundation
import Testing
import WebKit
@testable import Bench

/// Reading a web page as an outline, on a page that was never on screen.
@MainActor
struct PageOutlineTests {
    private func page(_ html: String) async throws -> WebPage {
        let page = WebPage()
        for try await _ in page.load(html: html, baseURL: URL(string: "http://localhost:5173/")!) {}
        return page
    }

    private func outline(_ html: String) async throws -> PageOutline.Result {
        let page = try await page(html)
        return PageOutline.Result(try await page.callJavaScript(PageOutline.script, contentWorld: PageControl.world))
    }

    @Test func numbersWhatCanBeClickedOrTypedIn() async throws {
        let result = try await outline("""
        <title>Pancakes</title><h1>Pancakes</h1><p>Makes 8. Takes <b>20 minutes</b>.</p>
        <ul><li>2 cups flour</li><li>2 eggs</li></ul>
        <a href="/recipes">All recipes</a>
        <label for="q">Servings</label><input id="q" value="8">
        <input type="password" value="hunter2" placeholder="Password">
        <input type="checkbox" checked aria-label="Vegan">
        <select aria-label="Units"><option>Cups</option><option selected>Grams</option></select>
        <button onclick="document.title='Added'">Add to shopping list</button>
        <div style="display:none"><button>Hidden</button></div>
        <script>var x = "not text"</script>
        """)
        #expect(result.title == "Pancakes")
        #expect(result.lines.contains("# Pancakes"))
        #expect(result.lines.contains("Makes 8. Takes 20 minutes."))
        #expect(result.lines.contains("- 2 cups flour"))
        #expect(result.lines.contains(#"[1] link "All recipes" -> /recipes"#))
        #expect(result.lines.contains(#"[2] field "Servings" = "8""#))
        // A password's value never leaves the page.
        #expect(result.lines.contains(#"[3] field "Password" (password)"#))
        #expect(!result.lines.joined().contains("hunter2"))
        #expect(result.lines.contains(#"[4] checkbox "Vegan" (on)"#))
        #expect(result.lines.contains(#"[5] menu "Units" = "Grams" (also: Cups)"#))
        #expect(result.lines.contains(#"[6] button "Add to shopping list""#))
        #expect(result.count == 6)
        #expect(!result.lines.joined().contains("Hidden"))
        #expect(!result.lines.joined().contains("not text"))
    }

    @Test func takesAPictureOfAPageThatWasNeverShown() async throws {
        let page = try await page("<body style='background:#06c'><h1 style='color:white'>Hello</h1></body>")
        let data = try await PageControl.picture(of: page, full: false)
        let image = try #require(NSBitmapImageRep(data: data))
        #expect(image.pixelsWide > 100 && image.pixelsHigh > 100)
        // Blue from the page, not a blank sheet.
        let color = try #require(image.colorAt(x: image.pixelsWide - 5, y: image.pixelsHigh - 5)?.usingColorSpace(.sRGB))
        #expect(color.blueComponent > 0.6 && color.redComponent < 0.3)
    }

    @Test func aLongPageIsCutUnlessAllIsAskedFor() {
        var result = PageOutline.Result(nil)
        result.title = "Long"
        result.lines = (1...600).map { "Line \($0) of a very long page with words in it" }
        let cut = PageOutline.text(result, address: "localhost:5173", all: false)
        #expect(cut.count < PageOutline.limit + 400)
        #expect(cut.contains("bench page read --all"))
        let whole = PageOutline.text(result, address: "localhost:5173", all: true)
        #expect(whole.contains("Line 600"))
    }
}
