import SwiftUI

struct Settings: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @AppStorage("ask") private var ask = false
    @AppStorage("look") private var look = "system"

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                Heading("PCs")
                ForEach(hub.pcs) { pc in
                    NavigationLink { PCSettings().environment(pc) } label: {
                        HStack(spacing: 14) {
                            MyPC(width: 52).environment(pc)
                            VStack(alignment: .leading, spacing: 1) { Text(pc.name).font(.nubi(17, bold: true)); Text(pc.pc == .awake ? "Awake" : pc.pc == .locked ? "Locked" : pc.trying ? "Connecting" : "Offline").font(.nubi(15)).foregroundStyle(Ink.quiet) }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.quiet)
                        }
                        .padding(8).contentShape(.rect)
                    }
                    .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                }
                if !hub.demo { link("plus", "Connect another PC") { Pair(another: true) } }
                if store.has("sync") { Heading("Claude and Codex"); link("arrow.triangle.2.circlepath", "Same files everywhere", "Rules, memory and skills") { SyncPage() } }
                Heading("Safety")
                Toggle(isOn: Binding { ask } set: { on in Task { if await Store.isOwner("Change how Nubi opens") { ask = on } } }) { Label("Ask for Face ID to open Nubi", systemImage: "faceid").font(.nubi(17, bold: true)) }.tint(Ink.ok).padding(.horizontal, 8).frame(minHeight: 60)
                Text("Allowing a command always asks for it. Unlocking the PC asks for it, or for the PIN of the PC.").font(.nubi(15)).foregroundStyle(Ink.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                link("iphone.slash", "If you lose this phone") { Lost() }
                Heading("This app")
                link("bell", "Notifications") { NoticeSettings() }
                Updates()
                if let end = Expiry.app {
                    Row(icon: "calendar", title: "Opens until \(end.formatted(.dateTime.day().month(.wide)))", detail: "Then put it on again from the PC. A free Apple account allows 7 days. Nubi reminds you the day before.")
                }
                Heading("Look")
                Picker("Look", selection: $look) { Text("As the phone").tag("system"); Text("Dark").tag("dark"); Text("Light").tag("light") }.pickerStyle(.segmented)
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
        }
        .pageLook("Settings")
    }

    private func link(_ icon: String, _ title: String, _ detail: String = "", @ViewBuilder _ page: @escaping () -> some View) -> some View {
        NavigationLink { page() } label: { Row(icon: icon, title: title, detail: detail, goes: true) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
    }
}

struct PCSettings: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var forgetting = false
    @State private var removing: Phone?
    @State private var stored = false

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                MyPC(width: 190).padding(.top, 12)
                Heading("Color")
                HStack(spacing: 0) {
                    ForEach(Array(arcs.enumerated()), id: \.offset) { n, arc in
                        Button { store.keep { $0.arc = n } } label: {
                            Circle().fill(RGB(arc.hex).color).frame(width: 32, height: 32).overlay { if n == store.arc { Circle().stroke(Ink.text, lineWidth: 2.5).padding(-5) } }.frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel(arc.name).accessibilityAddTraits(n == store.arc ? .isSelected : [])
                    }
                }
                if store.hasSwitches {
                    Heading("What this phone may do")
                    may("Allow commands", store.can.allow); may("Start new agents", store.can.start); may("Change rules", store.can.rules); may("Unlock the PC", store.can.unlock); may("Terminal", store.can.terminal)
                    Text("Changed only at the PC: Connections, then Phone.").font(.nubi(15)).foregroundStyle(Ink.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                }
                if stored { Button("Forget the stored PIN") { forgetPin() }.buttonStyle(Pill()).disabled(store.silent != nil) }
                if let phones = store.shown?.phones?.value {
                    Heading("Phones that can open it")
                    ForEach(phones) { phone in
                        HStack {
                            Row(icon: "iphone", title: phone.this ? "This phone" : phone.name, detail: phone.this ? "Used now" : phone.seen_ms.map { "Last used \(clockTime($0))" } ?? "")
                            if !phone.this { Button("Remove") { removing = phone }.font(.nubi(15, bold: true)).foregroundStyle(Ink.bad).frame(minHeight: 44).disabled(store.silent != nil) }
                        }
                    }
                }
                Heading("Connection")
                NavigationLink { Reach() } label: { Row(icon: store.way == .wifi ? "wifi" : "globe", title: store.pc == .offline ? "Not connected" : store.way == .wifi ? "On the same Wi-Fi" : store.way == .internet ? "Over the internet" : "Connected", goes: true) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                Button(hub.demo ? "Leave the samples" : "Remove this PC") { forgetting = true }.buttonStyle(Pill()).foregroundStyle(Ink.bad).padding(.top, 28)
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
        }
        .onAppear { stored = !hub.demo && Vault.has(store.id) }
        .pageLook(store.name)
        .confirmationDialog(hub.demo ? "Leave the samples?" : "Remove \(store.name)?", isPresented: $forgetting, titleVisibility: .visible) {
            Button(hub.demo ? "Leave" : "Remove", role: .destructive) { dismiss(); hub.forget(store) }
        } message: { Text(hub.demo ? "Your own PCs come back." : "This phone can no longer see it. To connect again you need a new code from the PC.") }
        .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, titleVisibility: .visible, presenting: removing) { phone in
            Button("Remove with Face ID", role: .destructive) { Task { if await Store.isOwner("Remove \(phone.name) from \(store.name)") { await store.act(["do": "remove-phone", "phone": phone.id]) } } }
        } message: { _ in Text("It loses \(store.name) at once, wherever it is.") }
    }

    private func may(_ name: String, _ on: Bool) -> some View { Row(icon: on ? "checkmark" : "minus", title: name, detail: on ? "On" : "Off") }

    // The key goes in any case: without it the PIN on the PC cannot be read.
    private func forgetPin() { Vault.drop(store.id); stored = false; Task { await store.act(["do": "unenroll"]) } }
}

struct Lost: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Remove it on the PC. It loses access at once.").font(.nubi(26, bold: true)).tracking(-0.5)
                ForEach(Array(["Open Nubi's settings on the PC", "Go to Connections, then Phone", "Press Remove beside this phone"].enumerated()), id: \.offset) { Row(icon: "\($0.offset + 1).circle", title: $0.element) }
                Heading("Until you remove it")
                Text("Nobody can allow a command without your Face ID or the phone's passcode. Unlocking the PC needs that too, or the PIN of the PC.").font(.nubi(17)).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .pageLook("If you lose this phone")
    }
}
