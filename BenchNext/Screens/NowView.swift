import BenchKit
import SwiftUI

/// What's happening across every Mac: what needs you, what's working, and
/// what finished lately. It reads the store, so it opens to the last state
/// even with every Mac asleep.
struct NowView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.companionPalette) private var palette
    /// The order rows were last arranged in. Rows change in place; they
    /// only move when the list isn't being touched.
    @State private var frozenOrder: [UUID]?

    var body: some View {
        let sessions = model.allSessions
        let needsYou = arranged(sessions.filter { $0.session.activity == .waiting || $0.session.activity == .attention })
        let working = arranged(sessions.filter { $0.session.activity == .working || $0.session.activity == .remoteWorking })
        let recent = arranged(sessions.filter { isRecent($0.session) })
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DK.Space.m) {
                StaleBanner()
                if needsYou.isEmpty && working.isEmpty && recent.isEmpty {
                    EmptyMessage(symbol: "checkmark.circle", title: "Nothing needs you",
                                 detail: "Sessions that ask for something, are working, or just finished show up here.")
                        .padding(.top, 60)
                }
                if !needsYou.isEmpty {
                    SectionTitle(title: "Needs you", count: needsYou.count)
                    ForEach(needsYou) { ref in NeedsYouCard(ref: ref) }
                }
                if !working.isEmpty {
                    SectionTitle(title: "Working", count: working.count)
                    ForEach(working) { ref in SessionRow(ref: ref) }
                }
                if !recent.isEmpty {
                    SectionTitle(title: "Recent")
                    ForEach(recent.prefix(12)) { ref in SessionRow(ref: ref) }
                }
            }
            .padding(.horizontal, DK.Space.l)
            .padding(.bottom, 24)
            .animation(.snappy, value: needsYou.map(\.id) + working.map(\.id))
        }
        .onScrollPhaseChange { _, phase in
            frozenOrder = phase == .idle ? nil : sessions.map(\.id)
        }
        .refreshable { for mac in model.macs { mac.connection.nudge() } }
        .canvas()
        .navigationTitle("Now")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.newTask = .init() } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel("New task")
            }
        }
    }

    private func isRecent(_ session: CompanionSession) -> Bool {
        guard session.activity == .done || session.activity == .idle else { return false }
        guard let at = session.stoppedAt ?? session.promptAt else { return false }
        return Date.now.timeIntervalSince(at) < 12 * 3600
    }

    private func arranged(_ refs: [SessionRef]) -> [SessionRef] {
        let sorted = refs.sorted { ($0.session.stoppedAt ?? $0.session.since ?? .distantPast) > ($1.session.stoppedAt ?? $1.session.since ?? .distantPast) }
        guard let frozenOrder else { return sorted }
        let index = Dictionary(frozenOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return sorted.sorted { (index[$0.id] ?? .max) < (index[$1.id] ?? .max) }
    }
}

/// Says how old the list is when a Mac can't be reached.
struct StaleBanner: View {
    @Environment(AppModel.self) private var model
    @Environment(\.companionPalette) private var palette

