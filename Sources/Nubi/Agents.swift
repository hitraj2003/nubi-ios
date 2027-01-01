import SwiftUI

// All agents of all PCs.
struct AgentsList: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    private typealias One = (pc: Store, agent: Agent)
    private var several: Bool { hub.pcs.count > 1 }

    private func all(_ pick: (Store) -> [Agent]) -> [One] { hub.pcs.flatMap { pc in pick(pc).map { (pc, $0) } }.sorted { $0.agent.since > $1.agent.since } }

    var body: some View {
        let waiting = all { $0.waiting }, working = all { $0.with(.working) }, finished = all { $0.with(.finished) }
        let none = hub.pcs.allSatisfy(\.agents.isEmpty)
        ScrollView {
            VStack(spacing: 0) {
                Head(title: none ? "No agents yet" : waiting.isEmpty ? "Nothing needs you" : waiting.count == 1 ? "One needs you" : "\(waiting.count) need you",
                     detail: none ? "" : "\(working.count) working, \(finished.count) finished" + (several ? ", on \(hub.pcs.count) PCs" : "")) {
                    if store.can.start && store.pc != .offline {
                        NavigationLink { NewTask() } label: { Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 44, height: 44).background(Ink.tile, in: .circle) }
                            .buttonStyle(.plain).accessibilityLabel("New task")
                    }
                }
                VStack(spacing: 8) {
                    if !waiting.isEmpty {
                        Heading("Needs you")
                        ForEach(waiting, id: \.agent.id) { one in NavigationLink(value: Spot(pc: one.pc.id, agent: one.agent.id)) { NeedCard(agent: one.agent, pc: several ? one.pc.name : "") }.buttonStyle(Card()) }
                    }
                    if store.pc != .offline { starts }
                    group("Working", working)
                    group("Finished", finished)
                    if none && store.pc != .offline {
                        VStack(spacing: 8) {
                            Picture(mood: .idle, width: 190).padding(.bottom, 10)
                            Text("Start Claude Code or Codex on the PC").font(.nubi(22, bold: true))
                            Text("It shows up here by itself.").font(.nubi(17)).foregroundStyle(Ink.quiet)
                        }
                        .multilineTextAlignment(.center).padding(.top, 44)
                    }
                    if let most = store.limits.filter({ $0.fullest != nil }).max(by: { $0.fullest!.used < $1.fullest!.used }), let window = most.fullest {
                        Heading("Limits")
                        NavigationLink { Limits() } label: {
                            Row(icon: window.low ? "exclamationmark.triangle" : "gauge.with.dots.needle.33percent", title: "\(most.provider.rawValue), \(Int(window.used.rounded()))% used", detail: [window.name, window.back].compactMap { $0 }.joined(separator: ". "), warn: window.low, goes: true)
                        }
                        .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 28)
            }
        }
        .background(Ink.page).foregroundStyle(Ink.text).toolbar(.hidden, for: .navigationBar)
    }

    private var starts: some View {
        ForEach(store.starts.filter { $0.state != "running" }) { start in
            let who = start.who == "codex" ? "Codex" : "Claude"
            NavigationLink { NewTask(number: start.id) } label: {
                Row(icon: start.state == "starting" ? "hourglass" : "exclamationmark.triangle", title: start.state == "failed" ? "\(who) did not start" : start.state == "trust" ? "\(who) asks if you trust a folder" : "Starting \(who)",
                    detail: store.folders.first { $0.id == start.folder }?.name ?? "", warn: start.state != "starting", goes: true)
            }
            .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16)).padding(.top, 8)
        }
    }

    @ViewBuilder private func group(_ title: String, _ list: [One]) -> some View {
        if !list.isEmpty {
            VStack(spacing: 0) {
                Heading(title)
                ForEach(list, id: \.agent.id) { one in
                    NavigationLink(value: Spot(pc: one.pc.id, agent: one.agent.id)) {
                        HStack(alignment: .top, spacing: 14) {
                            Logo(provider: one.agent.provider).padding(.top, 2)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(one.agent.name).font(.nubi(17, bold: true)).lineLimit(1)
                                if several { Text(one.pc.name).font(.nubi(15)).foregroundStyle(Ink.quiet) }
                                Text(one.agent.now).lineLimit(2).font(.nubi(15)).foregroundStyle(Ink.quiet).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Ago(agent: one.agent).font(.nubi(14)).foregroundStyle(Ink.quiet)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 10).frame(minHeight: 60).contentShape(.rect)
                    }
                    .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                }
            }
        }
    }
}

