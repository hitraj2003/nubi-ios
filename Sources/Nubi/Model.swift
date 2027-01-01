import LocalAuthentication
import Network
import SwiftUI

enum Provider: String { case claude = "Claude", codex = "Codex" }

struct Choice: Hashable { let title: String; var detail = "" }
struct Question: Hashable { let text: String; let choices: [Choice]; let several: Bool }
struct Job: Hashable, Identifiable { let id: Int; let text: String }

struct Line: Hashable, Identifiable {
    enum Kind { case me, agent, command }
    let id = UUID()
    let kind: Kind
    let text: String
    var output = ""
    var failed = false
}

struct Agent: Identifiable {
    /// `terminal`: it asks something that can only be answered on the PC.
    enum State { case question, permission, terminal, working, finished }
    let id: String
    let name: String
    let provider: Provider
    let state: State
    let since: Date
    let asked: String
    let did: [String]
    let now: String
    let folder: String
    let questions: [Question]
    let command: String, reason: String, tool: String
    let request: Int?
    /// From then on the terminal on the PC asks instead.
    let ends: Date?
    let next: [Job]
    let error: String?
    let canType: Bool, hasChat: Bool
    static let permissionTime = 95.0
    var needsYou: Bool { [.question, .permission, .terminal].contains(state) }

    var time: String {
        let minutes = Int(Date.now.timeIntervalSince(since) / 60)
        if minutes < 1 { return "now" }
        if minutes < 60 { return "\(minutes) min" }
        return Calendar.current.isDateInToday(since) ? since.formatted(date: .omitted, time: .shortened) : since.formatted(.dateTime.day().month())
    }

    init(_ it: Shown.Agent) {
        id = it.key
        name = it.name.isEmpty ? it.folder : it.name
        provider = it.provider == "codex" ? .codex : .claude
        questions = it.request?.kind == "question" ? (it.request?.input?.questions ?? []).map { asks in
            Question(text: asks.question, choices: (asks.options ?? []).map { Choice(title: $0.label, detail: $0.description ?? "") }, several: asks.multiSelect ?? false)
        } : []
        request = it.request?.id
        // `expires_ms` moves on while a phone is connected, so it says nothing here. The end is that of Nubi's hooks:
        // `PERMISSION_DEADLINE_SECS` and `QUESTION_DEADLINE_SECS` in crates/nubi-core/src/protocol.rs, less 5 s.
        ends = it.request.map { Date(timeIntervalSince1970: $0.created_ms / 1000 + ($0.kind == "question" ? 235 : Agent.permissionTime)) }
        if it.request != nil { state = it.request?.kind == "question" ? .question : .permission }
        else if it.in_terminal || it.state == "waiting" { state = .terminal }
        else { state = it.state == "working" ? .working : .finished }
        let working = state != .finished
        asked = it.asked.isEmpty ? it.done?.asked ?? "" : it.asked
        did = (it.story.isEmpty && !working ? it.done?.story ?? [] : it.story).suffix(8).map { step in
            let files = step.files.map { $0.split(whereSeparator: { "/\\".contains($0) }).last.map(String.init) ?? $0 }
            let text = step.text.isEmpty ? "Changed " + files.joined(separator: ", ") : step.text
            return step.result.isEmpty ? text : "\(text), \(step.result)"
        }
        now = !it.stuck.isEmpty ? it.stuck : !working && !(it.done?.message ?? "").isEmpty ? it.done!.message : it.activity
        since = Date(timeIntervalSince1970: (it.request?.created_ms ?? (state == .working && it.started_ms > 0 ? it.started_ms : it.changed_ms)) / 1000)
        folder = it.cwd ?? it.folder
        tool = it.request?.tool ?? ""
        command = it.request?.input?.command ?? it.request?.input?.all ?? ""
        reason = it.request?.input?.command == nil ? "" : it.request?.input?.reason ?? ""
        next = it.queue.map { Job(id: $0.id, text: $0.text) }
        error = it.error; canType = it.can_type; hasChat = it.has_chat
    }
}

