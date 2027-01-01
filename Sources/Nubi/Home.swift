import SwiftUI

struct Home: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @State private var choosing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                top
                UpdateRow().padding(.horizontal, 16).padding(.top, 12)
                VStack(spacing: 8) {
                    if store.pc != .offline { agents; sound } else if store.internet && !store.trying && store.refused == nil { back }
                }
                .padding(.horizontal, 16).padding(.bottom, 28)
            }
        }
        .background(Ink.page).foregroundStyle(Ink.text).toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $choosing) { PCs() }
    }

    private var state: String {
        if store.pc == .offline && !store.internet { return "No internet" }
        return switch store.pc {
        case .awake: "Awake"
        case .locked: "Locked"
        case .offline: store.trying ? "Connecting" : store.refused == nil ? "Asleep or offline" : "Not connected"
        }
    }

    private var top: some View {
        VStack(spacing: 0) {
            HStack {
                NavigationLink { Alerts() } label: { Image(systemName: hub.waiting > 0 ? "bell.badge" : "bell").font(.title3).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Notifications")
                Button { choosing = true } label: {
                    HStack(spacing: 6) { Text(store.name).font(.nubi(19, bold: true)).lineLimit(1); Image(systemName: "chevron.down").font(.footnote.weight(.semibold)) }.frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .accessibilityLabel("\(store.name). Choose a PC")
                NavigationLink { Settings() } label: { Image(systemName: "gearshape").font(.title3).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Settings")
            }
            .buttonStyle(.plain).padding(.horizontal, -8)
            VStack(spacing: 0) {
                MyPC(width: 250).padding(.top, 14).padding(.bottom, 16)
                Text(state).font(.nubi(32, bold: true)).tracking(-0.8).multilineTextAlignment(.center)
                facts.font(.nubi(15)).foregroundStyle(Ink.quiet).multilineTextAlignment(.center).padding(.top, 8)
            }
            .id(store.id).transition(.opacity)
            .frame(maxWidth: .infinity).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                withAnimation(.snappy) { hub.move(drag.translation.width < 0 ? 1 : -1) }
            })
            if hub.pcs.count > 1 {
                HStack(spacing: 8) { ForEach(hub.pcs) { pc in Circle().fill(pc === store ? Ink.text : pc.waiting.isEmpty ? Ink.track : Ink.warn).frame(width: 8, height: 8) } }.padding(.top, 14).accessibilityHidden(true)
            }
            Group {
                if store.pc == .awake { Button { Task { await store.lock() } } label: { Label("Lock", systemImage: "lock.fill") }.buttonStyle(Pill()) }
                else if store.pc == .locked && store.has("unlock") { UnlockButton() }
                else if store.pc == .offline && store.internet && !store.trying { Button("Try again") { store.retry() }.buttonStyle(Pill(main: true)) }
            }
            .padding(.top, 18)
        }
        .padding(.horizontal, 20).padding(.bottom, 20).modifier(Hanging())
    }

    @ViewBuilder private var facts: some View {
        if let why = store.refused { Text(why).foregroundStyle(Ink.warn) }
        else if store.pc == .offline { if let seen = store.seenText { Text("Last seen \(seen)") } }
        else {
            HStack(spacing: 16) {
                if let battery = store.battery { Label("\(battery)%", systemImage: store.charging ? "battery.100percent.bolt" : battery > 60 ? "battery.75percent" : battery > 30 ? "battery.50percent" : "battery.25percent") }
                if let way = store.way { NavigationLink { Reach() } label: { Label(way == .wifi ? "On the same Wi-Fi" : "Over the internet", systemImage: way == .wifi ? "wifi" : "globe").frame(minHeight: 32) }.buttonStyle(.plain) }
            }
        }
    }

    @ViewBuilder private var agents: some View {
        if store.waiting.isEmpty {
            let working = store.with(.working).count, other = hub.waiting
            Heading("Agents")
            Button { hub.tab = 1 } label: { Row(icon: "checkmark", title: "Nothing needs you here", detail: other > 0 ? "\(other) on another PC" : working == 0 ? "None working" : "\(working) working", goes: true) }
                .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
        } else {
            Heading(store.waiting.count == 1 ? "One agent needs you" : "\(store.waiting.count) agents need you")
            ForEach(store.waiting) { agent in NavigationLink(value: Spot(pc: store.id, agent: agent.id)) { NeedCard(agent: agent) }.buttonStyle(Card()) }
        }
    }

    @ViewBuilder private var sound: some View {
        if let music = store.shown?.music?.value { Heading("Playing on the PC"); Player(music: music) }
        if let tiles = store.shown?.controls?.value?.tiles {
            if let volume = tiles.first(where: { $0.id == "vol" }) {
                if store.shown?.music?.value == nil { Heading("Sound") }
                Level(tile: volume)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], spacing: 8) {
                ForEach(["micmute", "night", "focus", "awake"].compactMap { id in tiles.first { $0.id == id } }) { TileButton(tile: $0, small: true) }
            }
        }
    }

    @ViewBuilder private var back: some View {
        Heading("To get it back")
        Row(icon: "power", title: store.laptop ? "Open the lid or press the power button" : "Press the power button", detail: "A sleeping PC cannot be woken from here")
        Row(icon: "wifi", title: "Check that it has internet", detail: "A restarted router can take a few minutes")
        Row(icon: "desktopcomputer", title: "Check that Nubi is open there", detail: "Phone must be on, in its Connections")
    }
}

