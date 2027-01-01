import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct ToolsPage: View {
    /// The names are the parts of `Saved.parts`.
    enum Tool: String, CaseIterable { case clips, terminal, timer, note, shelf, health
        var name: String { switch self { case .clips: "Clipboard"; case .terminal: "Terminal"; case .timer: "Timer"; case .note: "Note"; case .shelf: "Shelf"; case .health: "PC health" } }
        var detail: String { switch self { case .clips: "Copied on the PC. Tap to copy it here."; case .shelf: "Files you keep at hand on the PC"; case .health: "Right now"; default: "" } }
    }
    @Environment(Store.self) private var store
    // The one used last opens first.
    @AppStorage("tool") private var last = "clips"

    var body: some View {
        let there = Tool.allCases.filter { store.has($0.rawValue) }
        let tool = there.first { $0.rawValue == last } ?? there.first ?? .clips
        ScrollView {
            VStack(spacing: 0) {
                Head(title: tool.name, detail: tool.detail) {}
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(there, id: \.self) { one in
                            Button(one.name) { last = one.rawValue }.font(.nubi(17, bold: one == tool)).padding(.horizontal, 16).frame(minHeight: 44).background(one == tool ? Ink.tile : .clear, in: .capsule).buttonStyle(.plain).accessibilityAddTraits(one == tool ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 14)
                Group {
                    switch tool {
                    case .clips: Clips()
                    case .terminal: TerminalCard()
                    case .timer: TimerTool()
                    case .note: NoteTool()
                    case .shelf: Shelf()
                    case .health: HealthTool()
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 28)
            }
        }
        .scrollDismissesKeyboard(.interactively).background(Ink.page).foregroundStyle(Ink.text).toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: Clipboard

private struct Clips: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @State private var photo: PhotosPickerItem?
    @State private var busy = false

    var body: some View {
        let clips = store.shown?.clips?.value ?? []
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                // The button of iOS: with it the phone does not ask each time.
                PasteButton(payloadType: String.self) { texts in Task { @MainActor in if let text = texts.first { await send(Data(text.utf8), "text") } } }.buttonBorderShape(.capsule).tint(Ink.text)
                PhotosPicker(selection: $photo, matching: .images) { Label("Photo to PC", systemImage: "photo").font(.nubi(17, bold: true)).frame(maxWidth: .infinity, minHeight: 48).background(Ink.tile, in: .capsule) }.buttonStyle(.plain)
            }
            .disabled(busy)
            if busy { ProgressView() }
            ForEach(clips) { clip in Button { copy(clip) } label: { row(clip) }.buttonStyle(Card(fill: Ink.row, press: Ink.press, radius: 20)).accessibilityHint("Copies it to this phone") }
            if clips.isEmpty { Text("Nothing copied yet. What you copy on \(store.name) shows up here.").font(.nubi(17)).foregroundStyle(Ink.quiet).multilineTextAlignment(.center).padding(.vertical, 56) }
            Text("What is marked as private on the PC, such as passwords, stays there.").font(.nubi(15)).foregroundStyle(Ink.quiet).multilineTextAlignment(.center)
        }
        .needsPC(store)
        .onChange(of: photo) { _, now in
            guard let now else { return }
            photo = nil; busy = true
            Task {
                if let data = try? await now.loadTransferable(type: Data.self), let image = UIImage(data: data)?.jpegData(compressionQuality: 0.9) { await send(image, "image") } else { hub.problem = "This photo could not be read" }
                busy = false
            }
        }
    }

    private func send(_ data: Data, _ kind: String) async { if await store.put("clip", data, name: "", kind: kind) { hub.said = "Now on \(store.name)" } }

    private func row(_ clip: Clip) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text([clip.mine == true ? "From this phone" : nil, clockTime(clip.at_ms), clip.kind == "image" ? clip.bytes.map(size) : nil].compactMap { $0 }.joined(separator: ", ")).font(.nubi(13)).foregroundStyle(Ink.quiet)
            switch clip.kind {
            case "image":
                if let image = store.pictures["clip \(clip.id)"] { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180).clipShape(.rect(cornerRadius: 12)) } else { Label("Image", systemImage: "photo").font(.nubi(17)).task { await store.picture("clip", clip.id) } }
            case "color":
                HStack { if let hex = UInt32(clip.text.trimmingCharacters(in: ["#"]), radix: 16) { RoundedRectangle(cornerRadius: 8).fill(RGB(hex).color).frame(width: 28, height: 28) }; Text(clip.text.uppercased()).font(.code(15)) }
            default: Text(clip.text).font(clip.kind == "code" ? .code(15) : .nubi(17)).lineLimit(6).multilineTextAlignment(.leading)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }

    private func copy(_ clip: Clip) {
        Task {
            if clip.kind == "image" {
                busy = true; defer { busy = false }
                guard let data = await store.get("clip", clip.id), let image = UIImage(data: data) else { return }
                UIPasteboard.general.image = image
            } else if clip.more == true {
                guard let data = await store.get("clip", clip.id) else { return }
                UIPasteboard.general.string = String(decoding: data, as: UTF8.self)
            } else { UIPasteboard.general.string = clip.text }
            hub.said = "Copied to this phone"
        }
    }
}