/// How much of its limits an agent has used.
struct Limit: Identifiable {
    struct Window: Identifiable {
        let id: String, label: String
        let used: Double
        let resets: Date?
        var name: String { label == "5h" ? "This session" : label == "7d" ? "This week" : label }
        /// The part of the time that is over, 0 to 1, where the length is known.
        var passed: Double? {
            guard let resets, let length = label == "5h" ? 5 * 3600.0 : label == "7d" ? 7 * 86400.0 : nil else { return nil }
            let left = resets.timeIntervalSinceNow
            return left > 0 && left <= length ? 1 - left / length : nil
        }
        var back: String? {
            guard let resets, resets > .now else { return nil }
            return "Resets " + (Calendar.current.isDateInToday(resets) ? resets.formatted(date: .omitted, time: .shortened) : resets.formatted(.dateTime.weekday(.wide).hour().minute()))
        }
        var low: Bool { used >= 90 }
    }
    let provider: Provider
    let fresh: Bool
    let message: String?
    let fetched: Date?
    let windows: [Window]
    var id: String { provider.rawValue }
    /// The one that is used up first, as far as the numbers say.
    var fullest: Window? { windows.max { $0.used < $1.used } }

    init(_ it: Shown.Usage) {
        provider = it.provider == "codex" ? .codex : .claude
        fresh = it.status == "ok"; message = it.message
        fetched = it.fetched_ms.map { Date(timeIntervalSince1970: $0 / 1000) }
        windows = it.windows.map { Window(id: $0.id, label: $0.label, used: $0.used_percent, resets: $0.resets_at.map { Date(timeIntervalSince1970: $0) }) }
    }
}

enum PC { case locked, awake, offline }

/// An agent on one of the PCs.
struct Spot: Hashable { let pc: String; let agent: String }

// All PCs of this phone.
@MainActor @Observable
final class Hub {
    private(set) var pcs: [Store] = []
    private(set) var at = 0
    private(set) var internet = true
    /// The samples instead of a PC.
    private(set) var demo = false
    /// The last thing that did not work, until it is read.
    var problem: String?
    /// A short word that something is done, for example "Copied to this phone".
    var said: String?
    /// Counts what the PCs did, for the vibration.
    var worked = 0
    /// A newer version of this app, when there is one.
    var update: Release?
    var tab = 0
    /// What is open in the tab with the agents.
    var agentPath = NavigationPath()
    /// The secret name for ntfy: 26 letters and digits, stored with the rest.
    var topic: String { keep.topic ?? "" }

    private var keep: Keep
    private(set) var active = false
    private var leaving: Task<Void, Never>?
    private let network = NWPathMonitor()

    init() {
        keep = Keep.load()
        if keep.topic == nil { keep.topic = "nubi-" + (0..<26).map { _ in String("abcdefghijkmnpqrstuvwxyz23456789".randomElement()!) }.joined(); try? keep.save() }
        pcs = (keep.pcs ?? []).map { Store($0, self) }
        network.pathUpdateHandler = { [weak self] path in
            let there = path.status != .unsatisfied
            MainActor.assumeIsolated { self?.reached(there) }
        }
        network.start(queue: .main)
        Notices.shared.begin(self)
        #if DEBUG
        if Preview.page != nil { demo = true; tab = UserDefaults.standard.integer(forKey: "tab"); pcs = Demo.pcs.map { Store($0, self) } }
        #endif
    }

    var store: Store? { pcs.indices.contains(at) ? pcs[at] : pcs.first }
    func store(_ id: String) -> Store? { pcs.first { $0.id == id } }
    var secret: Data { keep.secret }
    var waiting: Int { pcs.reduce(0) { $0 + $1.waiting.count } }

    func choose(_ id: String) { if let n = pcs.firstIndex(where: { $0.id == id }) { at = n } }
    func move(_ by: Int) { at = min(max(0, at + by), pcs.count - 1) }