struct AgentPage: View {
    @Environment(Store.self) private var store
    let id: String
    @State private var draft = ""
    @State private var chat = false
    @State private var stopping = false

    var body: some View {
        if let agent = store.agent(id) {
            if agent.state == .permission { Permission(agent: agent).id(agent.request) } else { page(agent) }
        } else {
            Text("This agent has ended").font(.nubi(17)).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.page).foregroundStyle(Ink.quiet)
        }
    }

    private func page(_ agent: Agent) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !agent.asked.isEmpty { Mine(text: agent.asked) }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(agent.did.enumerated()), id: \.offset) { Label($0.element, systemImage: "checkmark").foregroundStyle(Ink.quiet) }
                }
                .font(.nubi(15))
                switch agent.state {
                case .question:
                    Questions(agent: agent).id(agent.request).disabled(store.silent != nil)
                    if let ends = agent.ends { Text("After \(ends.formatted(date: .omitted, time: .shortened)) the terminal on the PC asks instead.").font(.nubi(15)).foregroundStyle(Ink.quiet) }
                case .terminal:
                    Text(agent.now).font(.nubi(20, bold: true))
                    Text("It asks this in its terminal. Answer it on the PC.").font(.nubi(15)).foregroundStyle(Ink.warn)
                case .working: HStack(spacing: 10) { Picture(mood: .working, width: 40); Text(agent.now).font(.nubi(15, bold: true)) }
                default: Text(agent.now).font(.nubi(20, bold: true)).textSelection(.enabled)
                }
                if let error = agent.error { Text(error).font(.nubi(15)).foregroundStyle(Ink.warn) }
                if !agent.next.isEmpty { tasks(agent) }
                if agent.hasChat { Button { chat = true } label: { Label("Open the full chat", systemImage: "text.bubble") }.buttonStyle(Pill()) }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .defaultScrollAnchor(.bottom)
        .safeAreaInset(edge: .bottom) {
            if agent.canType && !agent.needsYou {
                Reply(hint: agent.state == .working ? "Add a next task" : "Give it a new task", draft: $draft) { await store.say($0, to: id) }
            }
        }
        .background(Ink.page).foregroundStyle(Ink.text)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(agent.name).font(.nubi(17, bold: true)).lineLimit(1)
                    Group { if agent.state == .working { Ago(agent: agent, before: "Working for ") } else { Text(agent.needsYou ? "Needs you" : "Finished") } }.font(.nubi(13))
                        .foregroundStyle(agent.needsYou ? Ink.warn : Ink.quiet)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if agent.state == .working && store.can.stop { Button("Stop") { stopping = true }.font(.nubi(17, bold: true)).disabled(store.silent != nil) } else { Logo(provider: agent.provider) }
            }
        }
        .navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
        .navigationDestination(isPresented: $chat) { Chat(id: id).environment(store) }
        .confirmationDialog("Stop \(agent.name)?", isPresented: $stopping, titleVisibility: .visible) {
            Button("Stop it", role: .destructive) { Task { await store.act(["do": "stop", "key": id]) } }
            Button("Keep working", role: .cancel) {}
        } message: { Text("It stops in the middle of its work. What it already changed stays.") }
    }

    private func tasks(_ agent: Agent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Next tasks").font(.nubi(15, bold: true)).foregroundStyle(Ink.quiet)
            ForEach(agent.next) { job in
                HStack {
                    Text(job.text).font(.nubi(17))
                    Spacer()
                    Button { Task { await store.drop(job, of: id) } } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .foregroundStyle(Ink.quiet).accessibilityLabel("Remove this task")
                }
            }
        }
    }
}