// MARK: Timer

private struct TimerTool: View {
    @Environment(Store.self) private var store
    @State private var minutes = 25.0
    private var ends: Date? { store.shown?.timer?.value?.ends_ms.map { Date(timeIntervalSince1970: $0 / 1000) }.flatMap { $0 > .now ? $0 : nil } }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { line in
            let left = max(0, ends?.timeIntervalSince(line.date) ?? minutes * 60), end = ends ?? line.date.addingTimeInterval(minutes * 60)
            VStack(spacing: 20) {
                ZStack {
                    Circle().stroke(Ink.track, lineWidth: 18)
                    Circle().trim(from: 0, to: min(1, left / 3600)).stroke(Ink.warn, style: StrokeStyle(lineWidth: 18, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: 2) {
                        Text(Duration.seconds(Int(left)).formatted(left >= 3600 ? .time(pattern: .hourMinuteSecond) : .time(pattern: .minuteSecond))).font(.nubi(54, bold: true)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                        Text("\(ends == nil ? "Would end" : "Ends") \(end.formatted(date: .omitted, time: .shortened))").font(.nubi(17)).foregroundStyle(Ink.quiet)
                    }
                    .padding(36)
                }
                .frame(maxWidth: 260).aspectRatio(1, contentMode: .fit).padding(9)
                if ends == nil {
                    Slider(value: $minutes, in: 1...60, step: 1) { Text("Minutes") }.tint(Ink.warn)
                    HStack(spacing: 8) { ForEach([5, 15, 25, 45], id: \.self) { n in Button("\(n)") { minutes = Double(n) }.font(.nubi(17, bold: true)).frame(maxWidth: .infinity, minHeight: 48).background(Ink.tile, in: .capsule).buttonStyle(.plain).accessibilityLabel("\(n) minutes") } }
                }
                Button(ends == nil ? "Start" : "Stop") { ends == nil ? start() : stop() }.buttonStyle(Pill(main: true))
                Text("Rings on the PC, and on this phone when it was started here.").font(.nubi(15)).foregroundStyle(Ink.quiet).multilineTextAlignment(.center)
            }
        }
        .needsPC(store)
    }

    private func start() {
        let minutes = Int(minutes), pc = store.id, name = store.name
        Task {
            guard await store.act(["do": "timer", "minutes": minutes]) else { return }
            await Notices.ring(pc, minutes: minutes, name: name)
        }
    }

    private func stop() {
        Task { if await store.act(["do": "timer"]) { Notices.ringNot(store.id) } }
    }
}

// MARK: Note

private struct NoteTool: View {
    @Environment(Store.self) private var store
    @State private var text = ""
    /// The version the text here comes from.
    @State private var base: Note?
    @FocusState private var writing: Bool

    var body: some View {
        let note = store.shown?.note?.value
        VStack(spacing: 12) {
            TextField("", text: $text, prompt: Text("Write something").foregroundStyle(Ink.quiet), axis: .vertical).font(.nubi(19)).lineLimit(12...60).focused($writing)
                .padding(20).background(Ink.row, in: .rect(cornerRadius: 24))
            if let base, let note, note.version != base.version, text != base.text, text != note.text {
                Text("The note was changed on the PC meanwhile.").font(.nubi(15)).foregroundStyle(Ink.warn)
                Button("Keep what is here") { self.base = note; save() }.buttonStyle(Pill())
                Button("Take the one from the PC") { take(note) }.buttonStyle(Pill(plain: true))
            } else { Text("The same note as in the notch on \(store.name).").font(.nubi(15)).foregroundStyle(Ink.quiet) }
            if writing { Button("Done") { writing = false }.buttonStyle(Pill()) }
        }
        .needsPC(store)
        .onChange(of: note, initial: true) { _, now in if let now, base == nil || text == base?.text || text == now.text { take(now) } }
        // A moment after the last letter.
        .task(id: text) { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { save() } }
        .onChange(of: writing) { if !writing { save() } }
        .onDisappear { save() }
    }

