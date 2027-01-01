import BackgroundTasks
import SwiftUI
import UserNotifications

// Notifications without a server and without a paid account. The phone looks itself: for a moment after the app is left, and
// later whenever iOS lets it. Faster is ntfy (`FastPage`): there the PC sends a neutral sentence.
@MainActor
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notices()
    /// The name is also in Info.plist.
    nonisolated static let look = "app.nubi.phone.look"
    weak var hub: Hub?

    func begin(_ hub: Hub) {
        self.hub = hub
        UNUserNotificationCenter.current().delegate = self
        remindOfExpiry()
    }

    static func wants(_ kind: Event.Kind) -> Bool { UserDefaults.standard.object(forKey: "tell \(kind.rawValue)") as? Bool ?? true }

    static func allow() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false }

    /// `quiet`: the person sees it in the app.
    func take(_ shown: Shown, pc: String, quiet: Bool) {
        let events = Event.all(shown, pc: pc, now: .now), store = UserDefaults.standard
        let told = store.stringArray(forKey: "told") ?? [], new = events.filter { !told.contains($0.id) }
        guard !new.isEmpty else { return }
        store.set(Array((told + new.map(\.id)).suffix(400)), forKey: "told")
        guard !quiet else { return }
        for event in new where Self.wants(event.kind) {
            let note = UNMutableNotificationContent()
            note.title = event.title; note.body = event.text; note.sound = .default
            if event.kind == .needs { note.interruptionLevel = .active }
            note.userInfo = ["pc": pc, "agent": event.agent ?? ""]
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: event.id, content: note, trigger: nil))
        }
    }

    /// Asks iOS to wake the app. When, it decides itself; not before 15 minutes.
    nonisolated static func plan() {
        let request = BGAppRefreshTaskRequest(identifier: look)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    // The timer of a PC, when it was started here. When it rings and since when is kept, to see that it was stopped on the PC.
    static func ring(_ pc: String, minutes: Int, name: String) async {
        let center = UNUserNotificationCenter.current(), kept = UserDefaults.standard, time = Double(minutes) * 60
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let note = UNMutableNotificationContent()
        note.title = "Time is up"; note.body = "\(minutes) minutes on \(name)"; note.sound = .default
        kept.set(Date.now, forKey: "ring set \(pc)"); kept.set(Date.now + time, forKey: "ring \(pc)")
        try? await center.add(UNNotificationRequest(identifier: "timer \(pc)", content: note, trigger: UNTimeIntervalNotificationTrigger(timeInterval: time, repeats: false)))
    }

    static func ringNot(_ pc: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["timer \(pc)"])
        UserDefaults.standard.removeObject(forKey: "ring \(pc)"); UserDefaults.standard.removeObject(forKey: "ring set \(pc)")
    }

    static func follow(_ pc: String, runs: Bool) {
        let kept = UserDefaults.standard
        guard let at = kept.object(forKey: "ring \(pc)") as? Date, let set = kept.object(forKey: "ring set \(pc)") as? Date else { return }
        if stopped(runs, at: at, set: set, now: .now) { ringNot(pc) }
    }

    /// Not just after the start, when the PC can still send how it was before. And not at the end: the PC is through a moment earlier than the phone.
    nonisolated static func stopped(_ runs: Bool, at: Date, set: Date, now: Date) -> Bool { !runs && at.timeIntervalSince(now) > 5 && now.timeIntervalSince(set) > 5 }

    private func remindOfExpiry() {
        guard let end = Expiry.app else { return }
        let center = UNUserNotificationCenter.current(), left = end.addingTimeInterval(-86400).timeIntervalSinceNow
        center.removePendingNotificationRequests(withIdentifiers: ["expiry"])
        guard left > 0 else { return }
        let note = UNMutableNotificationContent()
        note.title = "Nubi stops opening tomorrow"; note.body = "Put it on this iPhone again from the PC. Your PCs stay connected."; note.sound = .default
        center.add(UNNotificationRequest(identifier: "expiry", content: note, trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let pc = info["pc"] as? String, let agent = info["agent"] as? String else { return }
        await MainActor.run { Notices.shared.hub?.open(pc, agent) }
    }

    // A timer also rings while the app is open.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}

/// Asked once, after the first PC.
struct AskNotices: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Full(mood: .needsYou, title: "Should Nubi tell you?", text: "When an agent needs you or is finished. The lock screen names the agent, never the command.") {
            Button("Tell me") { Task { _ = await Notices.allow(); dismiss() } }.buttonStyle(Pill(main: true))
            Button("Not now") { dismiss() }.buttonStyle(Pill(plain: true))
        }
        .background(Ink.page).foregroundStyle(Ink.text).interactiveDismissDisabled()
    }
}

