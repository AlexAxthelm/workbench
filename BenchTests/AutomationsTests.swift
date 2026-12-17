import BenchKit
import Foundation
import Testing
@testable import Bench

/// Automations: starting what's due, following each run until its agent
/// stops, and keeping all of it across a relaunch.
@MainActor
struct AutomationsTests {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("automations-\(UUID().uuidString).json")
    private let project = UUID()
    private let created = Date(timeIntervalSince1970: 1_800_000_000)

    private func hourly(_ name: String = "Sweep") -> Automation {
        Automation(name: name, prompt: "Sweep up", projectID: project, schedule: AutomationSchedule(every: .hour))
    }

    /// A list whose runs "start" by being written down, and whose agents
    /// stand however `sights` says.
    private func automations() -> (Automations, started: () -> [String], sights: (AutomationSight) -> Void) {
        let automations = Automations(file: file)
        var started: [String] = []
        var sight = AutomationSight.working
        automations.start = { automation, _ in
            started.append(automation.name)
            return Automations.Started(projectID: UUID(), tabID: UUID(), branch: "auto/\(automation.name.lowercased())")
        }
        automations.look = { _ in sight }
        return (automations, { started }, { sight = $0 })
    }

    @Test func startsWhatIsDueAndOnlyOnce() async {
        let (automations, started, _) = automations()
        automations.add(hourly(), now: created)
        await automations.tick(now: created.addingTimeInterval(60))
        #expect(started().isEmpty)
        // Five hours on, as after a night asleep: one run, not five.
        let later = created.addingTimeInterval(5 * 3600)
        await automations.tick(now: later)
        await automations.tick(now: later.addingTimeInterval(30))
        #expect(started() == ["Sweep"])
        let run = automations.runs.first
        #expect(run?.state == .running)
        #expect(run?.branch == "auto/sweep")
        #expect(run?.lateBy != nil)
    }

    @Test func aPausedOneWaitsAndComingBackStartsFresh() async {
        let (automations, started, _) = automations()
        let sweep = hourly()
        automations.add(sweep, now: created)
        automations.setPaused(true, id: sweep.id)
        await automations.tick(now: created.addingTimeInterval(3 * 3600))
        #expect(started().isEmpty)
        // What was due while it was paused stays missed.
        let back = created.addingTimeInterval(3 * 3600 + 60)
        automations.setPaused(false, id: sweep.id, now: back)
        await automations.tick(now: back.addingTimeInterval(30))
        #expect(started().isEmpty)
        await automations.tick(now: back.addingTimeInterval(3600))
        #expect(started() == ["Sweep"])
    }

    @Test func followsARunUntilItsAgentStops() async {
        let (automations, _, sights) = automations()
        let sweep = hourly()
        automations.add(sweep, now: created)
        let now = created.addingTimeInterval(3600)
        await automations.tick(now: now)
        sights(.waiting)
        await automations.tick(now: now.addingTimeInterval(30))
        #expect(automations.lastRun(of: sweep.id)?.needsYou == true)
        #expect(automations.lastRun(of: sweep.id)?.state == .running)
        sights(.stopped(said: "Swept 3 files."))
        await automations.tick(now: now.addingTimeInterval(60))
        let run = automations.lastRun(of: sweep.id)
        #expect(run?.state == .finished)
        #expect(run?.needsYou == false)
        #expect(run?.note == "Swept 3 files.")
        #expect(run?.ended == now.addingTimeInterval(60))
    }

    @Test func anAgentThatNeverStartsFailsTheRunAfterAWhile() async {
        let (automations, _, sights) = automations()
        let sweep = hourly()
        automations.add(sweep, now: created)
        sights(.starting)
        let now = created.addingTimeInterval(3600)
        await automations.tick(now: now)
        await automations.tick(now: now.addingTimeInterval(60))
        #expect(automations.lastRun(of: sweep.id)?.state == .running)
        await automations.tick(now: now.addingTimeInterval(Automations.startAllowance + 30))
        #expect(automations.lastRun(of: sweep.id)?.state == .failed)
    }

    @Test func aRunThatCantStartSaysWhy() async {
        let (automations, _, _) = automations()
        automations.start = { _, _ in throw Automations.Problem(message: "Its project is no longer in Workbench.") }
        let sweep = hourly()
        automations.add(sweep, now: created)
        let run = await automations.runNow(sweep.id, now: created)
        #expect(run?.state == .failed)
        #expect(run?.note == "Its project is no longer in Workbench.")
    }

    @Test func runningOneNowLeavesItsScheduleAlone() async {
        let (automations, started, _) = automations()
        let sweep = hourly()
        automations.add(sweep, now: created)
        let next = automations.automation(sweep.id)?.nextRun()
        await automations.runNow(sweep.id, now: created.addingTimeInterval(120))
        #expect(started() == ["Sweep"])
        #expect(automations.automation(sweep.id)?.nextRun() == next)
    }

    @Test func aNewScheduleCountsFromNow() async {
        let (automations, started, _) = automations()
        var sweep = hourly()
        automations.add(sweep, now: created)
        // Hours pass unseen, then the schedule changes: the old one's
        // missed time doesn't fire under the new one.
        let later = created.addingTimeInterval(4 * 3600)
        sweep.schedule = AutomationSchedule(every: .hour, minute: 30)
        automations.update(sweep, now: later)
        await automations.tick(now: later.addingTimeInterval(10))
        #expect(started().isEmpty)
    }

    @Test func keepsEverythingAcrossARelaunch() async {
        let (automations, _, _) = automations()
        let sweep = hourly()
        automations.add(sweep, now: created)
        await automations.tick(now: created.addingTimeInterval(3600))
        let again = Automations(file: file)
        #expect(again.all.map(\.name) == ["Sweep"])
        #expect(again.runs.count == 1)
        #expect(again.runs.first?.automationID == sweep.id)
        again.remove(sweep.id)
        #expect(Automations(file: file).all.isEmpty)
        #expect(Automations(file: file).runs.isEmpty)
        try? FileManager.default.removeItem(at: file)
    }
}
