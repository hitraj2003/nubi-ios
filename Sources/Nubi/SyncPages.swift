import SwiftUI

// The same rules, memory and skills on every PC. The messages are still a draft, see docs/phone-messages.md.
struct SyncPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView { if let sync = store.shown?.sync?.value { page(sync) } else { Text("This shows up when the PC is back.").font(.nubi(17)).foregroundStyle(Ink.quiet).padding(.top, 60) } }
            .pageLook("Same files everywhere")
    }

    private func page(_ sync: Sync) -> some View {
        let bad = sync.state == "signin" || sync.state == "offline", needs = sync.joins.count + sync.clashes.count
        return VStack(spacing: 8) {
            Image(systemName: bad ? "exclamationmark.triangle" : "arrow.triangle.2.circlepath").font(.largeTitle).foregroundStyle(bad ? Ink.warn : Ink.text).padding(.top, 24).accessibilityHidden(true)
            Text(bad ? "Not up to date" : needs > 0 ? (needs == 1 ? "One thing needs you" : "\(needs) things need you") : sync.state == "working" ? "Bringing them together" : "All your PCs match").font(.nubi(28, bold: true))
            Text(sync.state == "signin" ? "\(store.name) has to sign in to GitHub again. Do that at the PC." : "Last change \(clockTime(sync.changed_ms))").font(.nubi(17)).foregroundStyle(Ink.quiet).padding(.bottom, 12)
            Group {
                ForEach(sync.joins) { join in card(join.name, "Wants to join your PCs") { JoinPage(join: join) } }
                ForEach(sync.clashes) { clash in card(clash.name, "Changed on two PCs. Which one is right?") { ClashPage(clash: clash) } }
            }
            .needsPC(store)
            Heading("PCs")
            ForEach(sync.pcs, id: \.name) { pc in Row(icon: "desktopcomputer", title: pc.name, detail: (pc.state == "ok" ? "Up to date" : pc.state == "signin" ? "Waits for a sign-in" : pc.state == "working" ? "Working" : "Offline") + (pc.seen_ms.map { ", \(clockTime($0))" } ?? "")) }
            Heading("What is the same")
            Group {
                kind("doc.text", "Rules", sync.rules == 1 ? "One file" : "\(sync.rules) files", "rules")
                kind("brain", "Memory", "\(sync.notes) notes from \(sync.projects) projects", "memory")
                kind("sparkles.rectangle.stack", "Skills", "\(sync.skills) of your own", "skills")
            }
            .needsPC(store)
            Text("Kept in your own GitHub, encrypted. GitHub cannot read it. Passwords and sign-ins are never included.").font(.nubi(15)).foregroundStyle(Ink.quiet).padding(8)
        }
        .multilineTextAlignment(.center).padding(.horizontal, 16).padding(.bottom, 28)
    }

    private func card(_ title: String, _ text: String, @ViewBuilder _ page: @escaping () -> some View) -> some View {
        NavigationLink { page() } label: { VStack(alignment: .leading, spacing: 6) { Text(title).font(.nubi(15, bold: true)); Text(text).font(.nubi(20, bold: true)).multilineTextAlignment(.leading) }.padding(18).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }.buttonStyle(Card())
    }

    private func kind(_ icon: String, _ title: String, _ detail: String, _ kind: String) -> some View {
        NavigationLink { SyncFiles(title: title, kind: kind) } label: { Row(icon: icon, title: title, detail: detail, goes: true) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
    }
}

private struct SyncFiles: View {
    @Environment(Store.self) private var store
    let title: String, kind: String
    @State private var files: [SyncFile]?
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let files {
                    ForEach(files) { file in NavigationLink { SyncText(file: file) } label: { Row(icon: "doc.text", title: file.name, detail: [file.project, clockTime(file.changed_ms)].compactMap { $0 }.joined(separator: ", "), goes: true) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16)) }
                    if files.isEmpty { Text("Nothing here yet.").font(.nubi(17)).foregroundStyle(Ink.quiet).padding(.top, 44) }
                } else { ProgressView().padding(.top, 60) }
            }
            .padding(16)
        }
        .task { files = await store.fetch(["do": "sync-files", "kind": kind]) ?? files ?? [] }.pageLook(title)
    }
}

