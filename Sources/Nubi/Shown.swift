import Foundation

// What the PC sends. Every message is in docs/phone-messages.md; the PC decides them.
struct Shown: Decodable, Sendable {
    struct PC: Decodable, Sendable { let name: String; let locked: Bool; var battery: Int?; var charging: Bool? }
    struct Step: Decodable, Sendable { let text: String; let result: String; let files: [String] }
    struct Done: Decodable, Sendable { let message: String; let ended_ms: Double; let story: [Step]; let asked: String }
    struct Job: Decodable, Sendable { let id: Int; let text: String }
    struct Request: Decodable, Sendable { let id: Int; let kind: String; var tool: String?; var input: Input?; let created_ms: Double }
    struct Option: Decodable, Sendable { let label: String; var description: String? }
    struct Question: Decodable, Sendable { let question: String; var options: [Option]?; var multiSelect: Bool? }
    struct Input: Decodable, Sendable {
        var questions: [Question]?
        var command: String?
        var reason: String?
        var all: String

        // A command can be of any tool, so what is not known is shown as it came.
        init(from decoder: Decoder) throws {
            let raw = try Raw(from: decoder)
            all = raw.text(0)
            guard case .object(let fields) = raw else { return }
            if case .string(let text)? = fields["command"] { command = text }
            if case .string(let text)? = fields["description"] { reason = text }
            questions = (try? decoder.container(keyedBy: Key.self)).flatMap { try? $0.decode([Question].self, forKey: .questions) }
        }
        private enum Key: CodingKey { case questions }
    }
    struct Agent: Decodable, Sendable {
        let key: String, provider: String, name: String, folder: String, state: String, activity: String
        var cwd: String?
        let changed_ms: Double, started_ms: Double
        let asked: String, stuck: String
        let story: [Step]
        var done: Done?
        let queue: [Job]
        var error: String?
        let can_type: Bool, has_chat: Bool, in_terminal: Bool
        var request: Request?
    }
    struct Window: Decodable, Sendable { let id: String; let label: String; let used_percent: Double; var resets_at: Double? }
    struct Usage: Decodable, Sendable { let provider: String; let status: String; var message: String?; let windows: [Window]; var fetched_ms: Double? }
    /// The switches on the PC. One that is missing is off.
    struct Can: Decodable, Sendable { var allow, start, rules, unlock, terminal, stop: Bool? }
    struct Folder: Decodable, Sendable, Identifiable { let id: String; let name: String; let path: String }
    struct Start: Decodable, Sendable, Identifiable { let id: Int; let folder: String; let who: String; let state: String; var why: String?; var key: String? }
    let pc: PC
    let agents: [Agent]
    let usage: [Usage]
    /// These three are missing on an older PC.
    var can: Can?
    var folders: [Folder]?
    var starts: [Start]?
    // The rest is proposed in docs/plans/2026-12-30-iphone-messages.md, `sync` in docs/phone-messages.md. A page shows only when its part is there.
    var controls: Maybe<Controls>?
    var music: Maybe<Music>?
    var clips: Maybe<[Clip]>?
    var timer: Maybe<Clock>?
    var note: Maybe<Note>?
    var shelf: Maybe<[File]>?
    var health: Maybe<Health>?
    var today: Maybe<Today>?
    var phones: Maybe<[Phone]>?
    var push: Maybe<Push>?
    var sync: Maybe<Sync>?
}

struct Page: Decodable, Sendable {
    struct Row: Decodable, Sendable { let kind: String; let text: String; let output: String; let failed: Bool }
    let lines: [Row]
    var older: Int?
}

/// Any JSON, as text a person can read.
enum Raw: Decodable {
    case string(String), number(Double), bool(Bool), list([Raw]), object([String: Raw]), nothing

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .nothing }
        else if let it = try? value.decode(Bool.self) { self = .bool(it) }
        else if let it = try? value.decode(Double.self) { self = .number(it) }
        else if let it = try? value.decode(String.self) { self = .string(it) }
        else if let it = try? value.decode([Raw].self) { self = .list(it) }
        else { self = .object(try value.decode([String: Raw].self)) }
    }

    func text(_ deep: Int) -> String {
        switch self {
        case .string(let it): it
        case .number(let it): it.formatted(.number.grouping(.never))
        case .bool(let it): it ? "yes" : "no"
        case .nothing: ""
        case .list(let all): all.map { $0.text(deep + 1) }.joined(separator: "\n")
        case .object(let fields): fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.text(deep + 1))" }.joined(separator: deep == 0 ? "\n" : ", ")
        }
    }
}

/// A part that cannot be read is left out, so that it does not take the agents with it.
struct Maybe<T: Decodable & Sendable>: Decodable, Sendable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

struct Controls: Decodable, Sendable {
    struct Tile: Decodable, Sendable, Identifiable {
        /// `kind`: "toggle", "press", "level" or "info". The names are those of `CATALOG` on the PC.
        let id: String, name: String, kind: String
        var on: Bool?
        var value: Double?
        var detail: String?
    }
    struct Output: Decodable, Sendable, Identifiable { let id: String; let name: String; let on: Bool }
    let tiles: [Tile]
    var outputs: [Output]?
}
struct Music: Decodable, Sendable, Equatable {
    let title: String, artist: String, playing: Bool
    /// The position at the time `at_ms`.
    let pos_ms: Double, len_ms: Double, at_ms: Double
    /// Changes with the picture; empty without one.
    var art: String?
    func position(_ now: Date) -> Double { min(len_ms, max(0, pos_ms + (playing ? now.timeIntervalSince1970 * 1000 - at_ms : 0))) }
}
struct Clip: Decodable, Sendable, Identifiable, Equatable {
    /// `kind`: "text", "code", "color" or "image".
    let id: String, kind: String, text: String, at_ms: Double
    /// `text` is only the start.
    var more: Bool?
    var bytes: Double?
    var mine: Bool?
}
struct Clock: Decodable, Sendable, Equatable { var ends_ms: Double?; var minutes: Int? }
struct Note: Decodable, Sendable, Equatable { let text: String; let version: Int }
struct File: Decodable, Sendable, Identifiable { let id: String; let name: String; let bytes: Double; var picture: Bool? }
struct Health: Decodable, Sendable { let cpu: Double; let cpu_log: [Double]; let mem_used, mem_all, disk_free, disk_all: Double }
struct Today: Decodable, Sendable { let finished: Int }
struct Phone: Decodable, Sendable, Identifiable { let id: String; let name: String; var seen_ms: Double?; let this: Bool }
/// Whether the PC tells ntfy for this phone.
struct Push: Decodable, Sendable { let on: Bool }
struct Sync: Decodable, Sendable {
    struct Place: Decodable, Sendable { let name, state: String; var seen_ms: Double?; var this: Bool? }
    struct Join: Decodable, Sendable, Identifiable { let id, name, code: String }
    struct Version: Decodable, Sendable { let pc: String; let changed_ms: Double; let text: String }
    struct Clash: Decodable, Sendable, Identifiable { let id, name: String; let versions: [Version] }
    let state: String
    let changed_ms: Double
    let pcs: [Place]
    let rules, notes, projects, skills: Int
    let joins: [Join]
    let clashes: [Clash]
}
struct SyncFile: Decodable, Sendable, Identifiable { let id, name: String; var project: String?; let changed_ms: Double }
