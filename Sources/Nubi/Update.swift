import SwiftUI

/// A newer version on GitHub. iOS lets no app outside the App Store renew itself, so its page opens.
struct Release: Decodable, Equatable {
    let tag_name: String
    let html_url: String

    var version: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name }
    /// Only from Nubi's own place.
    var link: URL? { html_url.hasPrefix("https://github.com/hitraj2003/nubi-ios/") ? URL(string: html_url) : nil }

    static var own: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    static func isNewer(_ version: String, than old: String) -> Bool {
        func numbers(_ text: String) -> [Int]? { let all = text.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }; return all.contains(nil) ? nil : all.compactMap { $0 } }
        guard let new = numbers(version), let old = numbers(old) else { return false }
        for n in 0..<max(new.count, old.count) {
            let (a, b) = (n < new.count ? new[n] : 0, n < old.count ? old[n] : 0)
            if a != b { return a > b }
        }
        return false
    }

    /// Nil when nothing was published yet.
    private static func latest() async throws -> Release? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/hitraj2003/nubi-ios/releases/latest")!, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, answer) = try await URLSession.shared.data(for: request)
        switch (answer as? HTTPURLResponse)?.statusCode {
        case 200: return try JSONDecoder().decode(Release.self, from: data)
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }

    /// Looks now. False when GitHub did not answer.
    @MainActor static func look(_ hub: Hub) async -> Bool {
        let found: Release?
        do { found = try await latest() } catch { return false }
        UserDefaults.standard.set(Date.now, forKey: "update looked")
        hub.update = found.flatMap { $0.link != nil && isNewer($0.version, than: own) ? $0 : nil }
        return true
    }

    /// Once a day while the app is open, when the person did not turn it off.
    @MainActor static func lookSometimes(_ hub: Hub) async {
        let kept = UserDefaults.standard
        guard !hub.demo, hub.update == nil, kept.object(forKey: "update look") as? Bool ?? true else { return }
        if let last = kept.object(forKey: "update looked") as? Date, (0..<86_400).contains(Date.now.timeIntervalSince(last)) { return }
        _ = await look(hub)
    }
}

/// Only when there is a newer version.
struct UpdateRow: View {
    @Environment(Hub.self) private var hub
    @Environment(\.openURL) private var openURL
    var body: some View {
        if let new = hub.update, let link = new.link, !hub.demo {
            Button { openURL(link) } label: { Row(icon: "arrow.down.circle", title: "Nubi \(new.version) is ready", detail: "Its page says how to install it", goes: true) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
        }
    }
}

/// In the settings.
struct Updates: View {
    @Environment(Hub.self) private var hub
    @AppStorage("update look") private var daily = true
    @State private var looking = false
    @State private var said = ""
    var body: some View {
        if hub.update != nil && !hub.demo { UpdateRow() } else {
            Button {
                looking = true
                Task {
                    said = await Release.look(hub) ? "Version \(Release.own) is the newest" : "GitHub did not answer. Is this phone online?"
                    looking = false
                }
            } label: { Row(icon: "arrow.triangle.2.circlepath", title: looking ? "Looking for an update" : "Look for an update", detail: said.isEmpty ? "This is version \(Release.own)" : said) }
                .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16)).disabled(looking)
        }
        Toggle(isOn: $daily) { HStack(spacing: 14) { Image(systemName: "calendar").frame(width: 24).accessibilityHidden(true); VStack(alignment: .leading, spacing: 1) { Text("Look by itself").font(.nubi(17, bold: true)); Text("Once a day, on GitHub").font(.nubi(15)).foregroundStyle(Ink.quiet) } } }.tint(Ink.ok).padding(8)
    }
}
