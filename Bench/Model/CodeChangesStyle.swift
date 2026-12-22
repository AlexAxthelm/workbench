import Foundation

/// How much of the code itself shows while agents work. Detailed leads
/// with the changed files and their lines; Summary leads with what got
/// done and how much changed, with the files a click away.
enum CodeChangesStyle: String {
    case detailed, summary

    static let key = "codeChangesStyle"
}
