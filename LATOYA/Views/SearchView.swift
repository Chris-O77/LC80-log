import SwiftUI
import SwiftData

/// ⌘K: one box that finds pages, actions, work done, catalog groups,
/// your lists, partners, snags and facts.
struct SearchView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]
    @Query private var overrides: [IntervalOverride]
    @Query private var snags: [Snag]
    @Query private var wish: [WishItem]
    @Query private var custom: [CustomPart]
    @Query private var overland: [OverlandItem]
    @Query private var partners: [Partner]
    @Query private var blobs: [StoredBlob]

    @State private var query = ""
    @FocusState private var focused: Bool

    private struct Hit: Identifiable {
        let id: String
        let kind: String
        let title: String
        let detail: String
        let go: () -> Void
    }

    private var index: [Hit] {
        var out: [Hit] = []
        let lib = Library.shared
        for g in Page.groups {
            for p in g.pages { out.append(Hit(id: "page:" + p.id, kind: "Page", title: p.title, detail: g.name) { app.go(p) }) }
        }
        out.append(Hit(id: "page:data", kind: "Page", title: Page.data.title, detail: "") { app.go(.data) })
        for q in QuickAction.allCases {
            out.append(Hit(id: "act:" + q.id, kind: "Action", title: q.title, detail: "") { app.quick = q })
        }
        let moves = Blob.read("pins", as: PinMoves.self, from: blobs) ?? [:]
        for j in lib.workJobs(entries: entries, moves: moves) {
            out.append(Hit(id: "job:" + j.id, kind: "Work", title: j.title, detail: j.date.dayText + " · " + j.items.joined(separator: ", ")) {
                app.hotJob = j.id
                app.go(.workDone)
            })
        }
        let g = Garage(entries: entries, readings: readings, fuel: fuel, overrides: overrides, snags: snags)
        for r in g.plan {
            out.append(Hit(id: "svc:" + r.item.key, kind: "Service", title: r.item.name, detail: r.info.state.label) { app.go(.planner) })
        }
        for grp in lib.groups {
            let pns = lib.knownPN[grp.code]?.map(\.pn).joined(separator: " ") ?? ""
            out.append(Hit(id: "grp:" + grp.code, kind: "Catalog", title: grp.name,
                           detail: [grp.code, grp.sectionName, pns].filter { !$0.isEmpty }.joined(separator: " · ")) {
                app.openGroup = grp.code
            })
        }
        for c in custom {
            out.append(Hit(id: "cus:" + c.uid, kind: "Custom", title: c.name,
                           detail: [c.category, c.brand, c.partNumber].filter { !$0.isEmpty }.joined(separator: " · ")) { app.go(.catalog) })
        }
        for w in wish {
            out.append(Hit(id: "wish:" + w.uid, kind: "Wish list", title: w.name,
                           detail: [w.partNumber, w.status, w.note].filter { !$0.isEmpty }.joined(separator: " · ")) { app.go(.wishlist) })
        }
        for o in overland {
            out.append(Hit(id: "ovl:" + o.uid, kind: "Overland", title: o.name, detail: o.kind == "spare" ? "Spare part" : "Gear") { app.go(.overland) })
        }
        for p in partners {
            out.append(Hit(id: "prt:" + p.uid, kind: "Partner", title: p.name,
                           detail: [p.kind, p.city].filter { !$0.isEmpty }.joined(separator: " · ")) { app.go(.partners) })
        }
        for s in snags {
            out.append(Hit(id: "snag:" + s.uid, kind: "Snag", title: s.title, detail: s.isFixed ? "Fixed" : "Open") { app.go(.snags) })
        }
        for (i, f) in lib.facts.enumerated() {
            out.append(Hit(id: "fact:\(i)", kind: "Fact", title: f.title, detail: f.body) {
                app.spotFact = i
                app.go(.facts)
            })
        }
        return out
    }

    private var hits: [Hit] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let all = index
        if words.isEmpty { return all.filter { $0.kind == "Page" || $0.kind == "Action" } }
        return Array(all.filter { h in
            let hay = (h.title + " " + h.detail + " " + h.kind).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }.prefix(40))
    }

    var body: some View {
        let results = hits
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField("Search parts, group codes, work, garages, facts…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.lTitle3)
                    .focused($focused)
                    .onSubmit { if let h = results.first { open(h) } }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless)
                }
            }
            .padding(14)
            Divider()
            if results.isEmpty {
                ContentUnavailableView("Nothing matches “\(query)”", systemImage: "magnifyingglass",
                                       description: Text("Try a part name, a group code such as 4705, or a garage."))
                    .frame(maxHeight: .infinity)
            } else {
                List(results) { h in
                    Button { open(h) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(h.kind.uppercased())
                                .font(.lCaption2.weight(.bold))
                                .foregroundStyle(Theme.muted)
                                .frame(width: 74, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.title)
                                if !h.detail.isEmpty { Text(h.detail).font(.lCaption).foregroundStyle(Theme.muted).lineLimit(1) }
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
            }
            Divider()
            HStack {
                Text("Return opens the first result · Esc closes").font(.lCaption).foregroundStyle(Theme.muted)
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(10)
        }
        #if os(macOS)
        .frame(width: 620, height: 520)
        #endif
        .onAppear { focused = true }
    }

    private func open(_ h: Hit) {
        dismiss()
        // Let the sheet close before another one (catalog group, quick add) opens.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            h.go()
        }
    }
}