    private func reached(_ there: Bool) {
        let back = there && !internet
        internet = there
        // Not after the pause, which can be long by now.
        if back && active { for pc in pcs where pc.pc == .offline { pc.retry() } }
    }

    func start() {
        leaving?.cancel(); leaving = nil
        active = true
        for pc in pcs { pc.start() }
        Task { await Release.lookSometimes(self) }
    }

    /// The app is left. iOS lets it go on for about 30 seconds; so long it still hears what happens.
    func leave() {
        active = false
        // Here and not only in the page: iOS may not take a page away before the app is open again.
        for pc in pcs { pc.endTerminal() }
        Notices.plan()
        guard !demo, !pcs.isEmpty else { return stop() }
        let time = UIApplication.shared.beginBackgroundTask { [weak self] in self?.leaving?.cancel(); self?.stop() }
        leaving = Task {
            try? await Task.sleep(for: .seconds(22))
            if !Task.isCancelled { stop(); await Radio.shared.close() }
            UIApplication.shared.endBackgroundTask(time)
        }
    }

    /// iOS woke the app for a moment: hear every PC once.
    func look() async {
        Notices.plan()
        guard !active, !demo else { return }
        for pc in pcs { pc.start() }
        for _ in 0..<40 where !active && pcs.contains(where: \.trying) { try? await Task.sleep(for: .milliseconds(500)) }
        if !active { stop(); await Radio.shared.close() }
    }

    func open(_ pc: String, _ agent: String) {
        choose(pc); tab = 1
        agentPath = NavigationPath()
        if !agent.isEmpty, store(pc) != nil { agentPath.append(Spot(pc: pc, agent: agent)) }
    }

    func stop() {
        active = false
        for pc in pcs { pc.stop() }
        Task { await Radio.shared.close() }
    }

    /// Stored when something about a PC changed.
    func save() {
        guard !demo else { return }
        keep.pcs = pcs.map(\.saved)
        do { try keep.save() } catch { problem = error.localizedDescription }
    }

    func pair(_ code: PairCode) async throws {
        let wire = try await Wire.open(keep.secret, to: code.pc, near: code.near, first: ["pair": code.code, "name": UIDevice.current.name])
        await wire.close()
        try add(code.pc, code.near)
    }

    /// With only the 16 characters. The PC answers at the place the code stands for, and says who it is.
    func pair(typed code: String) async throws {
        let wire = try await Wire.open(keep.secret, to: Wire.place(code), near: [], first: ["pair": code, "name": UIDevice.current.name])
        let pc = await wire.pc?.lowercased(), near = await wire.near
        await wire.close()
        guard let pc, pc.count == 64, pc.allSatisfy(\.isHexDigit) else { throw Refused(why: "The PC did not say who it is") }
        try add(pc, near)
    }

    private func add(_ pc: String, _ near: [String]) throws {
        if demo { leaveDemo() }
        var next = keep
        // Each PC starts with a color of its own.
        let known = pcs.first { $0.id == pc }?.saved
        var new = known ?? Saved(id: pc, arc: pcs.count % arcs.count)
        new.near = Near.joined(near, new.near)
        next.pcs = pcs.map(\.saved).filter { $0.id != pc } + [new]
        try next.save()
        keep = next
        store(pc)?.stop()
        let fresh = Store(new, self)
        pcs = pcs.filter { $0.id != pc } + [fresh]
        at = pcs.count - 1; tab = 0
        fresh.start()
    }

    func forget(_ store: Store) {
        if demo { return leaveDemo() }
        store.stop()
        Vault.drop(store.id)
        pcs.removeAll { $0 === store }
        at = 0
        save()
    }

    func showDemo() {
        stop()
        demo = true; at = 0; tab = 0
        pcs = Demo.pcs.map { Store($0, self) }
        start()
    }

    func leaveDemo() {
        for pc in pcs { pc.stop() }
        demo = false; at = 0; tab = 0
        pcs = (keep.pcs ?? []).map { Store($0, self) }
        start()
    }
}

