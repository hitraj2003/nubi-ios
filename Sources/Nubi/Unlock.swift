import SwiftUI

// Opens the locked PC. The PIN is either typed for this one time, or stored on the PC, locked with a key that only this phone has (`Vault`).
struct UnlockButton: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @State private var open = false
    @State private var held = false

    var body: some View {
        if store.can.unlock {
            Label("Hold to wake and unlock", systemImage: "faceid").font(.nubi(17, bold: true)).foregroundStyle(Ink.onAct).frame(maxWidth: .infinity, minHeight: 56)
                .background { Ink.act.overlay(alignment: .leading) { GeometryReader { box in Color.white.opacity(0.35).frame(width: held ? box.size.width : 0) } } }.clipShape(.capsule).contentShape(.capsule)
                .onLongPressGesture(minimumDuration: 0.6) { open = true } onPressingChanged: { now in withAnimation(now ? .linear(duration: 0.6) : .snappy) { held = now } }
                .sensoryFeedback(.impact, trigger: open) { $1 }
                .accessibilityElement().accessibilityLabel("Wake and unlock").accessibilityAddTraits(.isButton).accessibilityAction { open = true }
                .fullScreenCover(isPresented: $open) { UnlockPage().environment(store).environment(hub) }
        } else {
            Text("Unlocking is off. Turn it on at the PC: Connections, then Phone.").font(.nubi(15)).foregroundStyle(Ink.quiet).multilineTextAlignment(.center)
        }
    }
}

struct UnlockPage: View {
    private enum Step: Equatable { case asking, typing, working, done, failed(String) }
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.asking
    @State private var pin = ""
    @State private var remember = false

    var body: some View {
        Group {
            switch step {
            case .asking:
                Full(mood: .locked, title: "Look at your phone", text: "\(store.name) opens as soon as it knows it is you.") {
                    Button("Type the PIN instead") { step = .typing }.buttonStyle(Pill(plain: true)); cancel
                }
            case .typing: typing
            case .working: Full(mood: .thinking, title: "Turning the screen on", text: "This takes a few seconds.") { EmptyView() }
            case .done:
                Full(mood: .done, title: "\(store.name) is unlocked", text: "Its screen is on. Anyone beside it can use it now.") {
                    Button("Done") { dismiss() }.buttonStyle(Pill(main: true))
                    Button { Task { await store.lock(); dismiss() } } label: { Label("Lock again", systemImage: "lock.fill") }.buttonStyle(Pill(plain: true))
                }
            case .failed(let why):
                Full(mood: .error, title: "\(store.name) did not unlock", text: why, note: "Your agents still work, and you can answer them.") {
                    Button("Type the PIN") { step = .typing }.buttonStyle(Pill(main: true)); cancel
                }
            }
        }
        .foregroundStyle(Ink.text).background(Ink.page)
        .task { await begin() }
    }

    private var cancel: some View { Button("Cancel") { dismiss() }.buttonStyle(Pill(plain: true)) }

    private var typing: some View {
        ScrollView {
            VStack(spacing: 14) {
                MyPC(width: 190).padding(.top, 40)
                Text("PIN or password").font(.nubi(28, bold: true))
                Text("The one you use on \(store.name).").font(.nubi(17)).foregroundStyle(Ink.quiet)
                SecureField("", text: $pin, prompt: Text("PIN or password").foregroundStyle(Ink.quiet)).font(.nubi(19)).textContentType(.password).submitLabel(.go).onSubmit { send() }
                    .padding(.horizontal, 18).frame(minHeight: 56).background(Ink.row, in: .rect(cornerRadius: 18))
                if !hub.demo {
                    Toggle("Next time only Face ID", isOn: $remember).font(.nubi(17)).tint(Ink.ok)
                    Text(remember ? "The PC keeps it encrypted. Only this phone has the key." : "It is sent encrypted for this one time and stored nowhere.").font(.nubi(15)).foregroundStyle(Ink.quiet).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom) { VStack(spacing: 10) { Button("Unlock") { send() }.buttonStyle(Pill(main: true)).disabled(pin.isEmpty || store.silent != nil).opacity(pin.isEmpty || store.silent != nil ? 0.4 : 1); cancel }.padding(16) }
    }

    private func begin() async {
        guard !hub.demo, Vault.has(store.id) else { step = .typing; return }
        // Face ID is what gives out the key.
        guard let key = await Vault.open(store.id, why: "Unlock \(store.name)") else { if step == .asking { step = .typing }; return }
        guard step == .asking else { return }
        await unlock(["key": key.base64EncodedString()])
    }

    private func send() {
        guard !pin.isEmpty else { return }
        let typed = pin
        pin = ""
        Task {
            guard await unlock(["secret": typed]), remember, !hub.demo else { return }
            // Only after it was right.
            do {
                let key = try Vault.make(store.id)
                if await !store.act(["do": "enroll", "secret": typed, "key": key.base64EncodedString()]) { Vault.drop(store.id) }
            } catch { hub.problem = error.localizedDescription }
        }
    }

    @discardableResult private func unlock(_ with: [String: String]) async -> Bool {
        step = .working
        do { try await store.unlock(with); step = .done; return true } catch { step = .failed(error.localizedDescription); return false }
    }
}