// What the agent asks. One question with one answer goes out with one tap; else everything is chosen first.
struct Questions: View {
    @Environment(Store.self) private var store
    let agent: Agent
    @State private var picked: [String: [String]] = [:]
    @State private var draft = ""
    @State private var busy = false
    private var oneTap: Bool { agent.questions.count == 1 && !agent.questions[0].several }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(agent.questions, id: \.self) { question in
                Text(question.text).font(.nubi(22, bold: true)).padding(.top, 8).padding(.bottom, 4)
                ForEach(question.choices, id: \.self) { choice in row(question, choice) }
            }
            if !oneTap {
                Button("Send answers") { send(picked.mapValues { $0.joined(separator: ", ") }) }.buttonStyle(Pill(main: true))
                    .disabled(agent.questions.contains { (picked[$0.text] ?? []).isEmpty }).padding(.top, 8)
            } else {
                Reply(hint: "Or type an answer", draft: $draft) { await store.answer(agent.request ?? 0, [agent.questions[0].text: $0]) }.padding(.horizontal, -16)
            }
        }
        .disabled(busy)
    }

    private func row(_ question: Question, _ choice: Choice) -> some View {
        let on = picked[question.text]?.contains(choice.title) ?? false
        return Button {
            if oneTap { return send([question.text: choice.title]) }
            if question.several { if on { picked[question.text]?.removeAll { $0 == choice.title } } else { picked[question.text, default: []].append(choice.title) } }
            else { picked[question.text] = [choice.title] }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(choice.title).font(.nubi(17, bold: true))
                    if !choice.detail.isEmpty { Text(choice.detail).font(.nubi(15)).foregroundStyle(Ink.quiet) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        }
        .buttonStyle(Card(radius: 18)).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func send(_ answers: [String: String]) {
        busy = true
        Task { _ = await store.answer(agent.request ?? 0, answers); busy = false }
    }
}

struct Mine: View {
    let text: String
    var body: some View {
        Text(text).font(.nubi(17)).padding(.horizontal, 16).padding(.vertical, 11).background(Ink.tile, in: .rect(cornerRadius: 20))
            .frame(maxWidth: 300, alignment: .trailing).frame(maxWidth: .infinity, alignment: .trailing)
    }
}

struct Reply: View {
    let hint: String
    @Binding var draft: String
    /// False keeps what was typed.
    let send: (String) async -> Bool
    @State private var busy = false
    @Environment(Store.self) private var store
    private var text: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("", text: $draft, prompt: Text(store.silent ?? hint).foregroundStyle(Ink.quiet), axis: .vertical).font(.nubi(17)).lineLimit(1...5).padding(.vertical, 11)
            Button { busy = true; Task { if await send(text) { draft = "" }; busy = false } } label: { Image(systemName: "arrow.up").fontWeight(.semibold).frame(width: 44, height: 44) }
                .foregroundStyle(Ink.onAct).background(Ink.act, in: .circle).opacity(text.isEmpty || busy || store.silent != nil ? 0.4 : 1).disabled(text.isEmpty || busy || store.silent != nil).accessibilityLabel("Send")
        }
        .padding(.leading, 18).padding(4).background(Ink.row, in: .rect(cornerRadius: 26)).overlay { RoundedRectangle(cornerRadius: 26).stroke(Ink.edge) }
        .padding(.horizontal, 16).padding(.vertical, 8).background(Ink.page)
    }
}