/// The answer to an action.
private struct Told<T: Decodable>: Decodable { let ok: T }

// Everything the screens show of one PC, as the PC sent it.
@MainActor @Observable
final class Store: Identifiable {
    let id: String
    private(set) var saved: Saved
    private(set) var pc = PC.offline
    private(set) var shown: Shown?
    private(set) var agents: [Agent] = []
    private(set) var limits: [Limit] = []
    /// The first try after the start or after "Try again".
    private(set) var trying = false
    /// Nil while it is not known.
    private(set) var way: Way?
    /// The PC no longer knows this phone.
    private(set) var refused: String?
    /// The task being written. It stays when a start fails.
    var task = ""
    /// What the open terminal wrote.
    private(set) var terminal = ""
    private(set) var terminalOpen = false
    /// Pictures already fetched.
    private(set) var pictures: [String: UIImage] = [:]

    private weak var hub: Hub?
    private var line: (any Lead)?
    private var running: Task<Void, Never>?
    private var reading = false
    private var asked = Date.distantPast

    init(_ saved: Saved, _ hub: Hub) { id = saved.id; self.saved = saved; self.hub = hub }

    var name: String { saved.name }
    var laptop: Bool { saved.laptop }
    var arc: Int { saved.arc }
    var internet: Bool { hub?.internet ?? true }
    var battery: Int? { shown?.pc.battery }
    var charging: Bool { shown?.pc.charging ?? false }
    var folders: [Shown.Folder] { shown?.folders ?? [] }
    var starts: [Shown.Start] { shown?.starts ?? [] }
    /// The PC has the switches.
    var hasSwitches: Bool { shown?.can != nil }
    /// What the switches on the PC allow. A PC that does not send them allows commands and nothing else.
    var can: (allow: Bool, start: Bool, rules: Bool, unlock: Bool, terminal: Bool, stop: Bool) {
        guard let can = shown?.can else { return (true, false, false, false, false, false) }
        return (can.allow ?? false, can.start ?? false, can.rules ?? false, can.unlock ?? false, can.terminal ?? false, can.stop ?? false)
    }
    func has(_ part: String) -> Bool { saved.parts.contains(part) }

    /// What was asked or running when the PC went away is not known any more.
    var waiting: [Agent] { pc == .offline ? [] : agents.filter(\.needsYou) }
    func with(_ state: Agent.State) -> [Agent] { pc == .offline && state != .finished ? [] : agents.filter { $0.state == state } }
    func agent(_ id: String) -> Agent? { agents.first { $0.id == id } }

    var mood: Mood {
        switch pc {
        case .offline: trying ? .thinking : .asleep
        case .locked: .locked
        case .awake: !waiting.isEmpty ? .needsYou : with(.working).isEmpty ? .idle : .working
        }
    }

    /// Why nothing can be sent now.
    var silent: String? { pc != .offline ? nil : internet ? "\(name) is offline" : "No internet on this phone" }

    var seenText: String? {
        guard let seen = saved.seen else { return nil }
        let time = seen.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(seen) ? "today at \(time)" : "\(seen.formatted(.dateTime.day().month())) at \(time)"
    }

    /// Changes what the phone keeps about this PC.
    func keep(_ change: (inout Saved) -> Void) { change(&saved); hub?.save() }

    // MARK: Connection

    /// While the app is open: connects, and connects again when the line ends.
    func start() {
        guard running == nil, let hub else { return }
        trying = true
        let secret = hub.secret, demo = hub.demo
        running = Task {
            var pause = 1.0
            while !Task.isCancelled {
                do {
                    let line: any Lead = demo ? Demo(id) : try await Wire.open(secret, to: id, near: saved.near, first: [:])
                    guard !Task.isCancelled else { await line.close(); return }
                    pause = 1
                    self.line = line
                    refused = nil
                    // A line that was given up may still bring something.
                    try await line.listen { [weak self] news in if self?.line === line { self?.take(news) } }
                } catch let error as Refused where line == nil {
                    refused = error.why
                } catch {}
                // Stopped: a new line may be open already.
                guard !Task.isCancelled else { return }
                lost()
                try? await Task.sleep(for: .seconds(pause))
                pause = min(pause * 2, 15)
            }
        }
    }