    private func take(_ note: Note) { base = note; text = note.text }
    private func save() {
        guard let base, text != base.text, store.silent == nil, store.shown?.note?.value?.version == base.version else { return }
        // Refused when it changed on the PC at the same time; then the two buttons show.
        let text = text
        Task { let _: Bool? = await store.fetch(["do": "note", "text": text, "version": base.version], quiet: true) }
    }
}

// MARK: Shelf

private struct Shelf: View {
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @State private var choosing = false
    @State private var busy = ""
    @State private var ready: Ready?
    private struct Ready: Identifiable { let id = UUID(); let url: URL }

    var body: some View {
        let files = store.shown?.shelf?.value ?? []
        VStack(spacing: 10) {
            ForEach(files) { file in
                Button { fetch(file) } label: {
                    HStack(spacing: 14) {
                        Group { if let image = store.pictures["shelf \(file.id)"] { Image(uiImage: image).resizable().scaledToFill() } else { Image(systemName: "doc").font(.title3) } }.frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 10)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) { Text(file.name).font(.nubi(17, bold: true)).lineLimit(1); Text(size(file.bytes)).font(.nubi(15)).foregroundStyle(Ink.quiet) }
                        Spacer(minLength: 0)
                        if busy == file.id { ProgressView() } else { Image(systemName: "square.and.arrow.down").foregroundStyle(Ink.quiet) }
                    }
                    .padding(12).contentShape(.rect)
                }
                .buttonStyle(Card(fill: Ink.row, press: Ink.press, radius: 20)).accessibilityHint("Saves or shares it on this phone")
                .task { if file.picture == true { await store.picture("shelf", file.id) } }
            }
            if files.isEmpty { Text("The shelf is empty.").font(.nubi(17)).foregroundStyle(Ink.quiet).padding(.vertical, 44) }
            Button { choosing = true } label: { Label(busy == "put" ? "Sending" : "Put a file on the shelf", systemImage: "plus") }.buttonStyle(Pill()).padding(.top, 8)
        }
        .disabled(!busy.isEmpty).needsPC(store)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.item]) { result in if case .success(let url) = result { put(url) } }
        .sheet(item: $ready) { ready in
            VStack(spacing: 14) {
                Text(ready.url.lastPathComponent).font(.nubi(22, bold: true)).multilineTextAlignment(.center)
                Text("It stays on the shelf of the PC too.").font(.nubi(17)).foregroundStyle(Ink.quiet)
                ShareLink(item: ready.url) { Label("Save or share", systemImage: "square.and.arrow.up") }.buttonStyle(Pill(main: true))
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.page).foregroundStyle(Ink.text).presentationDetents([.height(260)])
        }
    }

    private func fetch(_ file: File) {
        busy = file.id
        Task {
            defer { busy = "" }
            guard let data = await store.get("shelf", file.id) else { return }
            // The name comes from the PC: only its last part, so that it stays in this folder.
            let name = file.name.split(whereSeparator: { "/\\".contains($0) }).last.map(String.init) ?? "File"
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let url = folder.appending(path: name == ".." || name == "." ? "File" : name)
                try data.write(to: url, options: .completeFileProtection)
                ready = Ready(url: url)
            } catch { hub.problem = error.localizedDescription }
        }
    }

    private func put(_ url: URL) {
        busy = "put"
        Task {
            defer { busy = "" }
            let open = url.startAccessingSecurityScopedResource()
            defer { if open { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { hub.problem = "This file could not be read"; return }
            if await store.put("shelf", data, name: url.lastPathComponent, kind: "file") { hub.said = "Now on \(store.name)" }
        }
    }
}

// MARK: PC health

private struct HealthTool: View {
    @Environment(Store.self) private var store
    var body: some View {
        if let it = store.shown?.health?.value {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 10) {
                    top("Processor", it.cpu < 60 ? "Runs calmly" : it.cpu < 85 ? "Busy" : "Very busy", "\(Int(it.cpu.rounded()))%")
                    if it.cpu_log.count > 1 {
                        Canvas { g, box in
                            let points = it.cpu_log.enumerated().map { CGPoint(x: box.width * Double($0.offset) / Double(it.cpu_log.count - 1), y: 3 + (box.height - 6) * (1 - min(100, max(0, $0.element)) / 100)) }
                            var line = Path(); line.addLines(points)
                            var area = line; area.addLine(to: CGPoint(x: box.width, y: box.height)); area.addLine(to: CGPoint(x: 0, y: box.height)); area.closeSubpath()
                            g.fill(area, with: .color(Ink.ok.opacity(0.2))); g.stroke(line, with: .color(Ink.ok), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                        }
                        .frame(height: 90).accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    top("Memory", "\(size(it.mem_used)) of \(size(it.mem_all)) in use", "\(Int((it.mem_used / max(1, it.mem_all) * 100).rounded()))%")
                    Bar(part: it.mem_used / max(1, it.mem_all), color: it.mem_used / max(1, it.mem_all) > 0.9 ? Ink.warn : Ink.ok)
                }
                VStack(alignment: .leading, spacing: 12) {
                    top("Disk", "of \(size(it.disk_all))", "\(size(it.disk_free)) free")
                    Bar(part: 1 - it.disk_free / max(1, it.disk_all), color: it.disk_free / max(1, it.disk_all) < 0.1 ? Ink.warn : Ink.ok)
                }
            }
            .padding(.horizontal, 4).opacity(store.silent == nil ? 1 : 0.5)
        } else { Text("The numbers show up when the PC is back.").font(.nubi(17)).foregroundStyle(Ink.quiet).padding(.top, 44) }
    }

    private func top(_ name: String, _ detail: String, _ value: String) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading) { Text(name).font(.nubi(17, bold: true)); Text(detail).font(.nubi(15)).foregroundStyle(Ink.quiet) }
            Spacer()
            Text(value).font(.nubi(26, bold: true)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Terminal

private struct TerminalCard: View {
    @Environment(Store.self) private var store
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.can.terminal ? "A real terminal on \(store.name)" : "The terminal is off").font(.nubi(20, bold: true))
            Text(store.can.terminal ? "It runs what you type, without asking again. The PC shows that it is open and can close it." : "It can run anything, so it is turned on at the PC: open Nubi, then Connections, then Phone, and switch on Terminal.").font(.nubi(17)).foregroundStyle(Ink.quiet)
            if store.can.terminal {
                Button { Task { if await Store.isOwner("Open a terminal on \(store.name)") { await store.openTerminal() } } } label: { Label("Open with Face ID", systemImage: "faceid") }.buttonStyle(Pill(main: true)).padding(.top, 10)
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Ink.row, in: .rect(cornerRadius: 24)).needsPC(store)
        .fullScreenCover(isPresented: Binding { store.terminalOpen } set: { if !$0 { store.endTerminal() } }) { TerminalPage().environment(store) }
    }
}

