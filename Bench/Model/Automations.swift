import AppKit
import BenchKit
import Observation

/// How a run's agent stands, as the scheduler sees it.
enum AutomationSight: Equatable {
    /// Its tab is there but the agent hasn't taken the prompt yet.
    case starting
    case working
    /// It's asking you something.
    case waiting
    case stopped(said: String?)
    /// Its tab or worktree is gone.
    case gone
}

/// Your automations: prompts Workbench sends to an agent on a schedule,
/// and what became of each run. Saved in Workbench's folder.
///
/// Every half minute, and when the Mac wakes, each automation is asked
/// whether a time has passed since it was last looked at. One that's due
/// starts an ordinary agent (`AutomationRunner`), and the run is followed
/// until that agent stops. Nothing wakes a sleeping Mac, so a time missed
/// in its sleep runs when it wakes, once, however many were missed.
@Observable
final class Automations {
    /// Where a run's agent is.
    struct Started {
        var projectID: UUID
        var tabID: UUID?
        var branch: String?
    }

    struct Problem: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    private(set) var all: [Automation] = []
    /// Newest first.
    private(set) var runs: [AutomationRun] = []

    /// Starts a run's agent. Set by the app; tests set their own.
    @ObservationIgnored var start: ((Automation, _ due: Date) async throws -> Started)?
    /// How a run's agent stands now.
    @ObservationIgnored var look: ((AutomationRun) -> AutomationSight)?

    /// How long a run may sit without its agent taking the prompt before
    /// it's given up on: the agent's program is missing, or never started.
    static let startAllowance: TimeInterval = 300
    static let keptRuns = 300

    private struct Saved: Codable {
        var automations: [Automation]
        var runs: [AutomationRun]
    }

    private static let defaultFile = BenchPaths.support.appendingPathComponent("automations.json")
    private let file: URL
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?
    @ObservationIgnored private var isTicking = false

    init(file: URL = Automations.defaultFile) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let saved = try? decoder.decode(Saved.self, from: data) {
            all = saved.automations
            runs = saved.runs
        } else {
            BenchPaths.setAside(file)
        }
    }

    private func write() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(Saved(automations: all, runs: runs)) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    // MARK: The list

    func automation(_ id: UUID) -> Automation? { all.first { $0.id == id } }

    /// An automation's runs, newest first.
    func runs(of id: UUID) -> [AutomationRun] { runs.filter { $0.automationID == id } }

    func lastRun(of id: UUID) -> AutomationRun? { runs.first { $0.automationID == id } }

    /// Adds one. Its first run is the first time due from now.
    func add(_ automation: Automation, now: Date = .now) {
        var automation = automation
        automation.lastHandled = now
        all.append(automation)
        write()
    }

    /// Saves changes to one. A changed schedule counts from now, so the
    /// old schedule's missed time doesn't fire under the new one.
    func update(_ automation: Automation, now: Date = .now) {
        guard let index = all.firstIndex(where: { $0.id == automation.id }) else { return }
        var automation = automation
        if automation.schedule != all[index].schedule { automation.lastHandled = now }
        all[index] = automation
        write()
    }

    /// Pauses one, or starts it again. Coming back counts from now: what
    /// was due while it was paused stays missed.
    func setPaused(_ paused: Bool, id: UUID, now: Date = .now) {
        guard let index = all.firstIndex(where: { $0.id == id }), all[index].isPaused != paused else { return }
        all[index].isPaused = paused
        if !paused { all[index].lastHandled = now }
        write()
    }

    /// Removes one and its history. Agents its runs started stay.
    func remove(_ id: UUID) {
        all.removeAll { $0.id == id }
        runs.removeAll { $0.automationID == id }
        write()
    }

    // MARK: Running

    /// Looks at the clock: settles the runs whose agents have stopped,
    /// then starts whatever is due.
    func tick(now: Date = .now) async {
        guard !isTicking else { return }
        isTicking = true
        defer { isTicking = false }
        settle(now: now)
        for automation in all {
            guard let due = automation.due(at: now) else { continue }
            if let index = all.firstIndex(where: { $0.id == automation.id }) { all[index].lastHandled = now }
            write()
            await begin(automation, due: due, now: now)
        }
    }

    /// Runs one now, whatever its schedule says, and leaves the schedule
    /// as it was.
    @discardableResult
    func runNow(_ id: UUID, now: Date = .now) async -> AutomationRun? {
        guard let automation = automation(id) else { return nil }
        return await begin(automation, due: now, now: now)
    }

    @discardableResult
    private func begin(_ automation: Automation, due: Date, now: Date) async -> AutomationRun {
        var run = AutomationRun(automationID: automation.id, due: due, started: now)
        record(run)
        do {
            guard let start else { throw Problem(message: "Workbench isn't ready to start agents yet.") }
            let started = try await start(automation, due)
            run.projectID = started.projectID
            run.tabID = started.tabID
            run.branch = started.branch
        } catch {
            run.state = .failed
            run.note = error.localizedDescription
            run.ended = now
        }
        record(run)
        return run
    }

    /// Adds a run, or replaces the one with its id.
    private func record(_ run: AutomationRun) {
        if let index = runs.firstIndex(where: { $0.id == run.id }) {
            runs[index] = run
        } else {
            runs.insert(run, at: 0)
            if runs.count > Self.keptRuns { runs.removeLast(runs.count - Self.keptRuns) }
        }
        write()
    }

    /// Marks the runs whose agents have stopped as finished, with what
    /// each agent last said.
    private func settle(now: Date) {
        guard let look else { return }
        for run in runs where run.state == .running {
            var changed = run
            switch look(run) {
            case .starting:
                guard now.timeIntervalSince(run.started) > Self.startAllowance else { continue }
                changed.state = .failed
                changed.note = "The agent never started. Open its tab to see why."
                changed.ended = now
            case .working:
                changed.needsYou = false
            case .waiting:
                changed.needsYou = true
            case .stopped(let said):
                changed.state = .finished
                changed.needsYou = false
                changed.note = said.map(Self.shortened)
                changed.ended = now
            case .gone:
                changed.state = .finished
                changed.needsYou = false
                changed.note = "Its tab was closed before it finished."
                changed.ended = now
            }
            if changed != run { record(changed) }
        }
    }

    /// The first few lines of what an agent said, for a row in a list.
    static func shortened(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > 400 ? String(trimmed.prefix(400)) + "…" : trimmed
    }

    /// "today at 7:00 AM", "Monday at 3:00 AM", "Jan 4 at 7:00 AM".
    static func when(_ date: Date, now: Date = .now) -> String {
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return "today at \(time)" }
        if let next = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: next) { return "tomorrow at \(time)" }
        if let last = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: last) { return "yesterday at \(time)" }
        if abs(date.timeIntervalSince(now)) < 6 * 86400 { return "\(date.formatted(.dateTime.weekday(.wide))) at \(time)" }
        return "\(date.formatted(.dateTime.month(.abbreviated).day())) at \(time)"
    }

    /// Starts looking at the clock. The first look waits a few seconds,
    /// so tabs from before a restart are back before anything is judged.
    func begin() {
        guard timer == nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickSoon() }
        }
        timer.tolerance = 5
        self.timer = timer
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickSoon() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.tickSoon() }
    }

    private func tickSoon() {
        Task { await tick() }
    }
}

