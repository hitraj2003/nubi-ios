import SwiftUI

@main
struct NubiApp: App {
    @State private var hub = Hub()
    @State private var closed = UserDefaults.standard.bool(forKey: "ask")
    @AppStorage("ask") private var ask = false
    @AppStorage("look") private var look = "system"
    @Environment(\.scenePhase) private var phase

    init() { FontFile.load() }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if let page = Preview.page, page != "all" { Preview(page: page) } else { pages }
                #else
                pages
                #endif
            }
            // Also in the list of open apps nothing is to be read.
            .overlay { if ask && !closed && phase != .active { Closed(closed: $closed) } }
            .overlay(alignment: .bottom) { Said() }
            .tint(Ink.text)
            .alert("That did not work", isPresented: Binding { hub.problem != nil } set: { if !$0 { hub.problem = nil } }) {} message: { Text(hub.problem ?? "") }
            .sensoryFeedback(.success, trigger: hub.worked)
            .sensoryFeedback(.warning, trigger: hub.waiting) { $1 > $0 }
            .preferredColorScheme(look == "dark" ? .dark : look == "light" ? .light : nil)
            .environment(hub)
            // From ntfy.
            .onOpenURL { _ in hub.tab = 1 }
        }
        .backgroundTask(.appRefresh(Notices.look)) { await hub.look() }
        // iOS stops the app soon after it is left, and the lines with it.
        .onChange(of: phase, initial: true) { _, now in
            if now == .active { hub.start() } else if now == .background { hub.leave(); closed = ask }
        }
    }

    @ViewBuilder private var pages: some View {
        // Instead of the pages, not above them: an open sheet would stay in sight.
        if ask && closed { Closed(closed: $closed) } else if let store = hub.store { Tabs().environment(store) } else { NavigationStack { Pair() } }
    }
}

private struct Tabs: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @AppStorage("asked") private var asked = false
    @State private var asking = false
    private var tools: Bool { ToolsPage.Tool.allCases.contains { store.has($0.rawValue) } }

    var body: some View {
        @Bindable var hub = hub
        VStack(spacing: 0) {
            // Above the tabs, not over them: an inset would not reach the pages inside.
            if hub.demo {
                HStack { Text("Sample data").font(.nubi(15, bold: true)); Spacer(); Button("Leave") { hub.leaveDemo() }.font(.nubi(15, bold: true)).frame(minHeight: 44) }
                    .padding(.horizontal, 20).foregroundStyle(Ink.onAct).background(Ink.act).zIndex(1)
            }
            TabView(selection: $hub.tab) {
                page(Home()).tabItem { Label("PC", systemImage: "desktopcomputer") }.tag(0)
                page(AgentsList(), path: $hub.agentPath).tabItem { Label("Agents", systemImage: "terminal") }.badge(hub.waiting).tag(1)
                if store.has("controls") { page(ControlsPage()).tabItem { Label("Controls", systemImage: "square.grid.2x2") }.tag(2) }
                if store.has("today") { page(TodayPage()).tabItem { Label("Today", systemImage: "calendar") }.tag(3) }
                if tools { page(ToolsPage()).tabItem { Label("Tools", systemImage: "wrench.and.screwdriver") }.tag(4) }
            }
        }
        .onAppear { if !hub.demo && !asked { asked = true; asking = true } }
        .sheet(isPresented: $asking) { AskNotices() }
        .onChange(of: store.id) { check() }
        .onChange(of: store.saved.parts) { check() }
    }

    /// The tab that is open can be missing on another PC.
    private func check() {
        let there = [0, 1] + (store.has("controls") ? [2] : []) + (store.has("today") ? [3] : []) + (tools ? [4] : [])
        if !there.contains(hub.tab) { hub.tab = 0 }
    }

    @ViewBuilder private func page(_ root: some View, path: Binding<NavigationPath>? = nil) -> some View {
        let all = root.navigationDestination(for: Spot.self) { spot in AgentPage(id: spot.agent).environment(hub.store(spot.pc) ?? store) }
        if let path { NavigationStack(path: path) { all } } else { NavigationStack { all } }
    }
}

private struct Closed: View {
    @Binding var closed: Bool
    var body: some View {
        VStack(spacing: 24) {
            Picture(mood: .locked, width: 250, lit: false)
            if closed { Button { open() } label: { Label("Open with Face ID", systemImage: "faceid") }.buttonStyle(Pill(main: true)) }
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.page)
        .onAppear { if closed { open() } }
    }
    private func open() { Task { if await Store.isOwner("Open Nubi") { closed = false } } }
}

private struct Said: View {
    @Environment(Hub.self) private var hub
    var body: some View {
        if let said = hub.said {
            Text(said).font(.nubi(15, bold: true)).foregroundStyle(Ink.page).padding(.horizontal, 20).padding(.vertical, 14).background(Ink.text, in: .capsule).padding(.bottom, 96)
                .transition(.opacity).accessibilityAddTraits(.isStaticText)
                .task(id: said) {
                    AccessibilityNotification.Announcement(said).post()
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { hub.said = nil }
                }
        }
    }
}
