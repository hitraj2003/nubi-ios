import Foundation

// Addresses of the PC on the home network. They only help to find it; its key proves who it is.
enum Near {
    /// "192.168.1.20:54321". Only private IPv4 addresses, so that a code cannot send the phone anywhere else.
    static func valid(_ text: String) -> Bool {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let port = UInt16(parts[1]), port > 0 else { return false }
        return isPrivate(String(parts[0]))
    }

    static func isPrivate(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".", omittingEmptySubsequences: false), n = parts.compactMap { UInt8($0) }
        guard parts.count == 4, n.count == 4 else { return false }
        return n[0] == 10 || n[0] == 172 && 16...31 ~= n[1] || n[0] == 192 && n[1] == 168 || n[0] == 169 && n[1] == 254
    }

    /// The newest first, twelve at most, so that home and office both stay.
    static func joined(_ new: [String], _ old: [String]) -> [String] {
        var all: [String] = []
        for one in new.filter(valid) + old where !all.contains(one) { all.append(one) }
        return Array(all.prefix(12))
    }
}

/// How the phone reaches the PC now.
enum Way {
    case wifi, internet

    /// `address` as iroh gives it: "ip:port", or the web address of a relay. Nil where it cannot be told.
    init?(_ address: String) {
        if address.contains("://") { self = .internet; return }
        guard let end = address.lastIndex(of: ":") else { return nil }
        let ip = address[..<end]
        if ip.contains(".") && !ip.contains(":") { self = Near.isPrivate(String(ip)) ? .wifi : .internet; return }
        // A public IPv6 address can be in the same house.
        guard ip.lowercased().hasPrefix("[fe80") || ip.lowercased().hasPrefix("[fd") else { return nil }
        self = .wifi
    }
}

/// The text of the picture on the PC: "nubi:KEY OF THE PC:CODE", and from newer PCs ":ADDRESS,ADDRESS".
struct PairCode: Equatable {
    let pc: String
    let code: String
    let near: [String]
    init?(_ text: String) {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3, parts[0] == "nubi", parts[1].count == 64, parts[1].allSatisfy(\.isHexDigit), parts[2].count == 16 else { return nil }
        pc = parts[1]; code = parts[2]
        near = parts.count == 4 ? Near.joined(Array(parts[3].split(separator: ",").map(String.init).prefix(6)), []) : []
    }
}