struct NoticeSettings: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @AppStorage("tell needs") private var needs = true
    @AppStorage("tell done") private var done = true
    @AppStorage("tell limit") private var limit = true
    @AppStorage("tell battery") private var battery = true
    @State private var allowed: UNAuthorizationStatus?
    @State private var refresh = UIBackgroundRefreshStatus.available

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                if allowed == .notDetermined { Button("Allow notifications") { Task { _ = await Notices.allow(); await read() } }.buttonStyle(Pill(main: true)).padding(.top, 12) }
                if allowed == .denied { off("Notifications are off for Nubi.") }
                if refresh != .available { off("Background App Refresh is off, so Nubi cannot look while it is closed.") }
                Heading("Tell me when")
                line("An agent needs me", $needs); line("An agent is finished", $done); line("A limit is almost reached", $limit); line("The PC battery is low", $battery)
                Heading("While Nubi is closed")
                Text("Nubi looks by itself from time to time. iOS decides when: often late, and not at all after you swipe the app away. An agent waits 95 seconds for an OK, so for that use the faster way.").font(.nubi(15)).foregroundStyle(Ink.quiet).padding(.horizontal, 8)
                NavigationLink { FastPage() } label: { Row(icon: "bolt", title: "Faster, with the free app ntfy", detail: store.shown?.push?.value?.on == true ? "On for \(store.name)" : "Off", goes: true) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                Heading("On the lock screen")
                Text("You see which agent it is, never the command or the question.").font(.nubi(17)).padding(.horizontal, 8)
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
        }
        .task(id: phase) { await read() }.pageLook("Notifications")
    }

    private func read() async {
        allowed = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        refresh = UIApplication.shared.backgroundRefreshStatus
    }

    private func off(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.nubi(17)).foregroundStyle(Ink.warn)
            Button("Open the settings of iOS") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(Pill())
        }
        .padding(.top, 12)
    }

    private func line(_ text: String, _ on: Binding<Bool>) -> some View { Toggle(text, isOn: on).font(.nubi(17, bold: true)).tint(Ink.ok).padding(.horizontal, 8).frame(minHeight: 52) }
}

/// Through ntfy.sh, a free service with an app of its own. It gets a neutral sentence and a name nobody can guess, nothing else.
struct FastPage: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var busy = false
    private var push: Push? { store.shown?.push?.value }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your PC tells ntfy, and ntfy rings on this iPhone. It is free and needs no account.").font(.nubi(17))
                Text("ntfy only learns that something happened: \u{201C}An agent needs you\u{201D}. No names, no commands.").font(.nubi(15)).foregroundStyle(Ink.quiet)
                Heading("1. Get the app")
                Button { open("https://apps.apple.com/app/id1625396347") } label: { Label("ntfy in the App Store", systemImage: "arrow.down.app") }.buttonStyle(Pill())
                Heading("2. Add this topic there")
                Text(hub.topic).font(.code(15)).textSelection(.enabled).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Ink.row, in: .rect(cornerRadius: 16))
                Button { UIPasteboard.general.string = hub.topic; hub.said = "Copied" } label: { Label("Copy", systemImage: "doc.on.doc") }.buttonStyle(Pill())
                Text("Do not show it to anyone: who knows it can read the messages and send some.").font(.nubi(15)).foregroundStyle(Ink.quiet)
                Heading("3. Try it")
                Button(busy ? "Sending" : "Send a test") { test() }.buttonStyle(Pill()).disabled(busy)
                Heading("4. Turn it on")
                if let push {
                    Button(push.on ? "Turn off for \(store.name)" : "Turn on for \(store.name)") {
                        let kinds = Event.Kind.allCases.filter(Notices.wants).map(\.rawValue)
                        Task { await store.act(push.on ? ["do": "push"] : ["do": "push", "topic": hub.topic, "kinds": kinds]) }
                    }
                    .buttonStyle(Pill(main: !push.on)).needsPC(store)
                } else { Text(store.silent ?? "Nubi on \(store.name) cannot do this yet. It needs a newer version.").font(.nubi(17)).foregroundStyle(Ink.warn) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .pageLook("Faster notifications")
    }

    private func open(_ text: String) { if let url = URL(string: text) { openURL(url) } }

    private func test() {
        busy = true
        Task {
            defer { busy = false }
            var request = URLRequest(url: URL(string: "https://ntfy.sh/\(hub.topic)")!)
            request.httpMethod = "POST"; request.httpBody = Data("This is the test from Nubi.".utf8)
            request.setValue("nubi://agents", forHTTPHeaderField: "Click")
            let answer = try? await URLSession.shared.data(for: request).1 as? HTTPURLResponse
            if answer?.statusCode == 200 { hub.said = "Sent. It should ring now." } else { hub.problem = "ntfy did not take the message. Is this phone online?" }
        }
    }
}
