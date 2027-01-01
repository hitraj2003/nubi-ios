import SwiftUI

// A new agent from the phone: what to do, where, and who. The PC opens it; the page then follows that start.
struct NewTask: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The start this page follows.
    @State var number: Int?
    @State private var folder: String?
    @State private var who = Provider.claude
    @State private var busy = false
    @State private var agent: String?

    private var place: Shown.Folder? { store.folders.first { $0.id == folder } ?? store.folders.first }
    private var text: String { store.task.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var start: Shown.Start? { store.starts.first { $0.id == number } }

    var body: some View {
        Group {
            if let agent { AgentPage(id: agent).environment(store) } else if number != nil { follow } else { form }
        }
        // It leaves the list after a minute, but the page stays with its agent.
        .onChange(of: start?.key, initial: true) { _, key in
            if let key, start?.state == "running" { agent = key; store.task = "" }
        }
        .background(Ink.page).foregroundStyle(Ink.text).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }

    private var form: some View {
        @Bindable var store = store
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                TextField("", text: $store.task, prompt: Text("What should it do?").foregroundStyle(Ink.quiet), axis: .vertical).font(.nubi(17)).lineLimit(4...12)
                    .padding(18).background(Ink.row, in: .rect(cornerRadius: 22))
                if text.count > 4000 { Text("This is too long. 4000 characters fit, it has \(text.count).").font(.nubi(15)).foregroundStyle(Ink.warn) }
                Heading("Folder")
                if let place {
                    NavigationLink { Folders(chosen: place.id) { folder = $0 } } label: { Row(icon: "folder", title: place.name, detail: place.path, goes: true) }
                        .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                } else {
                    Row(icon: "folder", title: "No folder is turned on", detail: "At the PC: Connections, then Phone, then Folders")
                }
                Heading("Who does it")
                Picker("Who does it", selection: $who) { Text("Claude").tag(Provider.claude); Text("Codex").tag(Provider.codex) }.pickerStyle(.segmented)
                if let full = store.limits.first(where: { $0.provider == who })?.fullest, full.low {
                    Text("\(who.rawValue) has used \(Int(full.used.rounded()))% of \(full.name.lowercased()).").font(.nubi(15)).foregroundStyle(Ink.warn)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let why = store.silent ?? (store.can.start ? nil : "Starting agents is off. Turn it on at the PC: Connections, then Phone.") {
                    Text(why).font(.nubi(15)).foregroundStyle(Ink.warn).multilineTextAlignment(.center)
                }
                Button { begin() } label: { Label("Start with Face ID", systemImage: "faceid") }.buttonStyle(Pill(main: true)).opacity(ready ? 1 : 0.4).disabled(!ready)
            }
            .padding(16).background(Ink.page)
        }
        .navigationTitle("New task")
    }

    private var ready: Bool { !busy && store.silent == nil && store.can.start && place != nil && !text.isEmpty && text.count <= 4000 }

    private func begin() {
        guard let place else { return }
        // What was on the screen when it was tapped.
        let (text, who) = (text, who)
        busy = true
        Task {
            if await Store.isOwner("Start \(who.rawValue) in \(place.name) on \(store.name)") { number = await store.begin(text, folder: place.id, who: who) }
            busy = false
        }
    }

    @ViewBuilder private var follow: some View {
        let name = start?.who == "codex" || start == nil && who == .codex ? "Codex" : "Claude"
        let here = store.folders.first { $0.id == start?.folder } ?? place
        switch start?.state {
        case "trust":
            Full(mood: .needsYou, title: "First time in \(here?.name ?? "this folder")", text: "\(name) asks if you trust the files in this folder. It can read, change and run them.", code: here?.path ?? "") {
                Button { act { if await Store.isOwner("Trust \(here?.name ?? "this folder") on \(store.name)") { await store.trust($0) } } } label: { Label("Trust it with Face ID", systemImage: "faceid") }.buttonStyle(Pill(main: true))
                Button("Not now") { dismiss() }.buttonStyle(Pill(plain: true))
            }
        case "failed":
            Full(mood: .error, title: "\(name) did not start", text: start?.why ?? "", note: store.task.isEmpty ? "" : "Your task is kept for the next try.") {
                Button("Try again") { act { await store.forgetStart($0); number = nil } }.buttonStyle(Pill(main: true))
                Button("Close") { act { await store.forgetStart($0); dismiss() } }.buttonStyle(Pill(plain: true))
            }
        default:
            Full(mood: .thinking, title: "Starting \(name)", text: store.silent ?? "In \(here?.name ?? "its folder") on \(store.name). Your task goes in as soon as it is ready.") {
                Button("Do not wait here") { dismiss() }.buttonStyle(Pill(plain: true))
            }
        }
    }

    private func act(_ what: @escaping (Int) async -> Void) {
        guard let number else { return }
        busy = true
        Task { await what(number); busy = false }
    }
}

private struct Folders: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let chosen: String
    let choose: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Heading("Used lately")
                ForEach(store.folders) { folder in
                    Button { choose(folder.id); dismiss() } label: {
                        HStack { Row(icon: "folder", title: folder.name, detail: folder.path); if folder.id == chosen { Image(systemName: "checkmark").fontWeight(.semibold).padding(.trailing, 8) } }
                    }
                    .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16)).accessibilityAddTraits(folder.id == chosen ? .isSelected : [])
                }
                Heading("Not in the list?")
                Text("Only folders the PC offers can be used from here. Add one at the PC: Connections, then Phone, then Folders.").font(.nubi(17)).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
        }
        .background(Ink.page).foregroundStyle(Ink.text).navigationTitle("Folder").navigationBarTitleDisplayMode(.inline)
    }
}

/// One message for the whole page: the ghost, words, and what can be done.
struct Full<Buttons: View>: View {
    let mood: Mood
    let title: String
    let text: String
    var code = ""
    var note = ""
    @ViewBuilder let buttons: Buttons

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                MyPC(width: 250, mood: mood).padding(.top, 40).padding(.bottom, 14)
                Text(title).font(.nubi(30, bold: true)).tracking(-0.7)
                Text(text).font(.nubi(17)).foregroundStyle(Ink.quiet)
                if !code.isEmpty { Text(code).font(.code(15)) }
                if !note.isEmpty { Text(note).font(.nubi(15)) }
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 28)
        }
        .safeAreaInset(edge: .bottom) { VStack(spacing: 10) { buttons }.padding(16).background(Ink.page) }
    }
}
