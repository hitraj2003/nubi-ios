import SwiftUI

struct Bar: View {
    let part: Double
    let color: Color
    /// A line across, for example how much of the time is over.
    var mark: Double?
    var body: some View {
        GeometryReader { box in
            Capsule().fill(Ink.track)
            Capsule().fill(color).frame(width: box.size.width * min(1, max(0, part)))
            if let mark { Rectangle().fill(Ink.text).frame(width: 2, height: 18).position(x: box.size.width * mark, y: box.size.height / 2) }
        }
        .frame(height: 12).accessibilityHidden(true)
    }
}

struct Limits: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                if let why = store.silent { Text([why, store.seenText.map { "From \($0)" }].compactMap { $0 }.joined(separator: ". ")).font(.nubi(15)).foregroundStyle(Ink.warn) }
                ForEach(store.limits) { one($0) }
                if store.limits.contains(where: { $0.windows.contains { $0.passed != nil } }) {
                    Text("The line across a bar shows how much of the time is over.").font(.nubi(15)).foregroundStyle(Ink.quiet)
                }
            }
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 40).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Ink.page).foregroundStyle(Ink.text).navigationTitle("Limits").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }

    private func one(_ limit: Limit) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) { Logo(provider: limit.provider).accessibilityHidden(true); Text(limit.provider.rawValue).font(.nubi(15, bold: true)) }
            if let most = limit.fullest {
                Text(most.used >= 100 ? "\(most.name) is used up" : "\(Int(most.used.rounded()))% of \(most.name.lowercased()) used").font(.nubi(26, bold: true)).tracking(-0.5).foregroundStyle(most.low ? Ink.warn : Ink.text)
            } else {
                Text(limit.message ?? "No numbers yet").font(.nubi(20, bold: true))
            }
            if !limit.fresh, limit.fullest != nil {
                Text([limit.message, limit.fetched.map { "Numbers from \($0.formatted(date: .abbreviated, time: .shortened))" }].compactMap { $0 }.joined(separator: ". ")).font(.nubi(15)).foregroundStyle(Ink.warn)
            }
            ForEach(limit.windows) { window in
                VStack(alignment: .leading, spacing: 8) {
                    let name = Text(window.name).font(.nubi(15, bold: true)), used = Text("\(Int(window.used.rounded()))% used").font(.nubi(15))
                    let back = window.back.map { Text($0).font(.nubi(15)).foregroundStyle(Ink.quiet) }
                    // Large text: the time goes on a line of its own.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) { name; used; Spacer(); back }.lineLimit(1)
                        VStack(alignment: .leading, spacing: 2) { HStack(alignment: .firstTextBaseline) { name; used }; back }
                    }
                    Bar(part: window.used / 100, color: window.low ? Ink.warn : limit.provider == .claude ? Ink.claude : Ink.codex, mark: window.passed)
                }
                .padding(.top, 14).accessibilityElement(children: .combine)
            }
        }
    }
}
