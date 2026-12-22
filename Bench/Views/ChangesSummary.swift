import BenchKit
import SwiftUI

/// What the right panel leads with when code changes show as a summary:
/// the latest recap and what there is to try. The totals, branch and
/// commits come from the panel's own snapshot.
struct ChangesSummary {
    struct Recap: Equatable {
        /// Markdown, when it's the agent's own words.
        var text: String
        var at: Date
    }

    var projectID: UUID
    /// The project's latest finished turn. nil while the only agent is
    /// working on the next one.
    var recap: Recap?
    var isWorking = false
    /// Servers running in the project's tabs, and pages made today.
    var servers: [LocalServer] = []
    var pages: [ArtifactLink] = []
    /// False for a project on another Mac, whose pages only open in the browser.
    var opensInTabs = true
    var stopServers: ([ListeningPort]) -> Void = { _ in }

    /// The pages worth offering: today's, newest first, three at most. The
    /// rest are in Artifacts.
    static func recent(_ links: [ArtifactLink], now: Date = .now) -> [ArtifactLink] {
        Array(links.filter { Calendar.current.isDate($0.updated, inSameDayAs: now) }
            .sorted { $0.updated > $1.updated }
            .prefix(3))
    }

    /// The latest turn that finished with no prompt since, across a
    /// project's sessions on another Mac.
    static func recap(from sessions: [CompanionSession]) -> Recap? {
        sessions.compactMap { session -> Recap? in
            guard let text = session.summary, let at = session.stoppedAt, at >= (session.promptAt ?? .distantPast) else { return nil }
            return Recap(text: session.closing ?? text, at: at)
        }
        .max { $0.at < $1.at }
    }
}

/// How many files changed and by how many lines. A file with both staged
/// and unstaged edits is one file.
struct ChangeTotals: Equatable {
    var files: Int
    var additions: Int
    var deletions: Int

    init(files: Int, additions: Int, deletions: Int) {
        self.files = files
        self.additions = additions
        self.deletions = deletions
    }

    init(_ changes: [FileChange]) {
        files = Set(changes.map(\.path)).count
        additions = changes.reduce(0) { $0 + $1.additions }
        deletions = changes.reduce(0) { $0 + $1.deletions }
    }
}

/// "Latest … 4m ago" over the recap itself.
struct SummaryRecap: View {
    let recap: ChangesSummary.Recap

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("Latest")
                    .font(.ui(size: Theme.TypeScale.meta, weight: .semibold))
                Spacer(minLength: 4)
                // Re-render every 30s so "4m ago" stays current.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(CommitRow.relative(recap.at, now: context.date))
                        .font(.ui(size: Theme.TypeScale.meta))
                        .foregroundStyle(.secondary)
                }
            }
            MarkdownDigest(recap.text, codeFont: .system(size: Theme.TypeScale.ui - 1, design: .monospaced))
                .font(.ui(size: Theme.TypeScale.ui))
                .lineSpacing(2)
                // Without recaps this is the agent's reply, which can run long.
                .lineLimit(8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }
}

/// "5 files changed +147 −2 ›": how much changed, which opens the files.
struct SummaryTotalsRow: View {
    let title: String
    let totals: ChangeTotals
    let open: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.ui(size: Theme.TypeScale.bodySmall, weight: .semibold))
                    .lineLimit(1)
                LineCounts(additions: totals.additions, deletions: totals.deletions)
                    .fixedSize()
                Spacer(minLength: 4)
                Image(benchSymbol: "chevron.right")
                    .font(.ui(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .inspectorRow(isSelected: false, isHovering: isHovering)
        }
        .buttonStyle(.pressable)
        .onHover { isHovering = $0 }
        .help("Show the changed files")
        .accessibilityLabel("\(title), \(totals.additions) added, \(totals.deletions) removed")
        .accessibilityHint("Shows the changed files")
    }

    /// "1 file changed", "5 files changed so far".
    static func title(_ count: Int, _ rest: String) -> String {
        "\(count) \(count == 1 ? "file" : "files") \(rest)"
    }
}

/// Over the file list in Summary: back to the summary.
struct SummaryBackBar: View {
    let back: () -> Void

    var body: some View {
        Button(action: back) {
            HStack(spacing: 5) {
                Image(benchSymbol: "chevron.left").font(.ui(size: 9, weight: .bold))
                Text("Summary").font(.ui(size: Theme.TypeScale.bodySmall, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .frame(height: Theme.Layout.paneHeader)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .help("Back to the summary")
    }
}
