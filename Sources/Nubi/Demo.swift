import Foundation

// A pretend PC, to look at every page without one. It answers the same messages as Nubi, and nothing leaves the phone.
actor Demo: Lead {
    static let pcs = [Saved(id: "demo-home", name: "Home PC", arc: 0, laptop: true), Saved(id: "demo-work", name: "Work PC", arc: 1)]
    private let home: Bool
    private var view: [String: Any]
    private var show: (@MainActor @Sendable (News) -> Void)?
    private var over = false

    init(_ id: String) {
        home = id == "demo-home"
        view = Self.sample(home: id == "demo-home", now: Date.now.timeIntervalSince1970 * 1000)
    }

    func listen(_ show: @escaping @MainActor @Sendable (News) -> Void) async throws {
        self.show = show
        await show(.way(home ? .wifi : .internet))
        try await push()
        while !over { try await Task.sleep(for: .milliseconds(300)) }
        throw Refused(why: "Closed")
    }

    func close() { over = true }

    private func push() async throws {
        let shown = try JSONDecoder().decode(Shown.self, from: JSONSerialization.data(withJSONObject: view))
        await show?(.view(shown))
    }

    func ask(_ message: Data) async throws -> Data {
        guard !over, let it = try JSONSerialization.jsonObject(with: message) as? [String: Any] else { throw Refused(why: "Not connected to the PC") }
        try? await Task.sleep(for: .milliseconds(120))
        let answer = try await act(it)
        try await push()
        return try JSONSerialization.data(withJSONObject: ["id": 1, "ok": answer])
    }

    private func change(_ list: String, _ id: String, _ key: String = "id", _ how: (inout [String: Any]) -> Void) {
        guard var all = view[list] as? [[String: Any]], let n = all.firstIndex(where: { $0[key] as? String == id }) else { return }
        how(&all[n]); view[list] = all
    }

    private func answered(_ request: Any?, _ how: (inout [String: Any]) -> Void) {
        guard var all = view["agents"] as? [[String: Any]], let n = all.firstIndex(where: { ($0["request"] as? [String: Any])?["id"] as? Int == request as? Int }) else { return }
        all[n]["request"] = NSNull(); how(&all[n]); view["agents"] = all
    }

    private func pc(_ key: String, _ value: Any) { var pc = view["pc"] as? [String: Any] ?? [:]; pc[key] = value; view["pc"] = pc }
    private func music(_ change: (inout [String: Any]) -> Void) {
        guard var it = view["music"] as? [String: Any] else { return }
        let now = Date.now.timeIntervalSince1970 * 1000
        if it["playing"] as? Bool == true { it["pos_ms"] = (it["pos_ms"] as? Double ?? 0) + now - (it["at_ms"] as? Double ?? now) }
        it["at_ms"] = now; change(&it); view["music"] = it
    }

    private func act(_ it: [String: Any]) async throws -> Any {
        let now = Date.now.timeIntervalSince1970 * 1000, id = it["key"] as? String ?? ""
        switch it["do"] as? String {
        case "tell": change("agents", id, "key") { $0["state"] = "working"; $0["activity"] = "Thinking"; $0["asked"] = it["text"]; $0["story"] = [Any](); $0["started_ms"] = now }
        case "untell": change("agents", id, "key") { $0["queue"] = ($0["queue"] as? [[String: Any]] ?? []).filter { $0["id"] as? Int != it["task"] as? Int } }
        case "stop": change("agents", id, "key") { $0["state"] = "idle"; $0["activity"] = "Stopped"; $0["changed_ms"] = now }
        case "allow", "answer": answered(it["request"]) { $0["state"] = "working"; $0["activity"] = "Going on"; $0["started_ms"] = now }
        case "deny": answered(it["request"]) { $0["state"] = "idle"; $0["activity"] = "You did not allow the command"; $0["changed_ms"] = now }
        case "chat": return ["lines": [["kind": "me", "text": "Fix the basket when a coupon is removed", "output": "", "failed": false], ["kind": "agent", "text": "The total is only counted when a coupon is added. I count it again on removal too.", "output": "", "failed": false],
                                       ["kind": "command", "text": "cargo test basket", "output": "test basket::coupon_added ... ok\ntest basket::coupon_removed ... ok", "failed": false]], "older": NSNull()]
        case "lock": pc("locked", true)
        case "unlock":
            if let pin = it["secret"] as? String, pin == "0000" { throw Refused(why: "Windows refused this PIN") }
            try? await Task.sleep(for: .seconds(1.5)); pc("locked", false)
        case "set", "press":
            guard var controls = view["controls"] as? [String: Any], var tiles = controls["tiles"] as? [[String: Any]], let n = tiles.firstIndex(where: { $0["id"] as? String == it["tile"] as? String }) else { break }
            if it["tile"] as? String == "lock" { pc("locked", true) }
            if let on = it["on"] { tiles[n]["on"] = on }
            if let value = it["value"] { tiles[n]["value"] = value }
            controls["tiles"] = tiles; view["controls"] = controls
        case "output":
            guard var controls = view["controls"] as? [String: Any], let all = controls["outputs"] as? [[String: Any]] else { break }
            controls["outputs"] = all.map { one in one.merging(["on": one["id"] as? String == it["output"] as? String]) { $1 } }; view["controls"] = controls
        case "play": music { $0["playing"] = it["on"] ?? true }
        case "skip": music { $0["pos_ms"] = 0.0; $0["title"] = $0["title"] as? String == "Night Ferry" ? "Paper Boats" : "Night Ferry" }
        case "seek": music { $0["pos_ms"] = it["pos_ms"] }
        case "lyrics": return [["at_ms": 0, "text": "The harbour lights go out in rows"], ["at_ms": 60000, "text": "You said the last boat never slows"], ["at_ms": 120000, "text": "I hold the rail and count to ten"]]
        case "get":
            let of = it["of"] as? String ?? ""
            if it["what"] as? String == "clip", let clip = (view["clips"] as? [[String: Any]])?.first(where: { $0["id"] as? String == of }), clip["kind"] as? String != "image" { return ["data": Data((clip["text"] as? String ?? "").utf8).base64EncodedString()] }
            return ["data": Self.dot]
        case "put":
            guard it["part"] as? Int == (it["parts"] as? Int ?? 1) - 1 else { break }
            let data = Data(base64Encoded: it["data"] as? String ?? "") ?? Data()
            if it["what"] as? String == "clip" {
                let clip: [String: Any] = ["id": UUID().uuidString, "kind": it["kind"] ?? "text", "text": String(decoding: it["kind"] as? String == "image" ? Data() : data, as: UTF8.self), "at_ms": now, "mine": true, "bytes": data.count]
                view["clips"] = [clip] + (view["clips"] as? [[String: Any]] ?? [])
            } else { view["shelf"] = [["id": UUID().uuidString, "name": it["name"] ?? "File", "bytes": data.count]] + (view["shelf"] as? [[String: Any]] ?? []) }
        case "timer": view["timer"] = (it["minutes"] as? Int).map { ["minutes": $0, "ends_ms": now + Double($0) * 60000] as [String: Any] } ?? ["minutes": 25]
        case "note": view["note"] = ["text": it["text"] ?? "", "version": (it["version"] as? Int ?? 0) + 1]
        case "daily": return ["lines": [["id": "1", "text": "Coupons can be removed from the basket again"], ["id": "2", "text": "The contact form on the travel blog sends mail"], ["id": "3", "text": "Photos sort by the date they were taken"]], "formats": ["Bullets", "Paragraphs", "Standup", "Team chat", "Email"]]
        case "daily-write":
            try? await Task.sleep(for: .seconds(1))
            return ["text": "Coupons can be removed from the basket again.\nThe contact form on the travel blog sends mail."]
        case "remove-phone": view["phones"] = (view["phones"] as? [[String: Any]] ?? []).filter { $0["id"] as? String != it["phone"] as? String }
        case "push": view["push"] = ["on": it["topic"] != nil]
        case "start": view["starts"] = [["id": 1, "folder": it["folder"] ?? "f1", "who": it["who"] ?? "claude", "state": "trust", "why": "", "key": NSNull()] as [String: Any]]; return ["start": 1]
        case "trust": change("agents", "claude:shop", "key") { $0["asked"] = "Your new task" }; view["starts"] = [["id": 1, "folder": "f1", "who": "claude", "state": "running", "why": "", "key": "claude:shop"] as [String: Any]]
        case "forget-start": view["starts"] = [Any]()
        case "term-open": await show?(.term("PS C:\\Work> "))
        case "term-type": await show?(.term("\(it["text"] as? String ?? "")\nThis is a sample. Nothing runs.\nPS C:\\Work> "))
        case "term-key": await show?(.term(it["key"] as? String == "ctrl-c" ? "^C\nPS C:\\Work> " : ""))
        case "sync-files": return [["id": "r1", "name": "CLAUDE.md", "changed_ms": now - 900_000], ["id": "r2", "name": "AGENTS.md", "changed_ms": now - 90_000_000], ["id": "r3", "name": "CLAUDE.md", "project": "web-shop", "changed_ms": now - 190_000_000]]
        case "sync-file": return ["text": "# How I like to work\n\n- Say what you will change before you change it.\n- Ask before you publish anything.", "version": 1]
        case "sync-choose": sync("clashes", it["clash"])
        case "sync-join": sync("joins", it["join"])
        case "term-close", "sync-save", "enroll", "unenroll": break
        default: throw Refused(why: "This Nubi does not know that. Update it.")
        }
        return NSNull()
    }

    private func sync(_ list: String, _ id: Any?) {
        guard var sync = view["sync"] as? [String: Any], let all = sync[list] as? [[String: Any]] else { return }
        sync[list] = all.filter { $0["id"] as? String != id as? String }; view["sync"] = sync
    }

    private static let dot = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkiO7/DwADYgHiGDhVcAAAAABJRU5ErkJggg=="

    private static func sample(home: Bool, now: Double) -> [String: Any] {
        func agent(_ key: String, _ who: String, _ name: String, _ state: String, _ activity: String, _ asked: String, _ story: [String], _ minutes: Double, request: Any = NSNull(), queue: [[String: Any]] = []) -> [String: Any] {
            ["key": key, "provider": who, "name": name, "folder": name, "cwd": "C:\\Work\\\(name)", "state": state, "activity": activity, "changed_ms": now - minutes * 60000, "started_ms": now - minutes * 60000, "stuck": "", "asked": asked,
             "story": story.map { ["text": $0, "result": "", "files": [String]()] as [String: Any] }, "done": NSNull(), "queue": queue, "error": NSNull(), "can_type": true, "has_chat": true, "in_terminal": false, "request": request]
        }
        func window(_ id: String, _ used: Double, _ hours: Double) -> [String: Any] { ["id": id, "label": id, "used_percent": used, "resets_at": (now / 1000 + hours * 3600).rounded()] }
        func tile(_ id: String, _ name: String, _ kind: String, _ more: [String: Any] = [:]) -> [String: Any] { ["id": id, "name": name, "kind": kind].merging(more) { $1 } }
        let question: [String: Any] = ["id": 1, "kind": "question", "tool": "AskUserQuestion", "created_ms": now - 20000, "expires_ms": now + 215000, "input": ["questions": [["question": "Which database should the new service use?", "multiSelect": false,
            "options": [["label": "Postgres", "description": "Already runs in production"], ["label": "SQLite", "description": "One file, no server"], ["label": "Keep the JSON files", "description": ""]]] as [String: Any]]]]
        let command: [String: Any] = ["id": 2, "kind": "permission", "tool": "Bash", "created_ms": now - 5000, "expires_ms": now + 90000, "input": ["command": "git add -A && git commit -m \"Add holiday opening hours\" && git push origin main", "description": "Save the new opening hours and send them to GitHub"]]
        var view: [String: Any] = [
            "pc": ["name": home ? "Home PC" : "Work PC", "locked": home, "battery": home ? 78 as Any : NSNull(), "charging": false],
            "agents": home ? [agent("claude:billing", "claude", "billing-api", "waiting", "", "Set up storage for the new billing service", ["Read 6 files"], 1, request: question),
                              agent("claude:website", "claude", "website", "waiting", "", "Add the holiday opening hours and put it online", ["Changed hours.html and footer.html"], 0, request: command),
                              agent("claude:shop", "claude", "web-shop", "working", "Running the basket tests", "Fix the basket when a coupon is removed", ["Changed basket.rs and coupon.rs", "Built the project"], 8, queue: [["id": 1, "text": "Write a test for two coupons"]])]
                : [agent("codex:docs", "codex", "docs", "working", "Thinking", "Bring the setup guide up to date", ["Read 11 files"], 4), agent("codex:photos", "codex", "photo-sorter", "idle", "Photos are now sorted by the date they were taken", "Sort by date taken, not by file date", ["Changed sort.py"], 35)],
            "usage": [["provider": "claude", "status": "ok", "message": NSNull(), "windows": [window("5h", 34, 2.9), window("7d", 44, 90)], "fetched_ms": now], ["provider": "codex", "status": "ok", "message": NSNull(), "windows": [window("5h", 7, 3.4), window("7d", 91, 42)], "fetched_ms": now]],
            "can": ["allow": true, "start": true, "rules": true, "unlock": true, "terminal": true, "stop": true],
            "folders": [["id": "f1", "name": "recipe-box", "path": "C:\\Work\\recipe-box"], ["id": "f2", "name": "invoices", "path": "C:\\Work\\invoices"]], "starts": [Any](),
            "controls": ["tiles": [tile("vol", "Volume", "level", ["value": 42]), tile("bri", "Brightness", "level", ["value": 70]), tile("wifi", "Wi-Fi", "toggle", ["on": true, "detail": "Home 5G"]), tile("bt", "Bluetooth", "toggle", ["on": true, "detail": "Headphones"]),
                                   tile("micmute", "Mute mic", "toggle", ["on": false]), tile("night", "Night light", "toggle", ["on": false]), tile("dark", "Dark mode", "toggle", ["on": true]), tile("focus", "Do not disturb", "toggle", ["on": false]), tile("awake", "Keep awake", "toggle", ["on": true]),
                                   tile("shot", "Screenshot", "press"), tile("lock", "Lock PC", "press")], "outputs": [["id": "a", "name": "Speakers", "on": true], ["id": "b", "name": "Headphones", "on": false]]] as [String: Any],
            "clips": [["id": "a", "kind": "text", "text": "Invoice 2041 is due on 15 January. Please pay to the new account.", "at_ms": now - 120_000], ["id": "b", "kind": "code", "text": "cargo test basket", "at_ms": now - 1_500_000], ["id": "d", "kind": "color", "text": "#1b5560", "at_ms": now - 4_000_000]],
            "timer": ["minutes": 25], "note": ["text": "Ask Ana about the invoice dates\n\nBuy a longer HDMI cable", "version": 1],
            "shelf": [["id": "s1", "name": "december.pdf", "bytes": 310_000], ["id": "s2", "name": "hours.docx", "bytes": 48_000]],
            "health": ["cpu": 23, "cpu_log": [20, 25, 23, 40, 35, 30, 52, 68, 55, 33, 30, 34, 26, 28, 41, 31, 24, 23], "mem_used": 9.8e9, "mem_all": 16e9, "disk_free": 315e9, "disk_all": 953e9],
            "today": ["finished": 3],
            "phones": [["id": "p1", "name": "This phone", "seen_ms": now, "this": true], ["id": "p2", "name": "Old phone", "seen_ms": now - 4.9e9, "this": false]],
            "push": ["on": false],
            "sync": ["state": "ok", "changed_ms": now - 240_000, "pcs": [["name": "Home PC", "state": "ok", "seen_ms": now - 200_000, "this": home], ["name": "Work PC", "state": "ok", "seen_ms": now - 100_000, "this": !home]], "rules": 3, "notes": 24, "projects": 5, "skills": 9,
                     "joins": [["id": "j1", "name": "Studio PC", "code": "K7M4 PQ2X 9TRB"]], "clashes": [["id": "c1", "name": "CLAUDE.md", "versions": [["pc": "Work PC", "changed_ms": now - 800_000, "text": "- Ask before you publish anything."], ["pc": "Home PC", "changed_ms": now - 1_700_000, "text": "- Never publish on a Friday."]]] as [String: Any]]] as [String: Any],
        ]
        if home { view["music"] = ["title": "Night Ferry", "artist": "Mira Holt", "playing": true, "pos_ms": 104_000.0, "len_ms": 238_000.0, "at_ms": now, "art": ""] as [String: Any] }
        return view
    }
}
