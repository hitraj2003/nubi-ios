import SwiftUI

private let signs = ["wifi": "wifi", "bt": "headphones", "air": "airplane", "hot": "personalhotspot", "bri": "sun.max", "vol": "speaker.wave.2", "focus": "moon", "night": "sunset", "saver": "leaf", "project": "rectangle.on.rectangle", "share": "square.and.arrow.up", "settings": "gearshape",
                     "lock": "lock", "sleep": "powersleep", "shot": "camera.viewfinder", "record": "record.circle", "camera": "camera", "calc": "plus.forwardslash.minus", "timer": "timer", "clip": "doc.on.clipboard", "emoji": "face.smiling", "captions": "captions.bubble", "dark": "circle.lefthalf.filled",
                     "rotate": "lock.rotation", "filter": "camera.filters", "micmute": "mic.slash", "mono": "ear", "awake": "cup.and.saucer", "output": "airplayaudio", "batt": "battery.75percent"]

struct ControlsPage: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(Store.self) private var store
    @State private var editing = false

    static func sorted(_ tiles: [Controls.Tile], _ saved: Saved) -> [Controls.Tile] {
        let order = saved.tiles ?? []
        // New tiles go to the end, in the order of the PC.
        return order.compactMap { id in tiles.first { $0.id == id } } + tiles.filter { !order.contains($0.id) }
    }

    var body: some View {
        let controls = store.shown?.controls?.value
        let tiles = Self.sorted(controls?.tiles ?? [], store.saved).filter { !store.saved.hidden.contains($0.id) }
        ScrollView {
            VStack(spacing: 0) {
                Head(title: "Controls", detail: store.name + (store.pc == .locked ? ", locked" : "")) { Button("Edit") { editing = true }.font(.nubi(17, bold: true)).frame(minWidth: 56, minHeight: 44).background(Ink.tile, in: .capsule).buttonStyle(.plain).disabled(controls == nil) }
                VStack(spacing: 10) {
                    if let music = store.shown?.music?.value { Player(music: music) }
                    ForEach(tiles.filter { $0.kind == "level" }) { Level(tile: $0) }
                    // With large text one below the other, so no word breaks.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: type >= .xxLarge ? 300 : 150), spacing: 10)], spacing: 10) {
                        ForEach(tiles.filter { $0.kind != "level" }) { TileButton(tile: $0) }
                    }
                    if let outputs = controls?.outputs, !outputs.isEmpty { Outputs(outputs: outputs) }
                    if tiles.isEmpty { Text(store.silent == nil ? "Every tile is hidden. Edit brings them back." : "The tiles show up when the PC is back.").font(.nubi(17)).foregroundStyle(Ink.quiet).padding(.top, 44) }
                }
                .needsPC(store).padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 28)
            }
        }
        .background(Ink.page).foregroundStyle(Ink.text).toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $editing) { EditTiles(tiles: Self.sorted(controls?.tiles ?? [], store.saved)) }
    }
}

