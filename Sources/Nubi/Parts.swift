import SwiftUI

// Reads the M, L, C and Z of `LogoPath`, which is all it contains.
struct LogoShape: Shape {
    let data: String
    func path(in box: CGRect) -> Path {
        var path = Path(), n: [CGFloat] = [], op = Substring("")
        func p(_ i: Int) -> CGPoint { CGPoint(x: n[i], y: n[i + 1]) }
        for word in data.split(separator: " ") {
            if let v = Double(word) { n.append(v) } else { op = word; n = [] }
            switch (op, n.count) {
            case ("M", 2): path.move(to: p(0)); n = []
            case ("L", 2): path.addLine(to: p(0)); n = []
            case ("C", 6): path.addCurve(to: p(4), control1: p(0), control2: p(2)); n = []
            case ("Z", 0): path.closeSubpath()
            default: break
            }
        }
        return path.applying(CGAffineTransform(scaleX: box.width / 24, y: box.height / 24))
    }
}

struct Logo: View {
    let provider: Provider
    var size: CGFloat = 20
    var body: some View {
        LogoShape(data: provider == .claude ? LogoPath.claude : LogoPath.codex)
            .fill(provider == .claude ? Ink.claude : Ink.codex, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
            .accessibilityLabel(provider.rawValue)
    }
}

struct Pill: ButtonStyle {
    var main = false
    var plain = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.nubi(17, bold: !plain))
            .foregroundStyle(main ? Ink.onAct : Ink.text)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: plain ? 48 : 56)
            .background(main ? Ink.act : plain ? .clear : Ink.tile, in: .capsule)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(.capsule)
    }
}

struct Card: ButtonStyle {
    var fill = Ink.need, press = Ink.needPress
    var radius: CGFloat = 22
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? press : fill, in: .rect(cornerRadius: radius))
    }
}

struct Heading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.nubi(15, bold: true)).foregroundStyle(Ink.quiet)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.top, 26).padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The time of an agent. It goes on by itself, also when the PC sends nothing new.
struct Ago: View {
    let agent: Agent
    var before = ""
    var body: some View { TimelineView(.periodic(from: .now, by: 15)) { _ in Text(before + agent.time) } }
}

/// One line of a list: a sign, words, and words below.
struct Row: View {
    let icon: String
    let title: String
    var detail = ""
    var warn = false
    var goes = false
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).frame(width: 24).foregroundStyle(warn ? Ink.warn : Ink.text).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.nubi(17, bold: true))
                if !detail.isEmpty { Text(detail).font(.nubi(15)).foregroundStyle(Ink.quiet) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if goes { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.quiet).accessibilityHidden(true) }
        }
        .padding(.horizontal, 8).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).contentShape(.rect)
    }
}

/// The PC as the store knows it.
struct MyPC: View {
    @Environment(Store.self) private var store
    let width: CGFloat
    /// Instead of the one of the PC.
    var mood: Mood?
    var body: some View {
        Picture(mood: mood ?? store.mood, width: width, kind: store.laptop ? .laptop : .desk, lit: store.pc == .awake, grey: store.pc == .offline && !store.trying, arc: arcs[store.arc].hex)
    }
}

struct NeedCard: View {
    let agent: Agent
    /// The PC it runs on, where there are several.
    var pc = ""
    /// With large text the name needs the whole line.
    @Environment(\.dynamicTypeSize) private var size
    private var waiting: some View { Ago(agent: agent, before: "Waiting ").font(.nubi(15)).foregroundStyle(Ink.warn) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Logo(provider: agent.provider)
                Text(agent.name).font(.nubi(15, bold: true)).lineLimit(1)
                if !pc.isEmpty { Text(pc).font(.nubi(15)).foregroundStyle(Ink.quiet).lineLimit(1) }
                Spacer()
                if !size.isAccessibilitySize { waiting }
            }
            if size.isAccessibilitySize { waiting }
            Text(agent.state == .permission ? "Wants your OK" : agent.questions.first?.text ?? "Asks something on the PC").font(.nubi(20, bold: true)).multilineTextAlignment(.leading)
            if agent.state == .permission {
                Text(agent.command.replacingOccurrences(of: "\n", with: " ")).font(.code(14)).lineLimit(1)
            }
        }
        .contentShape(.rect).foregroundStyle(Ink.text).padding(.horizontal, 18).padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
    }
}