    private func lost() {
        let was = line != nil
        line = nil; pc = .offline; way = nil; trying = false; terminal = ""
        if was { hub?.save() }
    }

    func stop() {
        running?.cancel()
        running = nil
        if let line { Task { await line.close() } }
        lost()
    }

    func retry() { stop(); start() }

    private func take(_ news: News) {
        switch news {
        case .view(let shown): show(shown)
        case .way(let now): way = now
        case .term(let text): terminal = String((terminal + text).suffix(100_000))
        case .near(let found):
            let near = Near.joined(found, saved.near)
            if near != saved.near { keep { $0.near = near } }
        }
    }

    private func show(_ new: Shown) {
        shown = new
        pc = new.pc.locked ? .locked : .awake
        trying = false
        agents = new.agents.map(Agent.init).sorted { $0.since > $1.since }
        limits = new.usage.map(Limit.init)
        let parts = [("controls", new.controls?.value != nil), ("today", new.today?.value != nil), ("clips", new.clips?.value != nil), ("timer", new.timer?.value != nil), ("note", new.note?.value != nil),
                     ("shelf", new.shelf?.value != nil), ("health", new.health?.value != nil), ("terminal", new.can?.terminal != nil), ("unlock", new.can?.unlock != nil), ("sync", new.sync?.value != nil)].filter(\.1).map(\.0)
        let laptop = new.pc.battery != nil
        let changed = saved.name != new.pc.name || saved.laptop != laptop || saved.parts != parts
        if let timer = new.timer?.value { Notices.follow(id, runs: timer.ends_ms != nil) }
        if let hub, !hub.demo { Notices.shared.take(new, pc: id, quiet: hub.active) }
        saved.name = new.pc.name; saved.laptop = laptop; saved.parts = parts; saved.seen = .now
        if changed { hub?.save() }
        if let today = new.today?.value, saved.day?.isOld(finished: today.finished, at: .now) ?? true { Task { await readDay(quiet: true) } }
    }

    /// Reads the day and keeps it, so that the summary also works when the PC is gone. Never with an error box: the page says itself when there is no day.
    /// `quiet`: not asked for by a page.
    func readDay(quiet: Bool = false) async {
        struct Told: Decodable, Sendable { let lines: [Day.Line]; let formats: [String] }
        // One that failed is not asked for again with each change on the PC.
        guard !reading, pc != .offline, !quiet || Date.now.timeIntervalSince(asked) > 120 else { return }
        reading = true; asked = .now; defer { reading = false }
        let finished = shown?.today?.value?.finished ?? 0
        if let told: Told = await fetch(["do": "daily"], quiet: true) { keep { $0.day = Day(lines: Array(told.lines.prefix(200)), formats: told.formats, read: .now, finished: finished) } }
    }

    // MARK: Actions. The screens change when the PC says so, not before.

    private func ask(_ action: [String: Any]) async throws -> Data {
        guard let line else { throw Refused(why: "Not connected to \(name)") }
        return try await line.ask(JSONSerialization.data(withJSONObject: action))
    }

    /// True when the PC did it.
    @discardableResult
    func act(_ action: [String: Any]) async -> Bool {
        do { _ = try await ask(action); hub?.worked += 1; return true } catch { hub?.problem = error.localizedDescription; return false }
    }

    /// What the PC answers, or nil when it refused.
    func fetch<T: Decodable & Sendable>(_ action: [String: Any], quiet: Bool = false) async -> T? {
        do { return try JSONDecoder().decode(Told<T>.self, from: try await ask(action)).ok }
        catch { if !quiet && !(error is CancellationError) { hub?.problem = error is Refused ? error.localizedDescription : "The PC sent something this app cannot read. Update both." }; return nil }
    }

