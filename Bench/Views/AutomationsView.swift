import AppKit
import BenchKit
import SwiftUI

/// The sidebar's Automations row, under the Overview. It counts the runs
/// waiting on you, or else the ones working.
struct AutomationsRow: View {
    @Environment(AppStore.self) private var store
    @Environment(Automations.self) private var automations

    var body: some View {
        let running = automations.runs.filter { $0.state == .running }
        SidebarPageRow(title: "Automations", symbol: "clock", isSelected: store.showsAutomations,
                       waiting: running.filter(\.needsYou).count, working: running.filter { !$0.needsYou }.count,
                       help: "Prompts Workbench sends to an agent on a schedule") {
            store.showsAutomations = true
        }
    }
}

/// Your automations: each with its schedule, how its last run went, a
/// switch to pause it, and its earlier runs underneath when opened.
struct AutomationsView: View {
    @Environment(AppStore.self) private var store
    @Environment(Automations.self) private var automations
    @Environment(ProjectIcons.self) private var icons
    @State private var draft: AutomationDraft?
    @State private var opened: Set<UUID> = []
    @State private var removing: Automation?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if automations.all.isEmpty {
                    EmptyState(title: "No Automations Yet",
                               message: "Have an agent do something on a schedule, like summarizing open pull requests every morning or updating dependencies every Monday.",
                               symbol: "clock", actionTitle: "New Automation") { new() }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                } else {
                    VStack(spacing: 10) {
                        ForEach(automations.all) { row($0) }
                    }
                    Text("Workbench doesn't wake a sleeping Mac. A time it sleeps through runs once when it wakes.")
                        .font(.ui(size: Theme.TypeScale.meta))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(28)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(Theme.Motion.layout, value: opened)
            .animation(Theme.Motion.layout, value: automations.all.map(\.id))
        }
        .background(TerminalTheme.shared.canvas)
        .navigationTitle("Automations")
        .sheet(item: $draft) { AutomationSheet(draft: $0) }
        #if DEBUG
        // BENCH_NEW_AUTOMATION=1 opens the New Automation sheet with the
        // page, for checking its layout.
        .onAppear {
            if ProcessInfo.processInfo.environment["BENCH_NEW_AUTOMATION"] != nil { new() }
        }
        #endif
        .confirmationDialog("Delete “\(removing?.name ?? "")”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Delete", role: .destructive) {
                if let removing { automations.remove(removing.id) }
                removing = nil
            }
        } message: {
            Text("Its history goes too. Agents it already started stay where they are.")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Automations")
                    .font(.ui(size: Theme.TypeScale.page, weight: .semibold))
                Text("Prompts Workbench sends to a new agent on a schedule.")
                    .font(.ui(size: Theme.TypeScale.ui))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if !automations.all.isEmpty {
                Button("New Automation") { new() }
                    .buttonStyle(.prominent)
            }
        }
    }

    private func new() {
        // In the project you were last in, when it can have automations.
        let home = store.selectedProjectID.map { store.rootID(of: $0) } ?? store.projects.first { !$0.isWorktree }?.id
        guard let home else { return }
        draft = AutomationDraft(projectID: home)
    }

    // MARK: A row

    private func row(_ automation: Automation) -> some View {
        let project = store.project(automation.projectID)
        let runs = automations.runs(of: automation.id)
        let isOpen = opened.contains(automation.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                if let project {
                    ProjectIcon(project: project, image: icons.image(for: project), size: 30)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    (Text(automation.name).font(.ui(size: 13, weight: .semibold))
                        + Text("  \(project?.name ?? "Project removed") · \(automation.schedule.summary())")
                        .font(.ui(size: 12)).foregroundStyle(.secondary))
                        .lineLimit(2)
                    AutomationStatusLine(automation: automation, run: runs.first)
                }
                Spacer(minLength: 8)
                Menu {
                    Button("Run Now") { Task { await automations.runNow(automation.id) } }
                    Button("Edit…") { draft = AutomationDraft(automation) }
                    Divider()
                    Button("Delete…", role: .destructive) { removing = automation }
                } label: {
                    Image(benchSymbol: "ellipsis.circle")
                        .font(.ui(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More for \(automation.name)")
                Toggle("On", isOn: Binding(get: { !automation.isPaused },
                                           set: { automations.setPaused(!$0, id: automation.id) }))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .help(automation.isPaused ? "Paused. Turn on to run on schedule again." : "Runs on schedule. Turn off to pause.")
                    .accessibilityLabel("\(automation.name) runs on schedule")
            }
            .padding(14)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !runs.isEmpty else { return }
                if isOpen { opened.remove(automation.id) } else { opened.insert(automation.id) }
            }
            .help(runs.isEmpty ? "" : isOpen ? "Hide its runs" : "Show its runs")
            if isOpen {
                Theme.Fill.hairline.frame(height: 1)
                VStack(spacing: 0) {
                    ForEach(runs.prefix(10)) { runRow($0) }
                }
                .padding(.vertical, 4)
                .transition(.opacity)
            }
        }
        .card()
        .opacity(automation.isPaused ? 0.7 : 1)
    }

    /// One earlier run: when, how it went, and a way to its session.
    private func runRow(_ run: AutomationRun) -> some View {
        let reachable = run.projectID.flatMap { store.project($0) } != nil
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Automations.when(run.started).capitalizedFirst)
                .font(.ui(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 150, alignment: .leading)
            Text(AutomationWords.outcome(of: run))
                .font(.ui(size: 12))
                .foregroundStyle(AutomationWords.color(of: run))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            if reachable {
                Button("Open") { open(run) }
                    .buttonStyle(.secondary)
                    .controlSize(.small)
                    .help("Go to this run's session")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private func open(_ run: AutomationRun) {
        guard let projectID = run.projectID, store.project(projectID) != nil else { return }
        store.selectedProjectID = projectID
        if let tabID = run.tabID, store.project(projectID)?.tabs.contains(where: { $0.id == tabID }) == true {
            store.selectTab(tabID, in: projectID)
        }
    }
}

/// The line under an automation's name: how its last run went, and when
/// the next one is.
private struct AutomationStatusLine: View {
    let automation: Automation
    let run: AutomationRun?

    var body: some View {
        // The next time moves on by itself, so the line is redrawn each minute.
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            VStack(alignment: .leading, spacing: 2) {
                if let run {
                    Text("\(Automations.when(run.started).capitalizedFirst). \(AutomationWords.outcome(of: run))")
                        .font(.ui(size: 12))
                        .foregroundStyle(AutomationWords.color(of: run))
                        .lineLimit(2)
                }
                if let reason = automation.pausedReason {
                    Text(reason + " Turn it back on once it's fixed.")
                        .font(.ui(size: Theme.TypeScale.meta))
                        .foregroundStyle(Theme.Status.failed)
                } else {
                    Text(next)
                        .font(.ui(size: Theme.TypeScale.meta))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var next: String {
        if automation.isPaused { return "Paused" }
        guard let date = automation.nextRun() else { return "" }
        // Due already: the next look at the clock starts it.
        if date <= .now { return "Starting soon" }
        return (run == nil ? "First run " : "Next run ") + Automations.when(date)
    }
}

/// How a run is put into words.
enum AutomationWords {
    static func outcome(of run: AutomationRun) -> String {
        let late = run.lateBy.map { "Ran \(PlanLimit.shortDuration($0)) late. " } ?? ""
        let note = run.note?.split(whereSeparator: \.isNewline).first.map(String.init)
        switch run.state {
        case .running: return late + (run.needsYou ? "Needs you" : "Running now")
        case .finished: return late + (note ?? "Finished")
        case .failed: return "Didn't start. " + (note ?? "")
        case .skipped: return "Skipped. " + (note ?? "")
        }
    }

    static func color(of run: AutomationRun) -> Color {
        switch run.state {
        case .running: run.needsYou ? Theme.Status.waiting : Theme.Status.working
        case .failed: Theme.Status.failed
        case .finished: run.lateBy == nil ? .secondary : Theme.Status.waiting
        case .skipped: .secondary
        }
    }
}

extension String {
    /// "today at 7:00" as "Today at 7:00", for the start of a line.
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: The sheet

/// An automation as the sheet edits it.
struct AutomationDraft: Identifiable {
    enum Often: String, CaseIterable, Identifiable {
        case hour = "Every hour", day = "Every day", weekday = "Weekdays", week = "Every week", month = "Every month"
        var id: String { rawValue }
    }

    let id = UUID()
    /// The automation being changed, or nil for a new one.
    var editing: Automation?
    var name = ""
    var prompt = ""
    var projectID: UUID
    var agent: AgentID?
    var often = Often.weekday
    /// 1 is Sunday.
    var weekday = 2
    var monthDay = 1
    var hour = 7
    var minute = 0
    var place = Automation.Place.branch
    var catchesUp = true
    var usageLimit: Int? = Automation.standardUsageLimit

    init(projectID: UUID) {
        self.projectID = projectID
    }

    init(_ automation: Automation) {
        editing = automation
        name = automation.name
        prompt = automation.prompt
        projectID = automation.projectID
        agent = automation.agent
        place = automation.place
        catchesUp = automation.catchesUp
        usageLimit = automation.usageLimit
        hour = automation.schedule.hour
        minute = automation.schedule.minute
        switch automation.schedule.every {
        case .hour: often = .hour
        case .day: often = .day
        case .weekday: often = .weekday
        case .week(let day):
            often = .week
            weekday = day
        case .month(let day):
            often = .month
            monthDay = day
        }
    }

    var schedule: AutomationSchedule {
        switch often {
        case .hour: AutomationSchedule(every: .hour, minute: minute)
        case .day: AutomationSchedule(every: .day, hour: hour, minute: minute)
        case .weekday: AutomationSchedule(every: .weekday, hour: hour, minute: minute)
        case .week: AutomationSchedule(every: .week(weekday: weekday), hour: hour, minute: minute)
        case .month: AutomationSchedule(every: .month(day: monthDay), hour: hour, minute: minute)
        }
    }

    /// The name it will go by: what was typed, or one from the prompt.
    var resolvedName: String {
        name.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? Automation.suggestedName(from: prompt)
    }
}

/// Makes an automation or changes one: what to say, where, and when.
struct AutomationSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(Automations.self) private var automations
    @Environment(\.dismiss) private var dismiss
    @State var draft: AutomationDraft
    @State private var error: String?
    @FocusState private var promptFocused: Bool

    private static let hairline = Color.primary.opacity(0.09)

    private var agentName: String {
        draft.agent.flatMap { Agents.provider($0)?.name } ?? Agents.standard.name
    }

    private var projects: [Project] { store.projects.filter { !$0.isWorktree } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(title: draft.editing == nil ? "New Automation" : "Edit Automation",
                        detail: "Workbench sends this to a new agent each time. It starts fresh, so say everything it needs to know.")
            prompt
            details
            if let error {
                Text(error)
                    .font(.ui(size: 12))
                    .foregroundStyle(Theme.Status.failed)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
            HStack(spacing: 8) {
                Text(firstRun)
                    .font(.ui(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                Spacer(minLength: 12)
                Button("Cancel") { dismiss() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button(draft.editing == nil ? "Add Automation" : "Save") { save() }
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .animation(Theme.Motion.state, value: error)
        .animation(Theme.Motion.state, value: draft.often)
        .sheetFrame(.regular)
        .onAppear { promptFocused = draft.editing == nil }
    }

    private var firstRun: String {
        guard let next = draft.schedule.next(after: .now) else { return "" }
        return (draft.editing == nil ? "First run " : "Next run ") + Automations.when(next)
    }

    private var prompt: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        return TextEditor(text: $draft.prompt)
            .font(.ui(size: 13))
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 7)
            .padding(.vertical, 9)
            .frame(height: 112)
            .overlay(alignment: .topLeading) {
                if draft.prompt.isEmpty {
                    Text("What should \(agentName) do each time?")
                        .font(.ui(size: 13))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 12)
                        .padding(.top, 9)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .focused($promptFocused)
            .tabMovesFocus()
            .accessibilityLabel("What should \(agentName) do each time?")
            .background(TerminalTheme.shared.sheetField, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(promptFocused ? 0.3 : 0.12)))
            .animation(Theme.Motion.hover, value: promptFocused)
    }

    private var details: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        return VStack(spacing: 0) {
            row("Name", symbol: "pencil") {
                TextField("Name", text: $draft.name,
                          prompt: Text(draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Named from the prompt" : draft.resolvedName)
                              .foregroundStyle(.tertiary))
                    .textFieldStyle(.plain)
                    .font(.ui(size: 12))
                    .accessibilityLabel("Name")
            }
            Self.hairline.frame(height: 1)
            row("Project", symbol: "folder") {
                Picker("Project", selection: $draft.projectID) {
                    ForEach(projects) { Text($0.name).tag($0.id) }
                }
                .choice()
                Spacer(minLength: 0)
            }
            if Agents.offered.count > 1 {
                Self.hairline.frame(height: 1)
                row("Agent", symbol: "sparkles") {
                    Picker("Agent", selection: $draft.agent) {
                        Text("The one new tabs use (\(Agents.standard.name))").tag(AgentID?.none)
                        ForEach(Agents.offered, id: \.id) { Text($0.name).tag(AgentID?.some($0.id)) }
                    }
                    .choice()
                    Spacer(minLength: 0)
                }
            }
            Self.hairline.frame(height: 1)
            row("Runs", symbol: "clock") {
                Picker("How often", selection: $draft.often) {
                    ForEach(AutomationDraft.Often.allCases) { Text($0.rawValue).tag($0) }
                }
                .choice()
                switch draft.often {
                case .week:
                    Text("on").foregroundStyle(.secondary)
                    Picker("Day", selection: $draft.weekday) {
                        ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) }
                    }
                    .choice()
                case .month:
                    Text("on the").foregroundStyle(.secondary)
                    Picker("Day of the month", selection: $draft.monthDay) {
                        ForEach(1...28, id: \.self) { Text(AutomationWords.ordinal($0)).tag($0) }
                    }
                    .choice()
                default:
                    EmptyView()
                }
                Text("at").foregroundStyle(.secondary)
                if draft.often == .hour {
                    Picker("Minute", selection: $draft.minute) {
                        ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { Text(String(format: ":%02d", $0)).tag($0) }
                    }
                    .choice()
                } else {
                    DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .controlSize(.small)
                        .fixedSize()
                }
                Spacer(minLength: 0)
            }
            Self.hairline.frame(height: 1)
            row("Works in", symbol: "arrow.triangle.branch") {
                Picker("Works in", selection: $draft.place) {
                    ForEach(Automation.Place.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .choice()
                Spacer(minLength: 0)
            }
            Self.hairline.frame(height: 1)
            row("If missed", symbol: "arrow.clockwise") {
                Picker("If it misses its time", selection: $draft.catchesUp) {
                    Text("Run when this Mac wakes").tag(true)
                    Text("Skip that run").tag(false)
                }
                .choice()
                Spacer(minLength: 0)
            }
            Self.hairline.frame(height: 1)
            row("Plan", symbol: "bolt") {
                Picker("Plan limit", selection: $draft.usageLimit) {
                    Text("Run whatever is left").tag(Int?.none)
                    ForEach([50, 70, 80, 90], id: \.self) { Text("Skip when \($0)% is used").tag(Int?.some($0)) }
                }
                .choice()
                Spacer(minLength: 0)
            }
            Self.hairline.frame(height: 1)
            Text(draft.place == .branch
                 ? "Each run gets its own branch and worktree, like any agent, so it can change files and open a pull request."
                 : "Each run is a new tab in the project's own folder. Best for jobs that only read and report.")
                .font(.ui(size: 11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
        }
        .font(.ui(size: 12))
        .background(TerminalTheme.shared.sheetField, in: shape)
        .overlay(shape.strokeBorder(Self.hairline))
    }

    /// The time of day as a date, which is what the time field edits.
    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: draft.hour, minute: draft.minute)) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            draft.hour = parts.hour ?? draft.hour
            draft.minute = parts.minute ?? draft.minute
        }
    }

    private func row<Value: View>(_ label: String, symbol: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 8) {
            Image(benchSymbol: symbol)
                .font(.ui(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 62, alignment: .leading)
            value()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 36)
    }

    private func save() {
        let name = draft.resolvedName
        if automations.all.contains(where: { $0.id != draft.editing?.id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            error = "There's already an automation called “\(name)”. Give this one another name."
            return
        }
        let prompt = draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if var changed = draft.editing {
            changed.name = name
            changed.prompt = prompt
            changed.projectID = draft.projectID
            changed.agent = draft.agent
            changed.schedule = draft.schedule
            changed.place = draft.place
            changed.catchesUp = draft.catchesUp
            changed.usageLimit = draft.usageLimit
            automations.update(changed)
        } else {
            automations.add(Automation(name: name, prompt: prompt, projectID: draft.projectID, agent: draft.agent,
                                       schedule: draft.schedule, place: draft.place, catchesUp: draft.catchesUp,
                                       usageLimit: draft.usageLimit))
        }
        dismiss()
    }
}

extension AutomationWords {
    /// "1st", "22nd".
    static func ordinal(_ day: Int) -> String {
        switch (day % 10, day % 100) {
        case (_, 11...13): "\(day)th"
        case (1, _): "\(day)st"
        case (2, _): "\(day)nd"
        case (3, _): "\(day)rd"
        default: "\(day)th"
        }
    }
}

private extension View {
    /// A menu of choices in a row of the sheet, as wide as what's picked.
    func choice() -> some View {
        pickerStyle(.menu)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
    }
}
