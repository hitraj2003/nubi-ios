import SwiftUI

struct TodayPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Head(title: Date.now.formatted(.dateTime.weekday(.wide)), detail: Date.now.formatted(.dateTime.day().month(.wide))) {}
                VStack(spacing: 0) {
                    if let finished = store.shown?.today?.value?.finished ?? store.saved.day?.finished {
                        Heading(store.pc == .offline ? "The last your PC told" : "Your day so far")
                        NavigationLink { DailyPage() } label: { Row(icon: "text.alignleft", title: finished == 0 ? "Nothing finished yet" : finished == 1 ? "One thing finished" : "\(finished) things finished", detail: "Write the summary for others", goes: true) }
                            .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16))
                    } else { Text("Your day shows up when the PC is back.").font(.nubi(17)).foregroundStyle(Ink.quiet).padding(.top, 44) }
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 28)
            }
        }
        .background(Ink.page).foregroundStyle(Ink.text).toolbar(.hidden, for: .navigationBar)
    }
}

/// The daily summary: choose what it mentions. The person's own Claude or Codex on the PC writes it; a plain list is made on the phone, also without the PC.
struct DailyPage: View {
    struct Written: Decodable, Sendable { let text: String }
    @Environment(Hub.self) private var hub
    @Environment(Store.self) private var store
    @State private var left: Set<String> = []
    @State private var format = ""
    @State private var text: String?
    @State private var busy = false
    private var day: Day? { store.saved.day }
    @State private var failed = false
    private var away: Bool { store.pc == .offline }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                if let day {
                    if !day.formats.isEmpty && !away { Picker("Format", selection: $format) { ForEach(day.formats, id: \.self) { Text($0) } }.pickerStyle(.menu).tint(Ink.text).disabled(busy) }
                    if let text { Text(text).font(.nubi(17)).lineSpacing(5).textSelection(.enabled).padding(4) } else { choose(day) }
                } else if !failed && (!away || store.trying) { ProgressView().frame(maxWidth: .infinity).padding(.top, 60) } else {
                    Text(store.silent.map { "\($0)." } ?? "The day could not be read.").font(.nubi(17)).foregroundStyle(Ink.quiet)
                    Button("Try again") { store.retry() }.buttonStyle(Pill()).padding(.top, 12)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let text {
                    ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(Pill(main: true)).disabled(busy)
                    Button { UIPasteboard.general.string = text; hub.said = "Copied to this phone" } label: { Label("Copy", systemImage: "doc.on.doc") }.buttonStyle(Pill()).disabled(busy)
                    Button("Change what it mentions") { self.text = nil }.buttonStyle(Pill(plain: true))
                } else if let day {
                    let none = day.lines.allSatisfy { left.contains($0.id) }
                    Text(away ? "\(store.silent ?? ""). A list can be made without it." : busy ? "Your PC is writing. This can take a minute." : "Your own Claude or Codex on the PC writes it.").font(.nubi(15)).foregroundStyle(Ink.quiet).multilineTextAlignment(.center)
                    if !away { Button(busy ? "Writing" : "Write it") { write() }.buttonStyle(Pill(main: true)).disabled(busy || none).opacity(none ? 0.4 : 1) }
                    Button("Make a list") { self.text = day.list(without: left) }.buttonStyle(Pill(main: away, plain: !away)).disabled(busy || none).opacity(none ? 0.4 : 1)
                }
            }
            .padding(16).background(Ink.page)
        }
        .onChange(of: format) { if text != nil { write() } }
        // Also when the PC only answers after the page is open.
        .task(id: away) { if format.isEmpty { format = day?.formats.first ?? "" }; failed = false; await store.readDay(); failed = !away && day == nil; if format.isEmpty { format = day?.formats.first ?? "" } }
        .pageLook("Daily summary")
    }

    @ViewBuilder private func choose(_ day: Day) -> some View {
        Text(day.lines.isEmpty ? "Nothing finished yet" : "What should it mention?").font(.nubi(26, bold: true)).tracking(-0.5)
        Text("From your agents and commits on \(store.name), read \(day.read.formatted(date: Calendar.current.isDateInToday(day.read) ? .omitted : .abbreviated, time: .shortened)).").font(.nubi(15)).foregroundStyle(Ink.quiet).padding(.bottom, 8)
        ForEach(day.lines) { line in
            let on = !left.contains(line.id)
            Button { if on { left.insert(line.id) } else { left.remove(line.id) } } label: { Row(icon: on ? "checkmark.square.fill" : "square", title: line.text) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16)).accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    private func write() {
        guard let day, !busy else { return }
        busy = true
        Task {
            let done: Written? = await store.fetch(["do": "daily-write", "format": format, "lines": day.lines.map(\.id).filter { !left.contains($0) }])
            if let done { text = done.text }
            busy = false
        }
    }
}
