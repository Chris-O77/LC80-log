import SwiftUI
import SwiftData

struct OverlandView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var app
    @Query(sort: \OverlandItem.added) private var items: [OverlandItem]
    @State private var toast: String?
    @State private var newSpare = ""
    @State private var newGear = ""

    private var suggestions: [SuggestedSpare] {
        Library.shared.spares.filter { s in
            !items.contains { $0.kind == "spare" && Lists.overlandKey(group: $0.group, customId: $0.customId, name: $0.name)
                == Lists.overlandKey(group: s.group, customId: "", name: s.name) }
        }
    }

    var body: some View {
        let spares = items.filter { $0.kind == "spare" }
        let gear = items.filter { $0.kind != "spare" }
        let packed = items.filter(\.packed).count

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Noordwijk → Cape Town. What goes in the truck: spare parts for the roadside and the gear to live out of it. Tick items as they're packed.")
                    .foregroundStyle(.secondary)
                Card {
                    HStack {
                        Stat(label: "Packed", value: "\(packed) of \(items.count)")
                        Stat(label: "Spare parts", value: "\(spares.count)")
                        Stat(label: "Gear", value: "\(gear.count)")
                    }
                    ProgressBar(fraction: items.isEmpty ? 0 : Double(packed) / Double(items.count), color: .green)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    list("Spare parts", icon: "shippingbox", kind: "spare", rows: spares, text: $newSpare)
                    list("Gear", icon: "tent", kind: "gear", rows: gear, text: $newGear)
                }

                if !suggestions.isEmpty {
                    Card(title: "Suggested spares", systemImage: "lightbulb") {
                        ForEach(suggestions, id: \.name) { s in
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).font(.subheadline.weight(.medium))
                                    Text(s.why).font(.caption).foregroundStyle(.secondary)
                                    if !s.pn.isEmpty { Text(s.pn).font(.caption.monospaced()).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Button("Add") { add(s) }.controlSize(.small)
                            }
                        }
                        Button("Add all \(suggestions.count)") {
                            for s in suggestions { add(s, quiet: true) }
                            toast = "Added to spare parts"
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Card(title: "Fluids to carry", systemImage: "drop") {
                    Text("10 L engine oil, 4 L 75W-90 gear oil, 1 L ATF (power steering), 1 L brake fluid (DOT 4), 5 L premixed coolant. Plus a funnel, rags and a drain tray.")
                        .font(.callout)
                }
            }
            .padding()
        }
        .navigationTitle("Overland")
        .toast($toast)
    }

    private func list(_ title: String, icon: String, kind: String, rows: [OverlandItem], text: Binding<String>) -> some View {
        Card(title: title, systemImage: icon) {
            if rows.isEmpty {
                Text(kind == "spare" ? "No spare parts yet. Add them from the parts catalog, a custom part or the suggestions below."
                                     : "No gear yet. Recovery boards, compressor, jerrycans…")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(rows) { o in OverlandRow(item: o) }
            HStack {
                TextField(kind == "spare" ? "Add a spare part" : "Add gear", text: text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addOwn(kind, text) }
                Button("Add") { addOwn(kind, text) }
                    .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func addOwn(_ kind: String, _ text: Binding<String>) {
        let n = text.wrappedValue.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        if !Lists.addOverland(ctx, kind: kind, name: n) { toast = "Already on the list" }
        text.wrappedValue = ""
    }

    private func add(_ s: SuggestedSpare, quiet: Bool = false) {
        let ok = Lists.addOverland(ctx, kind: "spare", group: s.group, name: s.name, pn: s.pn, qty: s.qty, note: s.why)
        if !quiet { toast = ok ? "Added \(s.name)" : "Already on the list" }
    }
}

private struct OverlandRow: View {
    @Bindable var item: OverlandItem
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var app
    @Query private var wish: [WishItem]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: $item.packed).labelsHidden()
                #if os(macOS)
                .toggleStyle(.checkbox)
                #endif
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).strikethrough(item.packed, color: .secondary)
                HStack(spacing: 6) {
                    if let g = Library.shared.group(item.group) {
                        Button(g.label) { app.openGroup = g.code }.buttonStyle(.borderless)
                    }
                    if !item.partNumber.isEmpty { Text(item.partNumber).monospaced() }
                    if !item.note.isEmpty { Text(item.note) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Stepper("×\(item.qty)", value: $item.qty, in: 1...99).fixedSize()
            Menu {
                if item.kind == "spare" {
                    let onWish = wish.contains { w in
                        (!item.group.isEmpty && w.group == item.group && w.name == item.name) || (!item.customId.isEmpty && w.customId == item.customId)
                    }
                    Button(onWish ? "On the wish list" : "Add to wish list", systemImage: "heart") {
                        _ = Lists.addWish(ctx, group: item.group, customId: item.customId, name: item.name,
                                          pn: item.partNumber, qty: item.qty, priority: "Trip spare", note: item.note)
                    }
                    .disabled(onWish)
                }
                Button("Remove", systemImage: "trash", role: .destructive) { ctx.delete(item) }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.button).buttonStyle(.borderless)
            .fixedSize()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Checklists

struct ChecklistsView: View {
    @Environment(\.modelContext) private var ctx
    @Query private var blobs: [StoredBlob]
    @State private var toast: String?

    private var state: ChecklistState { Blob.read("checks", as: ChecklistState.self, from: blobs) ?? ChecklistState() }

    var body: some View {
        let st = state
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Quick walk-arounds before a trip or a day off-road. Tick as you go; “Finish” records the date and clears the ticks for next time.")
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(Library.shared.checks) { c in
                        let ticked = c.items.indices.filter { st.ticks["\(c.key):\($0)"] == true }.count
                        Card(title: c.name, systemImage: "checklist") {
                            Text(c.why).font(.caption).foregroundStyle(.secondary)
                            ProgressBar(fraction: Double(ticked) / Double(max(1, c.items.count)), color: .green)
                            ForEach(c.items.indices, id: \.self) { i in
                                let key = "\(c.key):\(i)"
                                Toggle(isOn: Binding(get: { st.ticks[key] == true }, set: { set(key, $0) })) {
                                    Text(c.items[i]).font(.callout)
                                }
                                #if os(macOS)
                                .toggleStyle(.checkbox)
                                #endif
                            }
                            HStack {
                                if let d = Day.parse(st.done[c.key]) {
                                    Text("Last done \(d.dayText)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Finish") { finish(c) }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(ticked == 0)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Checklists")
        .toast($toast)
    }

    private func set(_ key: String, _ on: Bool) {
        var s = state
        s.ticks[key] = on ? true : nil
        Blob.write("checks", s, blobs: blobs, ctx: ctx)
    }

    private func finish(_ c: Checklist) {
        var s = state
        for i in c.items.indices { s.ticks["\(c.key):\(i)"] = nil }
        s.done[c.key] = Day.string(.now)
        Blob.write("checks", s, blobs: blobs, ctx: ctx)
        toast = "\(c.name) done"
    }
}
