import CryptoKit
import Foundation
import IrohLib
import Security

// The encrypted connection to Nubi on the PC. The messages are described in crates/nubi-phone/src/lib.rs.

struct Refused: Error, LocalizedError {
    let why: String
    var errorDescription: String? { why }
}

/// One PC this phone belongs to.
struct Saved: Codable, Identifiable {
    /// Its key.
    let id: String
    var near: [String] = []
    var name = "Your PC"
    var arc = 0
    /// A laptop has a battery.
    var laptop = false
    /// When it was last heard.
    var seen: Date?
    /// Which of the pages it can fill, so that the tabs are there before it answers.
    var parts: [String] = []
    /// The tiles in the order of the person; nil: as the PC sends them.
    var tiles: [String]?
    var hidden: [String] = []
    /// The last day it told, for the summary while the PC cannot be reached.
    var day: Day?
}

/// What was done on one day, as the PC told it.
struct Day: Codable, Sendable, Equatable {
    struct Line: Codable, Sendable, Identifiable, Equatable { let id, text: String }
    var lines: [Line] = []
    var formats: [String] = []
    /// When it was read, and how much the agents had finished then.
    var read = Date.distantPast
    var finished = 0

    /// A list without Claude or Codex. It is made on the phone.
    func list(without left: Set<String>) -> String { lines.filter { !left.contains($0.id) }.map { "- \($0.text)" }.joined(separator: "\n") }
    /// Whether to ask the PC again: something was finished since, or it is another day. At most every two minutes.
    func isOld(finished now: Int, at time: Date) -> Bool { (now != finished || !Calendar.current.isDate(read, inSameDayAs: time)) && time.timeIntervalSince(read) > 120 }
}

/// What the phone keeps, in its keychain, on this phone only: its own key and its PCs.
struct Keep: Codable {
    var secret: Data
    var pcs: [Saved]?
    var topic: String?
    /// From the first version, which knew one PC.
    var pc: String?
    var near: [String]?

    private static var place: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "app.nubi.phone", kSecAttrAccount: "pc"] }

    static func load() -> Keep {
        var found: CFTypeRef?
        let query = place.merging([kSecReturnData: true]) { $1 }
        if SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data, var keep = try? JSONDecoder().decode(Keep.self, from: data) {
            if keep.pcs == nil {
                let old = UserDefaults.standard
                keep.pcs = keep.pc.map { [Saved(id: $0, near: keep.near ?? [], name: old.string(forKey: "pc") ?? "Your PC", arc: min(max(old.integer(forKey: "arc"), 0), arcs.count - 1), laptop: old.bool(forKey: "laptop"), seen: old.object(forKey: "seen") as? Date)] } ?? []
                keep.pc = nil; keep.near = nil
            }
            return keep
        }
        return Keep(secret: SecretKey.generate().toBytes(), pcs: [])
    }

    func save() throws {
        let data = try JSONEncoder().encode(self)
        let new: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        // Changed in place: were it deleted first, a failure would lose the key of this phone.
        var result = SecItemUpdate(Self.place as CFDictionary, new as CFDictionary)
        if result == errSecItemNotFound { result = SecItemAdd(Self.place.merging(new) { $1 } as CFDictionary, nil) }
        guard result == errSecSuccess else { throw Refused(why: "The phone could not store the connection") }
    }
}

/// What comes from the PC without being asked.
enum News: Sendable { case view(Shown), near([String]), way(Way?), term(String) }

/// An open line to a PC, or to the samples.
protocol Lead: AnyObject, Sendable {
    /// Reads until the line ends.
    func listen(_ show: @escaping @MainActor @Sendable (News) -> Void) async throws
    @discardableResult func ask(_ message: Data) async throws -> Data
    func close() async
}

/// The phone's end of all lines. One for all PCs: two with the same key would take each other's messages.
actor Radio {
    static let shared = Radio()
    private var open: Task<Endpoint, Error>?

    func endpoint(_ secret: Data) async throws -> Endpoint {
        if let open { return try await open.value }
        let new = Task { try await Endpoint.bind(options: EndpointOptions(preset: presetN0(), secretKey: secret)) }
        open = new
        do { return try await new.value } catch { if open == new { open = nil }; throw error }
    }

    func close() async {
        guard let old = open else { return }
        open = nil
        try? await (try? old.value)?.close()
    }
}

