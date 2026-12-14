import BenchKit
import SwiftUI
import WebKit

/// A dev server on the Mac, opened on this phone.
struct PreviewRoute: Hashable {
    var projectID: UUID
    var port: Int
}

/// A browser for one of the Mac's dev servers, like the Mac's preview tab:
/// back, forward, reload, and where you are. The page comes through
/// `PreviewProxy`, so it loads at the same `localhost` address it has on
/// the Mac.
struct PreviewScreen: View {
    @Environment(CompanionClient.self) private var client
    @Environment(PreviewProxy.self) private var proxy
    let route: PreviewRoute

    @State private var page = WebPage()
    /// The address the page was first loaded at, once the proxy is ready.
    @State private var home: URL?
    @State private var problem: String?
    @State private var isGoingToPath = false
    @State private var typedPath = ""

    var body: some View {
        Group {
            if client.previewNeedsDirectPath {
                EmptyStateScaffold(title: "Preview needs a direct connection",
                                   message: "Previews work over your home network or Tailscale. Right now Workbench reaches your Mac through the relay.",
                                   symbol: "safari")
            } else if let problem {
                EmptyStateScaffold(title: "Can't open port \(route.port)", message: problem, symbol: "safari")
            } else if home == nil {
                LoadingState()
            } else {
                WebView(page)
                    .webViewBackForwardNavigationGestures(.enabled)
                    .webViewMagnificationGestures(.enabled)
                    // Kept between the bars rather than under them, so the
                    // bars' controls sit on the app's colors, not the page's.
                    .clipped()
            }
        }
        .background(PhoneTheme.canvas)
        // The page's title over where it is, like a browser's address bar.
        .navigationTitle(page.title.isEmpty ? "localhost:\(String(route.port))" : page.title)
        .navigationSubtitle(addressText)
        .navigationBarTitleDisplayMode(.inline)
        // Solid bars in the app's colors: a page is usually light, and the
        // title is drawn for the app's theme, which may be dark.
        .toolbarBackground(PhoneTheme.canvas, for: .navigationBar, .bottomBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar, .bottomBar)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) { controls }
        }
        .alert("Go to Path", isPresented: $isGoingToPath) {
            TextField("/settings", text: $typedPath)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            Button("Cancel", role: .cancel) {}
            Button("Go") { go(to: typedPath) }
        } message: {
            Text("A page on localhost:\(String(route.port)).")
        }
        .task(id: client.canPreview) { await start() }
        // The connection dropped and came back: the streams were lost
        // with it, so load the page again.
        .onChange(of: client.status) { old, new in
            if new == .connected, old != .connected, home != nil { _ = page.reload() }
        }
    }

    /// The page's address as the Mac knows it: localhost and the Mac's
    /// port, whatever local port it came through.
    private var addressText: String {
        guard let url = page.url, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return "localhost:\(route.port)"
        }
        parts.port = route.port
        let path = (parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath)
            + (parts.percentEncodedQuery.map { "?\($0)" } ?? "")
        return "localhost:\(route.port)\(path == "/" ? "" : path)"
    }

    @ViewBuilder
    private var controls: some View {
        Button("Back", systemImage: "chevron.backward") {
            if let item = page.backForwardList.backList.last { _ = page.load(item) }
        }
        .disabled(page.backForwardList.backList.last == nil)
        Button("Forward", systemImage: "chevron.forward") {
            if let item = page.backForwardList.forwardList.first { _ = page.load(item) }
        }
        .disabled(page.backForwardList.forwardList.first == nil)
        Spacer()
        if page.isLoading {
            Button("Stop", systemImage: "xmark") { page.stopLoading() }
        } else {
            Button("Reload", systemImage: "arrow.clockwise") { _ = page.reload() }
                .disabled(home == nil)
        }
        Spacer()
        Menu("More", systemImage: "ellipsis") {
            Button("Go to Path…", systemImage: "arrow.turn.down.right") {
                typedPath = page.url.map { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? "" } ?? ""
                isGoingToPath = true
            }
            Button("Copy Address", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = "http://\(addressText)"
            }
            Button("Home", systemImage: "house") {
                if let home { _ = page.load(URLRequest(url: home)) }
            }
        }
        .disabled(home == nil)
    }

    private func start() async {
        guard client.canPreview, home == nil else { return }
        do {
            let url = try await proxy.address(for: route.port)
            home = url
            problem = nil
            _ = page.load(URLRequest(url: url))
        } catch {
            problem = "Workbench couldn't listen for the page on this \(Device.name): \(error.localizedDescription)"
        }
    }

    private func go(to path: String) {
        guard let home else { return }
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        let full = trimmed.hasPrefix("/") ? trimmed : "/" + trimmed
        guard let url = URL(string: full, relativeTo: home) else { return }
        _ = page.load(URLRequest(url: url))
    }
}
