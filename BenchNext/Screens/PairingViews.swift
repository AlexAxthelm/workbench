import BenchKit
import SwiftUI
import VisionKit

/// The first screen: pair with a Mac, or look around with the demo.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.companionPalette) private var palette
    @State private var pairing = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "laptopcomputer.and.iphone")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(palette.accent)
            VStack(spacing: 10) {
                Text("Workbench, in your pocket").font(DK.display(28)).foregroundStyle(palette.ink).multilineTextAlignment(.center)
                Text("See what your agents are doing, answer when they need you, and start new work from anywhere.")
                    .font(.body).foregroundStyle(palette.inkMuted).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            Spacer()
            VStack(spacing: 12) {
                Button("Pair with your Mac") { pairing = true }.buttonStyle(PrimaryButtonStyle())
                Button("Try a demo") { model.startDemo() }.buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .canvas()
        .sheet(isPresented: $pairing) { PairSheet() }
    }
}

/// Scan the code on the Mac, or paste its link.
struct PairSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.companionPalette) private var palette
    @State private var link = ""
    @State private var working = false
    @State private var problem: String?
    @State private var paired: MacState?

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let paired {
                    PairedCard(mac: paired) { dismiss() }
                } else {
                    Text("In Workbench on your Mac, open Settings, then Remote Access, and scan the code for the new app.")
                        .font(.subheadline).foregroundStyle(palette.inkMuted).multilineTextAlignment(.center)
                    ZStack {
                        if DataScannerViewController.isSupported, DataScannerViewController.isAvailable {
                            CodeScanner { found in pair(found) }
                        } else {
                            palette.raised
                            Text("The camera isn't available. Paste the link instead.").font(.footnote).foregroundStyle(palette.inkMuted).padding()
                        }
                        if working { Color.black.opacity(0.4); ProgressView().tint(.white) }
                    }
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous))
                    if let problem {
                        Text(problem).font(.footnote).foregroundStyle(DK.error).multilineTextAlignment(.center)
                    }
                    HStack {
                        TextField("Or paste the pairing link", text: $link)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                        Button("Pair") { pair(link) }.disabled(link.isEmpty || working)
                    }
                    Spacer()
                }
            }
            .padding(20)
            .canvas()
            .navigationTitle("Pair a Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func pair(_ text: String) {
        guard !working, let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        working = true
        problem = nil
        Task {
            do {
                paired = try await model.pair(url)
                Haptics.done()
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? "Pairing didn't work. Try scanning the code again."
            }
            working = false
        }
    }
}

/// Says the pairing worked and how the phone can reach the Mac.
private struct PairedCard: View {
    let mac: MacState
    let done: () -> Void
    @Environment(\.companionPalette) private var palette

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundStyle(palette.done)
            Text("Paired with \(mac.name)").font(DK.display(22)).foregroundStyle(palette.ink)
            VStack(alignment: .leading, spacing: 10) {
                row("house", "At home", mac.pairing.mac != nil ? "Connects directly over your Wi-Fi." : "Not set up on this Mac.")
                row("globe", "Away", away)
            }
            .padding()
            .background(palette.surface, in: RoundedRectangle(cornerRadius: DK.Radius.card, style: .continuous))
            Button("Done", action: done).buttonStyle(PrimaryButtonStyle())
            Spacer()
        }
    }

    private var away: String {
        if mac.pairing.relay != nil { return "Connects through the encrypted relay when you're out." }
        if !mac.pairing.host.hasSuffix(".local-only.workbench") { return "Connects through Tailscale when you're out." }
        return "Turn on the relay or Tailscale in Workbench's settings to connect when you're out."
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(palette.accent).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(palette.ink)
                Text(detail).font(.footnote).foregroundStyle(palette.inkMuted)
            }
        }
    }
}

private struct CodeScanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
                                                isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in added {
                if case .barcode(let code) = item, let text = code.payloadStringValue, text.hasPrefix("bench://") {
                    found(text)
                    return
                }
            }
        }
    }
}