struct TerminalPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var line = ""
    @State private var past: [String] = []
    @State private var at = 0
    @FocusState private var writing: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer().frame(width: 64)
                VStack(spacing: 0) { Text("Terminal").font(.nubi(17, bold: true)); Text(store.name).font(.nubi(13)).foregroundStyle(Ink.quiet) }.frame(maxWidth: .infinity)
                Button("Close") { dismiss() }.font(.nubi(17, bold: true)).frame(width: 64, height: 44)
            }
            .padding(.horizontal, 12)
            ScrollView { Text(store.terminal).font(.code(13)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(16) }.defaultScrollAnchor(.bottom)
            HStack(spacing: 6) {
                key("Esc") { send("esc") }; key("Tab") { send("tab") }; key("Ctrl C") { send("ctrl-c") }
                key("Up") { move(-1) }; key("Down") { move(1) }
            }
            .padding(.horizontal, 12)
            HStack(spacing: 8) {
                TextField("", text: $line, prompt: Text("Type a command").foregroundStyle(Ink.quiet)).font(.code(15)).textInputAutocapitalization(.never).autocorrectionDisabled().focused($writing).submitLabel(.send).onSubmit { run() }
                Button { run() } label: { Image(systemName: "arrow.up").fontWeight(.semibold).frame(width: 44, height: 44) }.foregroundStyle(Ink.onAct).background(Ink.act, in: .circle).accessibilityLabel("Run")
            }
            .padding(.leading, 18).padding(4).background(Ink.row, in: .rect(cornerRadius: 26)).padding(12)
        }
        .background(Ink.page).foregroundStyle(Ink.text).onAppear { writing = true }
        // Without the PC it is over. Away from the app too: `Hub.leave`.
        .onChange(of: store.pc) { if store.pc == .offline { dismiss() } }
        .onChange(of: store.can.terminal) { if !store.can.terminal { dismiss() } }
        .onDisappear { store.endTerminal() }
    }

    private func key(_ name: String, _ action: @escaping () -> Void) -> some View { Button(name, action: action).font(.nubi(15)).frame(maxWidth: .infinity, minHeight: 44).background(Ink.tile, in: .rect(cornerRadius: 12)).buttonStyle(.plain) }
    private func send(_ key: String) { Task { await store.act(["do": "term-key", "key": key]) } }
    private func move(_ by: Int) { guard !past.isEmpty else { return }; at = min(past.count, max(0, at + by)); line = at < past.count ? past[at] : "" }
    private func run() {
        let text = line
        // Kept until the PC took it.
        Task { if await store.act(["do": "term-type", "text": text]) { if !text.isEmpty { past.append(text) }; at = past.count; if line == text { line = "" } } }
        writing = true
    }
}