struct Chat: View {
    @Environment(Store.self) private var store
    let id: String
    @State private var draft = ""
    @State private var lines: [Line] = []
    @State private var older: Int?
    @State private var problem: String?
    @State private var loading = true

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if older != nil { Button("Show earlier") { Task { await earlier() } }.buttonStyle(Pill()).disabled(loading) }
                if let problem { Text(problem).font(.nubi(15)).foregroundStyle(Ink.warn) }
                ForEach(lines) { line in
                    switch line.kind {
                    case .me: Mine(text: line.text)
                    case .agent: Text(line.text).font(.nubi(17)).textSelection(.enabled)
                    case .command:
                        VStack(alignment: .leading, spacing: 8) {
                            Text(line.text).font(.code(14)).lineLimit(12)
                            if !line.output.isEmpty { Text(line.output).font(.code(13)).foregroundStyle(line.failed ? Ink.warn : Ink.quiet).lineLimit(12) }
                        }
                        .textSelection(.enabled).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Ink.row, in: .rect(cornerRadius: 16))
                    }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .defaultScrollAnchor(.bottom)
        .overlay { if loading && lines.isEmpty { ProgressView() } }
        .safeAreaInset(edge: .bottom) {
            if let agent = store.agent(id), agent.canType, !agent.needsYou { Reply(hint: "Message", draft: $draft) { await store.say($0, to: id) } }
        }
        .background(Ink.page).foregroundStyle(Ink.text).navigationTitle(store.agent(id)?.name ?? "Chat").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
        // Read again when the agent did something, but not while earlier parts are open.
        .task(id: store.agent(id).map { "\($0.state) \($0.now) \($0.did.count)" }) { await newest() }
    }

    @State private var wentUp = false

    private func newest() async {
        guard !wentUp else { return }
        do { let page = try await store.chat(id, before: nil); if !wentUp { (lines, older) = page; problem = nil } } catch is CancellationError {} catch { problem = error.localizedDescription }
        loading = false
    }

    private func earlier() async {
        wentUp = true; loading = true
        do { let page = try await store.chat(id, before: older); lines = page.lines + lines; older = page.older; problem = nil } catch { problem = error.localizedDescription }
        loading = false
    }
}

struct Permission: View {
    @Environment(Store.self) private var store
    let agent: Agent
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Logo(provider: agent.provider)
                    VStack(alignment: .leading) {
                        Text(agent.name).font(.nubi(20, bold: true))
                        Text("\(agent.folder) on \(store.name)").font(.nubi(15)).foregroundStyle(Ink.quiet)
                    }
                }
                Text(agent.command).font(.code(17)).lineSpacing(5).textSelection(.enabled).padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Ink.from, in: .rect(cornerRadius: 18)).overlay { RoundedRectangle(cornerRadius: 18).stroke(Ink.edge) }
                if !agent.reason.isEmpty {
                    Text("What \(agent.provider.rawValue) says it does").font(.nubi(15, bold: true)).foregroundStyle(Ink.quiet).padding(.top, 8)
                    Text(agent.reason).font(.nubi(17))
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let why = store.silent { Text(why).font(.nubi(15)).foregroundStyle(Ink.warn) } else if let ends = agent.ends { left(ends) }
                if store.can.allow {
                    Button { decide { if await Store.isOwner("Allow this on \(store.name)") { await store.allow($0) } } } label: { Label("Allow with Face ID", systemImage: "faceid") }.buttonStyle(Pill(main: true))
                } else {
                    Text("Allow this at the PC. Allowing from the phone is turned off there: Connections, then Phone.").font(.nubi(15)).multilineTextAlignment(.center)
                }
                Button("Deny") { decide { await store.deny($0) } }.buttonStyle(Pill())
            }
            .disabled(busy || store.silent != nil)
            .padding(16).background(Ink.page)
        }
        .background(Ink.page).foregroundStyle(Ink.text).navigationTitle(["Bash", "PowerShell", "shell"].contains(agent.tool) ? "Run this command?" : "Allow \(agent.tool)?").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }

    private func left(_ ends: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { line in
            let seconds = min(Agent.permissionTime, max(0, ends.timeIntervalSince(line.date)))
            VStack(spacing: 8) {
                Bar(part: seconds / Agent.permissionTime, color: seconds < 20 ? Ink.warn : Ink.act)
                Text("Only this once. In \(Duration.seconds(Int(seconds)).formatted(.time(pattern: .minuteSecond))) the terminal on the PC asks instead.")
                    .font(.nubi(15)).foregroundStyle(Ink.quiet).multilineTextAlignment(.center)
            }
        }
    }

    // The request that was on the screen when it was tapped, even if another one follows.
    private func decide(_ how: @escaping (Int) async -> Void) {
        guard let request = agent.request else { return }
        busy = true
        Task { await how(request); busy = false }
    }
}