    var body: some View {
        let unreachable = model.macs.filter { !$0.isConnected }
        if !unreachable.isEmpty {
            ForEach(unreachable) { mac in
                HStack(spacing: 10) {
                    if case .connecting = mac.state {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: needsPairing(mac) ? "exclamationmark.triangle.fill" : "moon.zzz.fill")
                            .foregroundStyle(needsPairing(mac) ? DK.error : palette.inkMuted)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(mac)).font(.subheadline.weight(.semibold)).foregroundStyle(palette.ink)
                        Text(detail(mac)).font(.caption).foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                }
                .padding(12)
                .background(palette.raised, in: RoundedRectangle(cornerRadius: DK.Radius.control, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func needsPairing(_ mac: MacState) -> Bool {
        if case .needsPairing = mac.state { true } else { false }
    }

    private func title(_ mac: MacState) -> String {
        switch mac.state {
        case .connecting: "Connecting to \(mac.name)"
        case .needsPairing: "\(mac.name) needs pairing again"
        default: "Can't reach \(mac.name)"
        }
    }

    private func detail(_ mac: MacState) -> String {
        if case .needsPairing(let reason) = mac.state { return reason }
        guard let updated = mac.updated else { return "Nothing saved from it yet." }
        return "Showing what it was doing " + updated.formatted(.relative(presentation: .named)) + ". Anything you send goes when it's back."
    }
}

/// A session in a list: its state, what it's doing, and where it is.
struct SessionRow: View {
    let ref: SessionRef
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.companionPalette) private var palette

    var body: some View {
        Button {
            router.open(.session(mac: ref.mac, id: ref.session.id))
        } label: {
            HStack(alignment: .top, spacing: 12) {
                StateDot(activity: ref.session.activity).padding(.top, 6)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(ref.session.title).font(.body.weight(.semibold)).foregroundStyle(palette.ink).lineLimit(1)
                        Spacer(minLength: 8)
                        if let since = ref.session.since, ref.session.activity == .working {
                            Elapsed(since: since).font(.caption).foregroundStyle(palette.inkMuted)
                        } else if let at = ref.session.stoppedAt {
                            Text(at, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                                .font(.caption).foregroundStyle(palette.inkMuted)
                        }
                    }
                    Text(detail).font(.subheadline).foregroundStyle(palette.inkMuted).lineLimit(2)
                    Text(place).font(.caption).foregroundStyle(palette.inkMuted.opacity(0.8)).lineLimit(1)
                }
            }
            .padding(14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous).strokeBorder(palette.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(ref.session.title), \(CompanionPalette.label(for: ref.session.activity)), \(detail), \(place)")
    }

    private var detail: String {
        let session = ref.session
        switch session.activity {
        case .working, .remoteWorking: return session.action ?? session.prompt ?? "Working"
        case .done: return session.summary ?? "Finished"
        case .waiting, .attention: return session.question ?? "Needs you"
        case .idle: return session.summary ?? session.prompt ?? "Idle"
        }
    }

    private var place: String {
        model.macs.count > 1 ? "\(ref.project.name) on \(ref.macName)" : ref.project.name
    }
}

/// A request, answerable without opening the session.
struct NeedsYouCard: View {
    let ref: SessionRef
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.companionPalette) private var palette

    var body: some View {
        let session = ref.session
        VStack(alignment: .leading, spacing: 10) {
            Button {
                router.open(.session(mac: ref.mac, id: session.id))
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        StateDot(activity: session.activity)
                        Text(ref.project.name).font(.caption.weight(.semibold)).foregroundStyle(palette.inkMuted)
                        Spacer()
                        if let since = session.since { Elapsed(since: since).font(.caption).foregroundStyle(palette.inkMuted) }
                    }
                    Text(session.title).font(.body.weight(.semibold)).foregroundStyle(palette.ink)
                    if let question = session.question { Text(question).font(.subheadline).foregroundStyle(palette.ink) }
                    if let command = session.command {
                        Text(command).font(.system(.footnote, design: .monospaced)).foregroundStyle(palette.ink)
                            .lineLimit(4)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let delivery = lastDelivery {
                DeliveryLine(delivery: delivery)
            } else if session.isAllowOrDeny, let request = session.requestID {
                HStack(spacing: 10) {
                    Button("Deny") { answer(false, request) }.buttonStyle(SecondaryButtonStyle())
                    Button("Allow") { answer(true, request) }.buttonStyle(PrimaryButtonStyle())
                }
            } else if let question = session.questions?.first, session.questions?.count == 1, !question.multiSelect,
                      let request = session.requestID, question.options.count <= 4 {
                // Quick answers for a single, simple question.
                VStack(spacing: 8) {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                        Button(option.label) {
                            model.mac(ref.mac)?.perform(.answerQuestions(sessionID: session.id, requestID: request,
                                                                         answers: [CompanionAnswer(selected: [index])]), chat: session.id)
                            Haptics.tap()
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
            } else {
                Button("Open") { router.open(.session(mac: ref.mac, id: session.id)) }.buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous).strokeBorder(palette.waiting.opacity(0.5), lineWidth: 1.5))
    }

    /// The answer sent for this request, while it's on its way.
    private var lastDelivery: Delivery? {
        guard let mac = model.mac(ref.mac) else { return nil }
        return mac.deliveries(in: ref.session.id).last { $0.text == nil && Date.now.timeIntervalSince($0.created) < 30 && $0.state != .applied }
    }

    private func answer(_ allow: Bool, _ request: String) {
        model.mac(ref.mac)?.perform(.answer(sessionID: ref.session.id, requestID: request, allow: allow), chat: ref.session.id)
        Haptics.tap()
    }
}

/// Where a sent action stands.
struct DeliveryLine: View {
    let delivery: Delivery
    @Environment(\.companionPalette) private var palette

    var body: some View {
        HStack(spacing: 6) {
            switch delivery.state {
            case .waiting:
                Image(systemName: "clock")
                Text("Waiting for your Mac. It goes as soon as it's back.")
            case .sent:
                ProgressView().controlSize(.mini)
                Text("Sending")
            case .applied:
                Image(systemName: "checkmark")
                Text("Done")
            case .refused(let reason), .stale(let reason):
                Image(systemName: "exclamationmark.circle").foregroundStyle(DK.error)
                Text(reason)
            }
        }
        .font(.footnote)
        .foregroundStyle(palette.inkMuted)
    }
}
