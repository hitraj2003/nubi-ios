import SwiftUI
import VisionKit

// The first screen, until the app belongs to a PC.
struct Pair: View {
    @Environment(Hub.self) private var hub
    @Environment(\.dismiss) private var dismiss
    /// Beside the PCs that are there already.
    var another = false
    @State private var scanning = false
    @State private var busy = false
    @State private var problem: String?
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Picture(mood: busy ? .thinking : problem == nil ? .idle : .error, width: 250, kind: .laptop).padding(.top, 24)
                Text(busy ? "Connecting" : another ? "Connect another PC" : "Connect your PC").font(.nubi(30, bold: true)).tracking(-0.7)
                Text(problem ?? "On the PC, open Nubi's settings, then Connections. Turn on Phone and press Add a phone.")
                    .font(.nubi(17)).foregroundStyle(problem == nil ? Ink.quiet : Ink.warn).frame(maxWidth: 320).multilineTextAlignment(.center)
                Button { scanning = true } label: { Label("Scan the code", systemImage: "qrcode.viewfinder") }.buttonStyle(Pill(main: true)).disabled(busy).padding(.top, 20)
                HStack(spacing: 8) {
                    TextField("", text: $text, prompt: Text("Or paste it here").foregroundStyle(Ink.quiet)).font(.nubi(17)).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .submitLabel(.go).onSubmit { use(text) }
                    if !text.isEmpty { Button("Connect") { use(text) }.font(.nubi(17, bold: true)).frame(minHeight: 44).disabled(busy) }
                }
                .padding(.horizontal, 18).frame(minHeight: 52).background(Ink.row, in: .rect(cornerRadius: 26))
                NavigationLink { TypeCode { if another { dismiss() } } } label: { Text("Type the code instead") }.buttonStyle(Pill(plain: true)).disabled(busy)
                if !another { Button("Look around with samples") { hub.showDemo() }.buttonStyle(Pill(plain: true)) }
            }
            .padding(.horizontal, 20).padding(.bottom, 28)
        }
        .background(Ink.page).foregroundStyle(Ink.text).navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $scanning) {
            Scanner { found in scanning = false; use(found) }.ignoresSafeArea()
                .overlay(alignment: .bottom) { Button("Cancel") { scanning = false }.buttonStyle(Pill()).padding(20) }
        }
    }

    private func use(_ text: String) {
        guard !busy else { return }
        guard let code = PairCode(text) else { problem = "This is not a code from Nubi."; return }
        busy = true; problem = nil
        Task {
            do { try await hub.pair(code); if another { dismiss() } } catch let error as Refused { problem = error.why + "." } catch { problem = "The PC does not answer. Is Nubi open there, and is this phone online?" }
            busy = false
        }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let camera = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ camera: DataScannerViewController, context: Context) { try? camera.startScanning() }
    static func dismantleUIViewController(_ camera: DataScannerViewController, coordinator: Reader) { camera.stopScanning() }
    func makeCoordinator() -> Reader { Reader(found) }

    @MainActor final class Reader: NSObject, DataScannerViewControllerDelegate {
        private var found: ((String) -> Void)?
        init(_ found: @escaping (String) -> Void) { self.found = found }
        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in items {
                // Other codes in view are passed over.
                guard let text = code.payloadStringValue, PairCode(text) != nil else { continue }
                found?(text); found = nil
                return
            }
        }
    }
}

/// The code by hand, for when the camera cannot be used.
struct TypeCode: View {
    @Environment(Hub.self) private var hub
    @Environment(\.dismiss) private var dismiss
    let done: () -> Void
    @State private var text = ""
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var typing: Bool

    var body: some View {
        let code = Typed.clean(text)
        ScrollView {
            VStack(spacing: 16) {
                Text("It is under the picture on the PC. It works once, for 2 minutes.").font(.nubi(17)).foregroundStyle(Ink.quiet)
                TextField("", text: $text, prompt: Text("ABCD EFGH JKLM NPQR").foregroundStyle(Ink.quiet)).font(.code(22)).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().focused($typing).submitLabel(.go).onSubmit { connect(code) }
                    .padding(.horizontal, 12).frame(minHeight: 64).background(Ink.row, in: .rect(cornerRadius: 18)).accessibilityLabel("Code from the PC")
                    .onChange(of: text) { let nice = Typed.grouped(Typed.clean(text)); if nice != text { text = nice } }
                Text(problem ?? "\(code.count) of \(Typed.length)").font(.nubi(15)).foregroundStyle(problem == nil ? Ink.quiet : Ink.warn)
                Button(busy ? "Connecting" : "Connect") { connect(code) }.buttonStyle(Pill(main: true)).disabled(busy || code.count < Typed.length).opacity(code.count < Typed.length ? 0.4 : 1)
            }
            .multilineTextAlignment(.center).padding(24)
        }
        .onAppear { typing = true }.pageLook("Type the code")
    }

    private func connect(_ code: String) {
        guard code.count == Typed.length, !busy else { return }
        busy = true; problem = nil
        Task {
            do { try await hub.pair(typed: code); dismiss(); done() }
            catch let error as Refused { problem = error.why + "." }
            catch { problem = "No PC answers to this code. Is it still shown there, and are both online? An older Nubi cannot do this: scan the picture instead." }
            busy = false
        }
    }
}