/// Starts an automation's run as an ordinary agent, and reads how it's
/// getting on.
enum AutomationRunner {
    static func start(_ automation: Automation, due: Date, store: AppStore, terminals: TerminalManager) async throws -> Automations.Started {
        guard let project = store.project(automation.projectID) else {
            throw Automations.Problem(message: "Its project is no longer in Workbench.")
        }
        if let wanted = automation.agent, !Agents.offered.contains(where: { $0.id == wanted }) {
            throw Automations.Problem(message: "Its agent, \(wanted.rawValue), isn't set up on this Mac.")
        }
        let prompt = automation.runPrompt
        switch automation.place {
        case .branch:
            let parent = store.project(store.rootID(of: project.id)) ?? project
            guard FileManager.default.fileExists(atPath: parent.url.appendingPathComponent(".git").path) else {
                throw Automations.Problem(message: "\(parent.name) isn't a git repository, so there's no branch to make. Have it run in the project folder instead.")
            }
            let branch = await Worktrees.unusedBranch(automation.branch(for: due), repo: parent.url)
            let base = await AgentLauncher.preferredBase(repo: parent.url)
            let id = try await AgentLauncher.start(parent: parent, branch: branch, base: base, prompt: prompt,
                                                   files: parent.setupFiles ?? Worktrees.suggestedSetupFiles(repo: parent.url),
                                                   command: parent.setupCommand, select: false, savesSetup: false,
                                                   store: store, terminals: terminals, agent: automation.agent)
            Analytics.capture(.agentStarted, ["kind": "automation", "count": 1, "from_phone": false, "from_command": false,
                                              "agent": (automation.agent ?? Agents.standard.id).rawValue])
            return Automations.Started(projectID: id, tabID: store.project(id)?.tabs.first { $0.kind == .agent }?.id, branch: branch)
        case .folder:
            // A new tab in the project, behind whichever tab is in front.
            let front = project.selectedTabID
            guard let tab = store.addTab(.agent, to: project.id, prompt: prompt, title: automation.name, agent: automation.agent) else {
                throw Automations.Problem(message: "Couldn't open a tab in \(project.name).")
            }
            if let front { store.selectTab(front, in: project.id) }
            if let now = store.project(project.id) { _ = terminals.session(for: tab, in: now) }
            return Automations.Started(projectID: project.id, tabID: tab.id, branch: nil)
        }
    }

    static func sight(of run: AutomationRun, store: AppStore, terminals: TerminalManager) -> AutomationSight {
        guard let projectID = run.projectID, let project = store.project(projectID), let tabID = run.tabID,
              let tab = project.tabs.first(where: { $0.id == tabID }) else { return .gone }
        guard let live = CompanionSnapshots.session(for: tab, terminals: terminals) else { return .starting }
        // Asking before it starts, like whether to trust a new folder.
        if terminals.startupPrompt(tabID: tabID) != nil { return .waiting }
        switch live.activity {
        case .working, .remoteWorking:
            return .working
        case .waiting, .attention:
            return .waiting
        case .idle, .done:
            // Idle with no stop since the run began is a tab still coming up.
            guard let stopped = live.stoppedAt, stopped >= run.started else { return .starting }
            let said = CompanionSnapshots.transcriptPath(tabID: tabID, terminals: terminals)
                .flatMap(AgentStateWatcher.lastAssistantText) ?? live.summary
            return .stopped(said: said)
        }
    }
}
