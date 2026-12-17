import Foundation
import Testing
@testable import BenchKit

/// Automations: reading a schedule from what was typed, and working out
/// when it's next due.
struct AutomationTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func readsHowOften() throws {
        #expect(try AutomationSchedule.parse(every: "day", at: "7:00") == AutomationSchedule(every: .day, hour: 7))
        #expect(try AutomationSchedule.parse(every: "Weekdays", at: "7:30pm") == AutomationSchedule(every: .weekday, hour: 19, minute: 30))
        #expect(try AutomationSchedule.parse(every: "monday", at: "3") == AutomationSchedule(every: .week(weekday: 2), hour: 3))
        #expect(try AutomationSchedule.parse(every: "fri", at: "18:00") == AutomationSchedule(every: .week(weekday: 6), hour: 18))
        #expect(try AutomationSchedule.parse(every: "Sundays", at: "12am") == AutomationSchedule(every: .week(weekday: 1), hour: 0))
        #expect(try AutomationSchedule.parse(every: "1st", at: "7 AM") == AutomationSchedule(every: .month(day: 1), hour: 7))
        #expect(try AutomationSchedule.parse(every: "month", at: "12pm") == AutomationSchedule(every: .month(day: 1), hour: 12))
        #expect(try AutomationSchedule.parse(every: "15", at: "9:05") == AutomationSchedule(every: .month(day: 15), hour: 9, minute: 5))
        #expect(try AutomationSchedule.parse(every: "hour", at: nil) == AutomationSchedule(every: .hour))
        #expect(try AutomationSchedule.parse(every: "hour", at: ":30") == AutomationSchedule(every: .hour, minute: 30))
    }

    @Test func refusesWhatItCantRead() {
        #expect(throws: AutomationSchedule.Problem.self) { try AutomationSchedule.parse(every: "fortnight", at: "7:00") }
        #expect(throws: AutomationSchedule.Problem.self) { try AutomationSchedule.parse(every: "monster", at: "7:00") }
        #expect(throws: AutomationSchedule.Problem.self) { try AutomationSchedule.parse(every: "day", at: nil) }
        #expect(throws: AutomationSchedule.Problem.self) { try AutomationSchedule.parse(every: "day", at: "25:00") }
        #expect(throws: AutomationSchedule.Problem.self) { try AutomationSchedule.parse(every: "day", at: "13pm") }
        #expect(throws: AutomationSchedule.Problem.self) { try AutomationSchedule.parse(every: "31st", at: "7:00") }
        #expect(throws: AutomationSchedule.Problem.self) { try AutomationSchedule.parse(every: "hour", at: "75") }
    }

    @Test func findsTheNextTime() {
        // Thursday, December 17, 2026, at 10:00.
        let now = date(2026, 12, 17, 10)
        #expect(AutomationSchedule(every: .hour, minute: 30).next(after: now, calendar: calendar) == date(2026, 12, 17, 10, 30))
        #expect(AutomationSchedule(every: .day, hour: 7).next(after: now, calendar: calendar) == date(2026, 12, 18, 7))
        #expect(AutomationSchedule(every: .day, hour: 11).next(after: now, calendar: calendar) == date(2026, 12, 17, 11))
        #expect(AutomationSchedule(every: .week(weekday: 2), hour: 3).next(after: now, calendar: calendar) == date(2026, 12, 21, 3))
        #expect(AutomationSchedule(every: .month(day: 1), hour: 7).next(after: now, calendar: calendar) == date(2027, 1, 1, 7))
    }

    @Test func weekdaysSkipTheWeekend() {
        let schedule = AutomationSchedule(every: .weekday, hour: 7)
        // Friday morning, after its time: the next is Monday.
        #expect(schedule.next(after: date(2026, 12, 18, 8), calendar: calendar) == date(2026, 12, 21, 7))
        #expect(schedule.next(after: date(2026, 12, 19, 8), calendar: calendar) == date(2026, 12, 21, 7))
        #expect(schedule.next(after: date(2026, 12, 21, 6), calendar: calendar) == date(2026, 12, 21, 7))
    }

    @Test func aMissedTimeIsDueOnceHoweverManyWereMissed() {
        var automation = Automation(name: "Summary", prompt: "Summarize", projectID: UUID(),
                                    schedule: AutomationSchedule(every: .day, hour: 7), created: date(2026, 12, 14, 9))
        #expect(automation.due(at: date(2026, 12, 14, 23), calendar: calendar) == nil)
        // Three mornings later: the first missed time is the one that's due.
        let back = date(2026, 12, 17, 8, 12)
        #expect(automation.due(at: back, calendar: calendar) == date(2026, 12, 15, 7))
        automation.lastHandled = back
        #expect(automation.due(at: back.addingTimeInterval(60), calendar: calendar) == nil)
        #expect(automation.nextRun(calendar: calendar) == date(2026, 12, 18, 7))
    }

    @Test func pausedIsNeverDue() {
        var automation = Automation(name: "Summary", prompt: "Summarize", projectID: UUID(),
                                    schedule: AutomationSchedule(every: .hour), created: date(2026, 12, 14, 9))
        automation.isPaused = true
        #expect(automation.due(at: date(2026, 12, 17, 9), calendar: calendar) == nil)
        #expect(automation.nextRun(calendar: calendar) == nil)
    }

    @Test func saysItsScheduleInWords() {
        let us = Locale(identifier: "en_US")
        #expect(AutomationSchedule(every: .hour, minute: 5).summary(calendar: calendar, locale: us) == "Every hour at :05")
        #expect(AutomationSchedule(every: .weekday, hour: 7).summary(calendar: calendar, locale: us).hasPrefix("Weekdays at 7:00"))
        #expect(AutomationSchedule(every: .week(weekday: 2), hour: 3).summary(calendar: calendar, locale: us).hasPrefix("Every Monday at 3:00"))
        #expect(AutomationSchedule(every: .month(day: 22), hour: 7).summary(calendar: calendar, locale: us).hasPrefix("The 22nd of the month at"))
        #expect(AutomationSchedule.ordinal(1) == "1st")
        #expect(AutomationSchedule.ordinal(3) == "3rd")
        #expect(AutomationSchedule.ordinal(11) == "11th")
        #expect(AutomationSchedule.ordinal(12) == "12th")
    }

    @Test func namesItselfAndItsBranches() {
        #expect(Automation.suggestedName(from: "Update the dependencies, run the tests, and open a PR.\nThen rest.") == "Update the dependencies, run the")
        #expect(Automation.suggestedName(from: "  ") == "Automation")
        let automation = Automation(name: "Morning PR summary!", prompt: "x", projectID: UUID(), schedule: AutomationSchedule(every: .day, hour: 7))
        #expect(automation.branch(for: date(2026, 12, 17, 7), calendar: calendar) == "auto/morning-pr-summary-12-17")
        #expect(automation.runPrompt.hasPrefix("x\n\n(Workbench sent this on a schedule"))
    }

    @Test func aRunIsLateOnlyWhenItMatters() {
        let due = date(2026, 12, 17, 7)
        #expect(AutomationRun(automationID: UUID(), due: due, started: due.addingTimeInterval(40)).lateBy == nil)
        #expect(AutomationRun(automationID: UUID(), due: due, started: due.addingTimeInterval(4320)).lateBy == TimeInterval(4320))
    }
}