    func say(_ text: String, to id: String) async -> Bool { await act(["do": "tell", "key": id, "text": text]) }
    func drop(_ job: Job, of id: String) async { await act(["do": "untell", "key": id, "task": job.id]) }
    func answer(_ request: Int, _ answers: [String: String]) async -> Bool { await act(["do": "answer", "request": request, "answers": answers]) }
    @discardableResult func allow(_ request: Int) async -> Bool { await act(["do": "allow", "request": request]) }
    func deny(_ request: Int) async { await act(["do": "deny", "request": request]) }
    func lock() async { await act(["do": "lock"]) }

    // MARK: Files and pictures. A message to the PC holds 256 KiB, so what goes there goes in parts.

    struct Whole: Decodable, Sendable { let data: String }

    /// `what`: "clip", "shelf" or "art".
    func get(_ what: String, _ id: String, small: Bool = false) async -> Data? {
        let whole: Whole? = await fetch(["do": "get", "what": what, "of": id, "small": small], quiet: small)
        return whole.flatMap { Data(base64Encoded: $0.data) }
    }

    func picture(_ what: String, _ id: String) async {
        let key = "\(what) \(id)"
        guard pictures[key] == nil, pc != .offline, let data = await get(what, id, small: true), let image = UIImage(data: data) else { return }
        if pictures.count > 60 { pictures = [:] }
        pictures[key] = image
    }

    func put(_ what: String, _ data: Data, name: String, kind: String) async -> Bool {
        let size = 150_000, parts = max(1, (data.count + size - 1) / size), number = UUID().uuidString
        guard data.count <= 50_000_000 else { hub?.problem = "This is too large. 50 MB fit."; return false }
        for part in 0..<parts {
            let piece = data.subdata(in: part * size..<min(data.count, (part + 1) * size)).base64EncodedString()
            let message: [String: Any] = ["do": "put", "what": what, "upload": number, "name": name, "kind": kind, "part": part, "parts": parts, "data": piece]
            if part < parts - 1 { do { _ = try await ask(message) } catch { hub?.problem = error.localizedDescription; return false } }
            else { return await act(message) }
        }
        return false
    }

    func openTerminal() async {
        terminalOpen = await act(["do": "term-open"])
        // Left while the PC was opening it.
        if hub?.active != true { endTerminal() }
    }

    /// Opening it again asks for Face ID.
    func endTerminal() {
        guard terminalOpen else { return }
        terminalOpen = false; terminal = ""
        Task { let _: Bool? = await fetch(["do": "term-close"], quiet: true) }
    }

    func unlock(_ with: [String: String]) async throws { _ = try await ask((["do": "unlock"] as [String: Any]).merging(with) { $1 }); hub?.worked += 1 }

    /// The number of the start, or nil when the PC refused.
    func begin(_ text: String, folder: String, who: Provider) async -> Int? {
        struct Reply: Decodable { struct Number: Decodable { let start: Int }; let ok: Number }
        do {
            let data = try await ask(["do": "start", "folder": folder, "who": who == .codex ? "codex" : "claude", "text": text])
            let number = try JSONDecoder().decode(Reply.self, from: data).ok.start
            hub?.worked += 1
            return number
        } catch { hub?.problem = error.localizedDescription; return nil }
    }
    func trust(_ start: Int) async { await act(["do": "trust", "start": start]) }
    func forgetStart(_ start: Int) async { await act(["do": "forget-start", "start": start]) }

    func chat(_ id: String, before: Int?) async throws -> (lines: [Line], older: Int?) {
        struct Reply: Decodable { let ok: Page }
        var action: [String: Any] = ["do": "chat", "key": id]
        if let before { action["before"] = before }
        let page = try JSONDecoder().decode(Reply.self, from: try await ask(action)).ok
        return (page.lines.map { Line(kind: $0.kind == "me" ? .me : $0.kind == "command" ? .command : .agent, text: $0.text, output: $0.output, failed: $0.failed) }, page.older)
    }

    // Face ID, or the phone's passcode when Face ID does not work.
    static func isOwner(_ reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}