private struct SyncText: View {
    struct Text_: Decodable, Sendable { let text: String; let version: Int }
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let file: SyncFile
    @State private var was: Text_?
    @State private var text = ""
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if was != nil {
                    TextField("", text: $text, axis: .vertical).font(.code(15)).lineLimit(14...400).textInputAutocapitalization(.never).autocorrectionDisabled().disabled(!store.can.rules).padding(18).background(Ink.row, in: .rect(cornerRadius: 20))
                    Text(store.can.rules ? "Goes to all your PCs. New Claude and Codex sessions follow it from then on." : "Changing from the phone is turned off at the PC: Connections, then Phone.").font(.nubi(15)).foregroundStyle(Ink.quiet)
                } else { ProgressView().frame(maxWidth: .infinity).padding(.top, 60) }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { if store.can.rules, let was { Button { save(was) } label: { Label("Save with Face ID", systemImage: "faceid") }.buttonStyle(Pill(main: true)).disabled(busy || text == was.text || store.silent != nil).opacity(text == was.text ? 0.4 : 1).padding(16).background(Ink.page) } }
        .task { guard was == nil else { return }; was = await store.fetch(["do": "sync-file", "file": file.id]); text = was?.text ?? "" }
        .pageLook(file.name)
    }

    private func save(_ was: Text_) {
        let text = text
        busy = true
        Task {
            if await Store.isOwner("Change \(file.name) on all your PCs"), await store.act(["do": "sync-save", "file": file.id, "text": text, "version": was.version]) { hub.said = "Saved"; dismiss() }
            busy = false
        }
    }
}

struct ClashPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let clash: Sync.Clash
    /// The number of the version; the one after the last is "both".
    @State private var use = 0
    @State private var busy = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Which one is right?").font(.nubi(26, bold: true)).padding(.vertical, 8)
                ForEach(Array(clash.versions.enumerated()), id: \.offset) { n, one in choice(n, one.pc, clockTime(one.changed_ms), one.text) }
                choice(clash.versions.count, "Keep both", "", "")
                Text("Only the lines that differ are shown.").font(.nubi(15)).foregroundStyle(Ink.quiet)
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Use this on all PCs") {
                busy = true
                Task { if await store.act(["do": "sync-choose", "clash": clash.id, "use": use == clash.versions.count ? "both" as Any : use]) { dismiss() }; busy = false }
            }
            .buttonStyle(Pill(main: true)).disabled(busy || store.silent != nil).padding(16).background(Ink.page)
        }
        .pageLook(clash.name)
    }
    private func choice(_ n: Int, _ name: String, _ time: String, _ text: String) -> some View {
        Button { use = n } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text(name).font(.nubi(17, bold: true)); Spacer(); Text(time).font(.nubi(15)).foregroundStyle(Ink.quiet); Image(systemName: use == n ? "checkmark.circle.fill" : "circle") }
                if !text.isEmpty { Text(text).font(.code(14)).multilineTextAlignment(.leading) }
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(Card(fill: use == n ? Ink.tile : Ink.row, press: Ink.press, radius: 20)).accessibilityAddTraits(use == n ? .isSelected : [])
    }
}

struct JoinPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let join: Sync.Join
    @State private var busy = false
    var body: some View {
        Full(mood: .needsYou, title: "Is this your PC?", text: "\(join.name) wants to join. Look at its screen: it must show the same code.", code: join.code, note: "It then gets your rules, memory and skills.") {
            Button { answer(true) } label: { Label("The codes match", systemImage: "faceid") }.buttonStyle(Pill(main: true)).disabled(busy || store.silent != nil)
            Button("Not the same, refuse") { answer(false) }.buttonStyle(Pill(plain: true)).disabled(busy || store.silent != nil)
        }
        .pageLook(join.name)
    }
    private func answer(_ yes: Bool) {
        busy = true
        Task {
            if yes, await !Store.isOwner("Let \(join.name) join your PCs") { busy = false; return }
            if await store.act(["do": "sync-join", "join": join.id, "yes": yes]) { dismiss() }
            busy = false
        }
    }
}
