#if DEBUG
import SwiftUI

// To look at one page from the PC, with the samples: the app is started over USB with "-show limits". Arguments last for that start only.
struct Preview: View {
    static let page = UserDefaults.standard.string(forKey: "show")
    @Environment(Hub.self) private var hub
    let page: String

    var body: some View {
        if let store = hub.store {
            NavigationStack { content(store) }.environment(store)
                .dynamicTypeSize(UserDefaults.standard.bool(forKey: "big") ? .accessibility2 : .large)
        }
    }

    @ViewBuilder private func content(_ store: Store) -> some View {
        let sync = store.shown?.sync?.value
        switch page {
        case "home": Home()
        case "agents": AgentsList()
        case "question": AgentPage(id: "claude:billing")
        case "allow": AgentPage(id: "claude:website")
        case "working": AgentPage(id: "claude:shop")
        case "chat": Chat(id: "claude:shop")
        case "limits": Limits()
        case "newtask": NewTask()
        case "controls": ControlsPage()
        case "music": MusicPage()
        case "today": TodayPage()
        case "daily": DailyPage()
        case "tools": ToolsPage()
        case "terminal": TerminalPage().task { try? await Task.sleep(for: .milliseconds(700)); await store.openTerminal() }
        case "unlock": UnlockPage()
        case "alerts": Alerts()
        case "notices": NoticeSettings()
        case "fast": FastPage()
        case "settings": Settings()
        case "pcset": PCSettings()
        case "lost": Lost()
        case "reach": Reach()
        case "pcs": PCs()
        case "pair": Pair()
        case "typecode": TypeCode {}
        case "ask": AskNotices()
        case "sync": SyncPage()
        case "clash": if let clash = sync?.clashes.first { ClashPage(clash: clash) }
        case "join": if let join = sync?.joins.first { JoinPage(join: join) }
        default: Text("No page \(page)")
        }
    }
}
#endif