// The dark shape that hangs from the top edge, like the notch on the PC.
struct Hanging: ViewModifier {
    var radius: CGFloat = 36
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity).background {
            UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius)
                .fill(LinearGradient(colors: [Ink.from, Ink.to], startPoint: .top, endPoint: .bottom))
                .shadow(color: Ink.edge, radius: 0, y: 1).padding(.top, -600).ignoresSafeArea()
        }
    }
}

/// The top of a tab: title, one line below, something to press, and the PC, which opens the list of PCs.
struct Head<More: View>: View {
    @Environment(Store.self) private var store
    let title: String
    var detail = ""
    @ViewBuilder let more: More
    @State private var choosing = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.nubi(26, bold: true)).tracking(-0.5).accessibilityAddTraits(.isHeader)
                if store.trying { Text("Connecting").foregroundStyle(Ink.quiet) }
                else if let why = store.silent { Text(why).foregroundStyle(Ink.warn) }
                else if !detail.isEmpty { Text(detail).foregroundStyle(Ink.quiet) }
            }
            .font(.nubi(15))
            Spacer(minLength: 0)
            more
            Button { choosing = true } label: { MyPC(width: 60) }.buttonStyle(.plain).accessibilityLabel("\(store.name). Choose a PC")
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 16).modifier(Hanging(radius: 28))
        .sheet(isPresented: $choosing) { PCs() }
    }
}

/// All PCs, to choose one or to connect another.
struct PCs: View {
    @Environment(Hub.self) private var hub
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(hub.pcs) { pc in
                        Button { hub.choose(pc.id); dismiss() } label: {
                            HStack(spacing: 14) {
                                MyPC(width: 84).environment(pc)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(pc.name).font(.nubi(17, bold: true))
                                    Text(pc.trying ? "Connecting" : pc.pc == .awake ? "Awake" : pc.pc == .locked ? "Locked" : "Offline").font(.nubi(15)).foregroundStyle(Ink.quiet)
                                    if !pc.waiting.isEmpty { Text(pc.waiting.count == 1 ? "One agent needs you" : "\(pc.waiting.count) agents need you").font(.nubi(15)).foregroundStyle(Ink.warn) }
                                }
                                Spacer(minLength: 0)
                                if pc === hub.store { Image(systemName: "checkmark").fontWeight(.semibold) }
                            }
                            .padding(8).contentShape(.rect)
                        }
                        .buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16)).accessibilityAddTraits(pc === hub.store ? .isSelected : [])
                    }
                    if !hub.demo { NavigationLink { Pair(another: true) } label: { Row(icon: "plus", title: "Connect another PC", goes: true) }.buttonStyle(Card(fill: .clear, press: Ink.press, radius: 16)) }
                }
                .padding(16)
            }
            .background(Ink.page).foregroundStyle(Ink.text).navigationTitle("Your PCs").navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}

/// A part of the page that cannot be used while the PC is away. It stays to be read.
extension View {
    func needsPC(_ store: Store) -> some View { disabled(store.silent != nil).opacity(store.silent == nil ? 1 : 0.5) }

    func pageLook(_ title: String) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.page).foregroundStyle(Ink.text).navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
}

func clockTime(_ ms: Double) -> String {
    let date = Date(timeIntervalSince1970: ms / 1000)
    return Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened) : date.formatted(.dateTime.day().month())
}
func size(_ bytes: Double) -> String { Int64(bytes).formatted(.byteCount(style: .file)) }