/// One open line. It ends when the PC goes away; `Store` then opens a new one.
actor Wire: Lead {
    private let connection: Connection
    private let stream: BiStream
    private var last = 0
    private var waiting: [Int: CheckedContinuation<Data, Error>] = [:]
    private var over = false
    private var ways: WatchHandle?

    private init(_ connection: Connection, _ stream: BiStream) { self.connection = connection; self.stream = stream }

    static func open(_ secret: Data, to pc: String, near: [String], first: [String: String]) async throws -> Wire {
        // `hello` is a number, the rest are words.
        let hello = try JSONSerialization.data(withJSONObject: first.isEmpty ? ["hello": 1] as [String: Any] : first)
        // iroh tries these and looks on the internet at the same moment.
        let address = EndpointAddr(id: try EndpointId.fromString(s: pc), relayUrl: nil, addresses: near)
        let connection = try await Radio.shared.endpoint(secret).connect(addr: address, alpn: Data("nubi/phone/1".utf8))
        do {
            let line = Wire(connection, try await connection.openBi())
            try await line.write(hello)
            let answer = try JSONDecoder().decode(Answer.self, from: try await line.read())
            if let why = answer.error { throw Refused(why: why) }
            await line.found(answer.pc, answer.near)
            return line
        } catch {
            try? connection.close(errorCode: 0, reason: Data())
            throw error
        }
    }

    /// With a typed code: who the PC really is, and its addresses.
    private(set) var pc: String?
    private(set) var near: [String] = []
    private func found(_ pc: String?, _ near: [String]?) { self.pc = pc; self.near = near ?? [] }

    /// Where the PC waits while the code works: a key both sides make from the code. Only who has the code can be there.
    static func place(_ code: String) throws -> String {
        let secret = Data(SHA256.hash(data: Data("nubi/code/1:\(code)".utf8)))
        return try SecretKey.fromBytes(bytes: secret).public().toBytes().map { String(format: "%02x", $0) }.joined()
    }

    private struct Answer: Decodable { var pc: String?; var id: Int?; var error: String?; var view: Shown?; var near: [String]?; var term: Said? }
    private struct Said: Decodable { let text: String }

    /// Tells which way iroh uses, also when it changes.
    private final class Ways: PathChangeCallback {
        let tell: @Sendable (Way?) async -> Void
        init(_ tell: @escaping @Sendable (Way?) async -> Void) { self.tell = tell }
        func onChange(paths: [PathSnapshot]) async throws { await tell(Self.way(paths)) }
        static func way(_ paths: [PathSnapshot]) -> Way? { paths.first(where: \.isSelected).flatMap { Way($0.remoteAddr) } }
    }

    /// Reads until the line ends.
    func listen(_ show: @escaping @MainActor @Sendable (News) -> Void) async throws {
        ways = connection.watchPaths(callback: Ways { await show(.way($0)) })
        await show(.way(Ways.way(connection.paths())))
        do {
            while true {
                let data = try await read()
                let answer = try JSONDecoder().decode(Answer.self, from: data)
                if let view = answer.view { await show(.view(view)) }
                if let near = answer.near { await show(.near(near)) }
                if let term = answer.term { await show(.term(term.text)) }
                guard let id = answer.id, let waiter = waiting.removeValue(forKey: id) else { continue }
                if let why = answer.error { waiter.resume(throwing: Refused(why: why)) } else { waiter.resume(returning: data) }
            }
        } catch {
            await close()
            throw error
        }
    }

    @discardableResult
    func ask(_ message: Data) async throws -> Data {
        guard !over else { throw Refused(why: "Not connected to the PC") }
        last += 1
        let id = last
        // `message` is an object: the number goes in front.
        let whole = Data("{\"id\":\(id),".utf8) + message.dropFirst()
        return try await withCheckedThrowingContinuation { waiter in
            waiting[id] = waiter
            Task {
                do { try await write(whole) } catch { waiting.removeValue(forKey: id)?.resume(throwing: error) }
            }
        }
    }

    func close() async {
        guard !over else { return }
        over = true
        for waiter in waiting.values { waiter.resume(throwing: Refused(why: "The connection to the PC was lost")) }
        waiting = [:]
        await ways?.stop()
        try? connection.close(errorCode: 0, reason: Data())
    }

    // One buffer per message, so that two of them never mix.
    private func write(_ data: Data) async throws {
        let size = withUnsafeBytes(of: UInt32(data.count).bigEndian) { Data($0) }
        try await stream.send().writeAll(buf: size + data)
    }

    private func read() async throws -> Data {
        let size = try await stream.recv().readExact(size: 4).reduce(0) { $0 << 8 | UInt32($1) }
        guard size < 64 << 20 else { throw Refused(why: "The PC sent too much") }
        return try await stream.recv().readExact(size: size)
    }
}
