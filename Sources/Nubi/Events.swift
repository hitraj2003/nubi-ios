import Foundation

/// Something worth a notification. The words name the agent, never the command or the question: they show on the lock screen.
struct Event: Equatable {
    enum Kind: String, CaseIterable { case needs, done, limit, battery }
    let id: String
    let kind: Kind
    let title: String, text: String
    var agent: String?

    /// Everything that is so now. `id` stays the same while it is the same thing.
    static func all(_ shown: Shown, pc: String, now: Date) -> [Event] {
        var all: [Event] = []
        for agent in shown.agents {
            let name = agent.name.isEmpty ? agent.folder : agent.name, who = agent.provider == "codex" ? "Codex" : "Claude"
            if let request = agent.request {
                all.append(Event(id: "needs \(pc) \(agent.key) \(request.id) \(Int(request.created_ms))", kind: .needs, title: request.kind == "question" ? "\(name) has a question" : "\(name) wants your OK", text: "\(who) is waiting on \(shown.pc.name)", agent: agent.key))
            } else if agent.in_terminal {
                all.append(Event(id: "needs \(pc) \(agent.key) \(Int(agent.changed_ms))", kind: .needs, title: "\(name) is waiting", text: "\(who) asks in the terminal on \(shown.pc.name)", agent: agent.key))
            } else if agent.state != "working", let done = agent.done {
                all.append(Event(id: "done \(pc) \(agent.key) \(Int(done.ended_ms))", kind: .done, title: "\(name) is finished", text: "\(who) on \(shown.pc.name)", agent: agent.key))
            }
        }
        for usage in shown.usage {
            for window in usage.windows where window.used_percent >= 90 {
                all.append(Event(id: "limit \(usage.provider) \(window.id) \(Int(window.resets_at ?? 0))", kind: .limit, title: "\(usage.provider == "codex" ? "Codex" : "Claude") limit almost reached", text: "\(Int(window.used_percent.rounded()))% is used"))
            }
        }
        if let battery = shown.pc.battery, battery <= 30, shown.pc.charging != true {
            all.append(Event(id: "battery \(pc) \(Int(now.timeIntervalSince1970 / 86400))", kind: .battery, title: "\(shown.pc.name) battery is low", text: "\(battery)% left"))
        }
        return all
    }
}

/// The code under the picture, typed by hand: 16 characters. It is also the meeting point: phone and PC make the same key from it.
enum Typed {
    static let length = 16
    static func clean(_ text: String) -> String { String(text.uppercased().filter { "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".contains($0) }.prefix(length)) }
    static func grouped(_ code: String) -> String {
        stride(from: 0, to: code.count, by: 4).map { String(code.dropFirst($0).prefix(4)) }.joined(separator: " ")
    }
}

/// When a copy of the app put on with a free Apple account stops opening. From the file that comes with it.
enum Expiry {
    static func date(_ profile: Data) -> Date? {
        guard let from = profile.range(of: Data("<?xml".utf8)), let to = profile.range(of: Data("</plist>".utf8)), from.lowerBound < to.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from: profile[from.lowerBound..<to.upperBound], format: nil) as? [String: Any] else { return nil }
        return plist["ExpirationDate"] as? Date
    }
    static var app: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: url) else { return nil }
        return date(data)
    }
}
