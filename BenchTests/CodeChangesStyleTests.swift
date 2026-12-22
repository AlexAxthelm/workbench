import BenchKit
import Foundation
import Testing
@testable import Bench

struct CodeChangesStyleTests {
    private func file(_ path: String, _ section: ChangeSection, add: Int, del: Int = 0) -> FileChange {
        FileChange(path: path, kind: .modified, additions: add, deletions: del, section: section)
    }

    @Test func theSettingMovesToAnotherMac() {
        #expect(SettingsTransfer.Section.settings.preferenceKeys.contains(CodeChangesStyle.key))
    }

    @Test func settingsSearchFindsIt() {
        #expect(SettingsIndex.search("code changes").first?.title == "Show code changes as")
    }

    /// A file with both staged and unstaged edits is one file, with the
    /// lines from both.
    @Test func totalsCountAPartlyStagedFileOnce() {
        let totals = ChangeTotals([file("a.swift", .staged, add: 3, del: 1), file("a.swift", .unstaged, add: 2),
                                   file("b.swift", .unstaged, add: 5, del: 4)])
        #expect(totals == ChangeTotals(files: 2, additions: 10, deletions: 5))
        #expect(ChangeTotals([]).files == 0)
    }

    /// Only today's pages are worth trying now, newest first, and a few at most.
    @Test func thingsToTryAreTodaysNewestPages() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let day = Calendar.current.startOfDay(for: now)
        let links = [ArtifactLink(url: "old", title: "Old", updated: day.addingTimeInterval(-60))]
            + (1...4).map { ArtifactLink(url: "\($0)", title: "\($0)", updated: day.addingTimeInterval(Double($0) * 60)) }
        #expect(ChangesSummary.recent(links, now: now).map(\.url) == ["4", "3", "2"])
    }
}
