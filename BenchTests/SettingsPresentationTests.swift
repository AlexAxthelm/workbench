import AppKit
import SwiftUI
import Testing
@testable import Bench

@MainActor
struct SettingsPresentationTests {
    @Test func fontMenusIncludeTheBundledFamilies() async {
        BundledFonts.register()
        let fonts = await FontCatalog.load()
        #expect(fonts.all.contains(ChatTypography.defaultTextFamily))
        #expect(fonts.monospaced.contains(ChatTypography.defaultCodeFamily))
        #expect(!fonts.monospaced.contains(ChatTypography.defaultTextFamily))
        #expect(!fonts.all.contains { $0.hasPrefix(".") })
        let monospaced = Set(fonts.monospaced)
        #expect(fonts.all.filter(monospaced.contains) == fonts.monospaced)
    }

    @Test func settingsRowStacksWhenSpaceIsTight() {
        func height(width: CGFloat) -> CGFloat {
            NSHostingView(rootView: SettingsRow(title: "Theme") {
                Color.clear.frame(width: 180, height: 24)
            }.frame(width: width)).fittingSize.height
        }
        #expect(height(width: 320) > height(width: 600))
    }
}