private struct EditTiles: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var tiles: [Controls.Tile]

    var body: some View {
        NavigationStack {
            List {
                ForEach(tiles) { tile in
                    Toggle(isOn: Binding { !store.saved.hidden.contains(tile.id) } set: { on in store.keep { $0.hidden.removeAll { $0 == tile.id }; if !on { $0.hidden.append(tile.id) } } }) {
                        Label(tile.name, systemImage: signs[tile.id] ?? "app").font(.nubi(17))
                    }
                    .tint(Ink.ok).listRowBackground(Ink.row)
                }
                .onMove { from, to in tiles.move(fromOffsets: from, toOffset: to); store.keep { $0.tiles = tiles.map(\.id) } }
            }
            .environment(\.editMode, .constant(.active)).scrollContentBackground(.hidden).background(Ink.page).foregroundStyle(Ink.text)
            .navigationTitle("Drag to move").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct TileButton: View {
    @Environment(Store.self) private var store
    let tile: Controls.Tile
    var small = false
    @State private var asking = false
    private var on: Bool { tile.on ?? false }
    /// These can cut the phone off from the PC.
    private var risky: Bool { tile.id == "wifi" && on || tile.id == "air" && !on || tile.id == "sleep" }

    var body: some View {
        Button { if risky { asking = true } else { press() } } label: {
            Group {
                if small { VStack(spacing: 6) { Image(systemName: signs[tile.id] ?? "app").font(.title3); Text(tile.name).font(.nubi(13)).lineLimit(2).multilineTextAlignment(.center) }.padding(6).frame(maxWidth: .infinity, minHeight: 84) }
                else {
                    HStack(spacing: 12) {
                        Image(systemName: signs[tile.id] ?? "app").font(.title3).frame(width: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(tile.name).font(.nubi(15, bold: true)).lineLimit(2)
                            if tile.kind == "toggle" || tile.detail != nil { Text(tile.kind == "toggle" && !on ? "Off" : tile.detail ?? "On").font(.nubi(13)).lineLimit(1).opacity(0.8) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 72)
                }
            }
            .foregroundStyle(on ? Ink.page : Ink.text).contentShape(.rect)
        }
        .buttonStyle(Card(fill: on ? Ink.text : Ink.tile, press: on ? Ink.quiet : Ink.press, radius: 20))
        .disabled(tile.kind == "info").accessibilityAddTraits(on ? .isSelected : [])
        .confirmationDialog(tile.id == "wifi" ? "Turn off Wi-Fi on the PC?" : tile.id == "sleep" ? "Put the PC to sleep?" : "Turn on airplane mode on the PC?", isPresented: $asking, titleVisibility: .visible) {
            Button(tile.id == "wifi" ? "Turn off" : tile.id == "sleep" ? "Sleep" : "Turn on", role: .destructive) { press() }
            Button("Leave it", role: .cancel) {}
        } message: { Text("This phone can lose the PC, and then you can only change it at the PC itself.") }
    }

    private func press() { Task { await store.act(tile.kind == "toggle" ? ["do": "set", "tile": tile.id, "on": !on] : ["do": "press", "tile": tile.id]) } }
}

/// Volume or brightness. While it is dragged the finger counts, afterwards the PC.
struct Level: View {
    @Environment(Store.self) private var store
    let tile: Controls.Tile
    @State private var mine: Double?
    @State private var sent = Date.distantPast

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: signs[tile.id] ?? "slider.horizontal.3").font(.title3).frame(width: 28).accessibilityHidden(true)
            Slider(value: Binding { mine ?? tile.value ?? 0 } set: { mine = $0; if Date.now.timeIntervalSince(sent) > 0.2 { send($0) } }, in: 0...100) { Text(tile.name) } onEditingChanged: { going in
                guard !going, let last = mine else { return }
                Task { await store.act(["do": "set", "tile": tile.id, "value": Int(last.rounded())])
                    // Until the PC shows the new value.
                    try? await Task.sleep(for: .milliseconds(600))
                    if mine == last { mine = nil }
                }
            }
            .tint(Ink.act)
            Text("\(Int((mine ?? tile.value ?? 0).rounded()))").font(.nubi(15)).monospacedDigit().foregroundStyle(Ink.quiet).frame(minWidth: 32, alignment: .trailing).accessibilityHidden(true)
        }
        .padding(.horizontal, 16).frame(minHeight: 60).background(Ink.tile, in: .rect(cornerRadius: 20)).needsPC(store)
    }

    // On the way there, without the vibration of a finished action.
    private func send(_ value: Double) {
        sent = .now
        Task { let _: Bool? = await store.fetch(["do": "set", "tile": tile.id, "value": Int(value.rounded())], quiet: true) }
    }
}

struct Outputs: View {
    @Environment(Store.self) private var store
    let outputs: [Controls.Output]
    var body: some View {
        Menu {
            ForEach(outputs) { one in Button { Task { await store.act(["do": "output", "output": one.id]) } } label: { if one.on { Label(one.name, systemImage: "checkmark") } else { Text(one.name) } } }
        } label: {
            Row(icon: "airplayaudio", title: "Sound comes from", detail: outputs.first(where: \.on)?.name ?? "").padding(.horizontal, 8).background(Ink.tile, in: .rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }
}

// MARK: Music

struct Cover: View {
    @Environment(Store.self) private var store
    let music: Music
    var body: some View {
        let art = music.art ?? ""
        ZStack {
            Ink.track
            if let image = store.pictures["art \(art)"] { Image(uiImage: image).resizable().scaledToFill() } else { Image(systemName: "music.note").foregroundStyle(Ink.quiet) }
        }
        .task(id: art) { if !art.isEmpty { await store.picture("art", art) } }.accessibilityHidden(true)
    }
}

struct Player: View {
    @Environment(Store.self) private var store
    let music: Music
    var body: some View {
        HStack(spacing: 4) {
            NavigationLink { MusicPage() } label: {
                HStack(spacing: 12) {
                    Cover(music: music).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 1) { Text(music.title).font(.nubi(17, bold: true)).lineLimit(1); Text(music.artist).font(.nubi(15)).foregroundStyle(Ink.quiet).lineLimit(1) }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            MusicButton(icon: music.playing ? "pause.fill" : "play.fill", name: music.playing ? "Pause" : "Play") { ["do": "play", "on": !music.playing] }
            MusicButton(icon: "forward.fill", name: "Next song") { ["do": "skip", "by": 1] }
        }
        .padding(10).background(Ink.tile, in: .rect(cornerRadius: 20)).needsPC(store)
    }
}

private struct MusicButton: View {
    @Environment(Store.self) private var store
    let icon: String, name: String
    var size: CGFloat = 44
    let action: () -> [String: Any]
    var body: some View {
        Button { let what = action(); Task { await store.act(what) } } label: { Image(systemName: icon).font(size > 70 ? .system(size: 60) : size > 50 ? .title : .title3).frame(width: size, height: size).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel(name)
    }
}

struct MusicPage: View {
    struct Lyric: Decodable, Sendable { let at_ms: Double; let text: String }
    @Environment(Store.self) private var store
    @State private var words = false
    @State private var lyrics: [Lyric]?
    @State private var seek: Double?

    var body: some View {
        Group {
            if let music = store.shown?.music?.value { page(music) } else { Text("Nothing is playing").font(.nubi(17)).foregroundStyle(Ink.quiet) }
        }
        .pageLook("Playing on \(store.name)")
    }

    private func page(_ music: Music) -> some View {
        VStack(spacing: 18) {
            if words { text(music) } else { Spacer(minLength: 0); Cover(music: music).font(.largeTitle).aspectRatio(1, contentMode: .fit).frame(maxWidth: 310).clipShape(.rect(cornerRadius: 18)); Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 2) { Text(music.title).font(.nubi(28, bold: true)).lineLimit(2); Text(music.artist).font(.nubi(17)).foregroundStyle(Ink.quiet).lineLimit(1) }.frame(maxWidth: .infinity, alignment: .leading)
            TimelineView(.periodic(from: .now, by: 1)) { line in
                let now = seek ?? music.position(line.date)
                VStack(spacing: 2) {
                    Slider(value: Binding { now } set: { seek = $0 }, in: 0...max(1, music.len_ms)) { Text("Position") } onEditingChanged: { going in
                        if !going, let to = seek { Task { await store.act(["do": "seek", "pos_ms": to.rounded()]); seek = nil } }
                    }
                    .tint(Ink.text)
                    HStack { Text(minutes(now)); Spacer(); Text(minutes(music.len_ms)) }.font(.nubi(13)).monospacedDigit().foregroundStyle(Ink.quiet)
                }
            }
            HStack(spacing: 26) {
                MusicButton(icon: "backward.fill", name: "Previous song", size: 56) { ["do": "skip", "by": -1] }
                MusicButton(icon: music.playing ? "pause.circle.fill" : "play.circle.fill", name: music.playing ? "Pause" : "Play", size: 76) { ["do": "play", "on": !music.playing] }
                MusicButton(icon: "forward.fill", name: "Next song", size: 56) { ["do": "skip", "by": 1] }
            }
            if let volume = store.shown?.controls?.value?.tiles.first(where: { $0.id == "vol" }) { Level(tile: volume) }
            HStack(spacing: 10) {
                if let outputs = store.shown?.controls?.value?.outputs, !outputs.isEmpty { Outputs(outputs: outputs) }
                Button { words.toggle() } label: { Text(words ? "Picture" : "Lyrics").font(.nubi(17, bold: true)).padding(.horizontal, 20).frame(minHeight: 60).background(Ink.tile, in: .rect(cornerRadius: 20)) }.buttonStyle(.plain)
            }
        }
        .needsPC(store).padding(.horizontal, 24).padding(.bottom, 20)
    }

    private func text(_ music: Music) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { line in
            let at = lyrics?.lastIndex { $0.at_ms <= music.position(line.date) }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let lyrics, lyrics.isEmpty { Text("No lyrics were found for this song.").font(.nubi(17)).foregroundStyle(Ink.quiet) } else if lyrics == nil { ProgressView() }
                        ForEach(Array((lyrics ?? []).enumerated()), id: \.offset) { n, one in
                            Button { Task { await store.act(["do": "seek", "pos_ms": one.at_ms]) } } label: { Text(one.text).font(.nubi(24, bold: true)).multilineTextAlignment(.leading).foregroundStyle(n == at ? Ink.text : Ink.quiet) }.buttonStyle(.plain).id(n)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                }
                .onChange(of: at) { _, now in if let now { withAnimation { scroll.scrollTo(now, anchor: .center) } } }
            }
        }
        .task(id: music.title + music.artist) { lyrics = nil; lyrics = await store.fetch(["do": "lyrics"], quiet: true) ?? [] }
    }

    private func minutes(_ ms: Double) -> String { Duration.seconds(Int(ms / 1000)).formatted(.time(pattern: .minuteSecond)) }
}