/// What needs the person, and what happened lately, on all PCs.
struct Alerts: View {
    @Environment(Hub.self) private var hub

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Heading("Waiting for you")
                if hub.waiting == 0 { Text("Nothing right now.").font(.nubi(15)).foregroundStyle(Ink.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8) }
                ForEach(hub.pcs) { pc in ForEach(pc.waiting) { line(pc, $0, $0.state == .permission ? "Wants your OK" : "Has a question") } }
                Heading("Earlier")
                ForEach(hub.pcs) { pc in
                    // The same account on two PCs is one limit.
                    ForEach(pc.limits.filter { limit in limit.fullest?.low == true && hub.pcs.first { $0.limits.contains { $0.provider == limit.provider && $0.fullest?.low == true } }?.id == pc.id }) { limit in
                        NavigationLink { Limits().environment(pc) } label: { Row(icon: "exclamationmark.triangle", title: "\(limit.provider.rawValue) limit almost reached", detail: "\(Int(limit.fullest!.used.rounded()))% of \(limit.fullest!.name.lowercased()) is used", warn: true, goes: true) }
                            .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                    }
                    ForEach(pc.with(.finished)) { line(pc, $0, "Finished") }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
        }
        .pageLook("Notifications")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { NavigationLink { NoticeSettings() } label: { Image(systemName: "gearshape") }.accessibilityLabel("Choose notifications") } }
    }

    private func line(_ pc: Store, _ agent: Agent, _ text: String) -> some View {
        NavigationLink(value: Spot(pc: pc.id, agent: agent.id)) {
            HStack(spacing: 14) {
                Logo(provider: agent.provider)
                VStack(alignment: .leading, spacing: 1) { Text(agent.name).font(.nubi(17, bold: true)).lineLimit(1); Text(hub.pcs.count > 1 ? "\(text), \(pc.name)" : text).font(.nubi(15)).foregroundStyle(Ink.quiet) }
                Spacer(minLength: 0)
                Ago(agent: agent).font(.nubi(14)).foregroundStyle(Ink.quiet)
            }
            .padding(.horizontal, 8).padding(.vertical, 10).frame(minHeight: 60).contentShape(.rect)
        }
        .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
    }
}

struct Reach: View {
    @Environment(Store.self) private var store
    var body: some View {
        let off = store.pc == .offline, wifi = store.way == .wifi
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: off ? "exclamationmark.triangle" : wifi ? "wifi" : "globe").font(.largeTitle).padding(.top, 28).accessibilityHidden(true)
                Text(off ? "Not connected" : store.way == nil ? "Connected" : wifi ? "On the same Wi-Fi" : "Over the internet").font(.nubi(28, bold: true)).padding(.top, 8)
                Text(off ? "Nubi tries both ways again and again while the app is open." : wifi ? "Straight to the PC, without a detour." : "It answers a little slower than at home.").font(.nubi(17)).foregroundStyle(Ink.quiet)
                Heading("Both ways are tried at once")
                Row(icon: "wifi", title: "Your Wi-Fi", detail: off ? "No answer" : wifi ? "In use" : "Not in use")
                Row(icon: "globe", title: "Internet", detail: off ? "No answer" : store.way == .internet ? "In use" : "Takes over when you leave")
                Text("Encrypted either way. Only this phone and the PC can read it.").font(.nubi(15)).foregroundStyle(Ink.quiet).padding(.top, 8)
            }
            .multilineTextAlignment(.center).padding(.horizontal, 16).padding(.bottom, 28)
        }
        .pageLook("Connection")
    }
}
