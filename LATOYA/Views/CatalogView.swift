import SwiftUI
import SwiftData

/// Adding to the wish list and the overland lists, shared by several pages.
@MainActor
enum Lists {
    @discardableResult
    static func addWish(_ ctx: ModelContext, group: String = "", customId: String = "", name: String,
                        pn: String = "", qty: Int = 1, priority: String = "Normal", note: String = "") -> WishItem {
        let w = WishItem()
        w.group = group
        w.customId = customId
        w.name = name
        w.partNumber = pn
        w.qty = max(1, qty)
        w.priority = priority
        w.note = note
        w.status = "want"
        ctx.insert(w)
        return w
    }

    static func overlandKey(group: String, customId: String, name: String) -> String {
        customId.isEmpty ? group + "|" + name.lowercased() : "c:" + customId
    }

    /// Returns false when the item is already on that list.
    @discardableResult
    static func addOverland(_ ctx: ModelContext, kind: String, group: String = "", customId: String = "",
                            name: String, pn: String = "", qty: Int = 1, note: String = "") -> Bool {
        let all = (try? ctx.fetch(FetchDescriptor<OverlandItem>())) ?? []
        let key = overlandKey(group: group, customId: customId, name: name)
        if all.contains(where: { $0.kind == kind && overlandKey(group: $0.group, customId: $0.customId, name: $0.name) == key }) {
            return false
        }
        let o = OverlandItem()
        o.kind = kind
        o.group = group
        o.customId = customId
        o.name = name
        o.partNumber = pn
        o.qty = max(1, qty)
        o.note = note
        ctx.insert(o)
        return true
    }
}

struct CatalogView: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var ctx
    @Query private var entries: [ServiceEntry]
    @Query private var wish: [WishItem]
    @Query(sort: \CustomPart.name) private var custom: [CustomPart]

    @State private var query = ""
    @State private var section = "all"
    @State private var selected: Set<String> = []
    @State private var editingCustom: CustomPart?
    @State private var addingCustom = false
    @State private var toast: String?

    private let c = Library.shared

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let jobs = c.workJobs(entries: entries, moves: [:])
        let groups = c.groups.filter { matches($0, q) }
        let customs = custom.filter { matches($0, q) }
        let cats = Set(customs.map(\.category)).sorted()

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(page: .catalog) {
                    HStack(spacing: 8) {
                        #if os(macOS)
                        SearchField(text: $query, prompt: "Name, group code or part number")
                            .frame(width: 260)
                        #endif
                        Button("Add custom part", systemImage: "star.badge.plus") { addingCustom = true }
                            .buttonStyle(.web)
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Chip(title: "All", on: section == "all") { section = "all" }
                        ForEach(c.sections) { s in Chip(title: s.name, on: section == s.id) { section = s.id } }
                        Chip(title: custom.isEmpty ? "Custom" : "Custom \(custom.count)", on: section == "custom") { section = "custom" }
                    }
                }

                ForEach(cats, id: \.self) { cat in
                    let list = customs.filter { $0.category == cat }
                    sectionHeader(cat.isEmpty ? "Custom" : cat, "\(list.count) custom part\(list.count == 1 ? "" : "s")", icon: "star")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], spacing: 12) {
                        ForEach(list) { p in customCard(p) }
                    }
                }
                if section == "custom" && customs.isEmpty {
                    EmptyState(title: q.isEmpty ? "No custom parts yet" : "No custom part matches",
                               systemImage: "star", message: "Add accessories, upgrades or anything outside the Toyota catalog, in categories you name yourself.")
                }

                if section != "custom" {
                    ForEach(c.sections) { s in
                        let gs = groups.filter { $0.section == s.id }
                        if !gs.isEmpty {
                            sectionHeader(s.name, "\(gs.count) groups", icon: icon(s.id))
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 12)], spacing: 12) {
                                ForEach(gs) { g in groupCard(g, jobs: jobs) }
                            }
                        }
                    }
                    if groups.isEmpty && customs.isEmpty {
                        EmptyState(title: "Nothing found", systemImage: "magnifyingglass", message: "Try a group code like 1502 or a part number.")
                    }
                }
            }
            .padding()
        }
        #if os(iOS)
        .searchable(text: $query, prompt: "Name, group code or part number")
        #endif
        .navigationTitle("Parts catalog")
        .safeAreaInset(edge: .bottom) {
            if !selected.isEmpty { selectionBar }
        }
        .sheet(isPresented: $addingCustom) { CustomPartSheet(part: nil) }
        .sheet(item: $editingCustom) { CustomPartSheet(part: $0) }
        .toast($toast)
    }

    private func matches(_ g: PartGroup, _ q: String) -> Bool {
        guard section == "all" || g.section == section else { return false }
        if q.isEmpty { return true }
        if g.name.lowercased().contains(q) || g.code.contains(q) { return true }
        let known = c.knownPN[g.code] ?? []
        return known.contains { $0.pn.lowercased().contains(q) || $0.name.lowercased().contains(q) }
    }

    private func matches(_ p: CustomPart, _ q: String) -> Bool {
        guard section == "all" || section == "custom" else { return false }
        if q.isEmpty { return true }
        let fields = [p.name, p.partNumber, p.category, p.brand, p.notes]
        return fields.contains { $0.lowercased().contains(q) }
    }

    private func icon(_ section: String) -> String {
        switch section {
        case "tool-engine-fuel": "engine.combustion"
        case "powertrain-chassis": "gearshape.2"
        case "body": "car.side"
        default: "bolt.car"
        }
    }

    private func sectionHeader(_ title: String, _ detail: String, icon: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Label(title, systemImage: icon).font(.lTitle3.weight(.semibold))
            Text(detail).foregroundStyle(Theme.muted)
        }
        .padding(.top, 6)
    }

    private func groupCard(_ g: PartGroup, jobs: [WorkJob]) -> some View {
        let renewed = jobs.filter { $0.groups.contains(g.code) }.map(\.date).max()
        let known = c.knownPN[g.code]?.count ?? 0
        let onWish = wish.contains { $0.group == g.code }
        let isSel = selected.contains(g.code)
        return VStack(alignment: .leading, spacing: 0) {
            ZoneThumb(zone: g.zone)
                .frame(height: 96)
                .overlay(alignment: .topTrailing) {
                    Button {
                        if isSel { selected.remove(g.code) } else { selected.insert(g.code) }
                    } label: {
                        Image(systemName: isSel ? "checkmark.circle.fill" : "circle")
                            .font(.lTitle3)
                            .foregroundStyle(isSel ? Color.accentColor : .white)
                            .shadow(radius: 2)
                    }
                    .buttonStyle(.plain)
                    .padding(6)
                    .help("Select")
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(g.code).font(Theme.mono(12)).foregroundStyle(Theme.muted)
                Text(g.name).font(.lSubheadline.weight(.medium)).lineLimit(2, reservesSpace: true)
                FlowLayout(spacing: 4) {
                    if let r = renewed { Pill(text: "Renewed \(Calendar.current.component(.year, from: r))", color: Theme.ok) }
                    if known > 0 { Pill(text: "\(known) part no.", color: Theme.accent) }
                    if onWish { Pill(text: "On wish list", color: Theme.warn) }
                }
            }
            .padding(10)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSel ? Color.accentColor : .clear, lineWidth: 2))
        .contentShape(Rectangle())
        .onTapGesture { app.openGroup = g.code }
    }

    private func customCard(_ p: CustomPart) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZoneThumb(zone: p.zone.isEmpty ? "cabin" : p.zone).frame(height: 96)
            VStack(alignment: .leading, spacing: 4) {
                Text(p.partNumber.isEmpty ? "custom" : p.partNumber).font(Theme.mono(12)).foregroundStyle(Theme.muted)
                Text(p.name).font(.lSubheadline.weight(.medium)).lineLimit(2, reservesSpace: true)
                FlowLayout(spacing: 4) {
                    if !p.brand.isEmpty { Pill(text: p.brand, color: Theme.muted) }
                    if !p.linkList.isEmpty { Pill(text: "\(p.linkList.count) link\(p.linkList.count == 1 ? "" : "s")", color: Theme.accent) }
                    if wish.contains(where: { $0.customId == p.uid }) { Pill(text: "On wish list", color: Theme.warn) }
                }
            }
            .padding(10)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
        .contentShape(Rectangle())
        .onTapGesture { editingCustom = p }
    }

    private var selectionBar: some View {
        HStack {
            Text("\(selected.count) group\(selected.count == 1 ? "" : "s") selected").font(.lHeadline)
            Text(selected.sorted().prefix(4).compactMap { c.group($0)?.name }.joined(separator: ", "))
                .lineLimit(1).foregroundStyle(Theme.muted)
            Spacer()
            Button("Clear") { selected.removeAll() }
            Button("Add to spare parts") {
                var n = 0
                for code in selected.sorted() {
                    if let g = c.group(code), Lists.addOverland(ctx, kind: "spare", group: code, name: g.name) { n += 1 }
                }
                selected.removeAll()
                toast = "Added \(n) to spare parts"
            }
            Button("Add to wish list") {
                let n = selected.count
                for code in selected.sorted() { if let g = c.group(code) { Lists.addWish(ctx, group: code, name: g.name) } }
                selected.removeAll()
                toast = "Added \(n) to wish list"
            }
            .buttonStyle(.webPrimary)
        }
        .padding(12)
        .background(.bar)
    }
}

// MARK: - One parts group

struct GroupSheet: View {
    let code: String
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [ServiceEntry]

    @State private var name = ""
    @State private var pn = ""
    @State private var qty = "1"
    @State private var toast: String?

    private let c = Library.shared

    var body: some View {
        NavigationStack {
          Group {
            if let g = c.group(code) {
                let z = c.zone(g.zone)
                let history = c.workJobs(entries: entries, moves: [:]).filter { $0.groups.contains(code) }.sorted { $0.date > $1.date }
                Form {
                    Section {
                        PhotoMap(photo: z.photo, pins: [MapPin(id: "loc", label: "", x: z.x, y: z.y, color: .accentColor)])
                            .listRowInsets(EdgeInsets())
                        LabeledContent("Location", value: z.name)
                        if let u = URL(string: g.url) { Link("Diagram & part numbers ↗", destination: u) }
                        if let u = URL(string: c.partsouqVin) { Link("Partsouq by VIN ↗", destination: u) }
                    } header: {
                        Text("\(g.sectionName) · group \(g.code)")
                    }

                    if let known = c.knownPN[code], !known.isEmpty {
                        Section("Part numbers on file") {
                            ForEach(known, id: \.pn) { p in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(p.pn).font(Theme.mono(14)).textSelection(.enabled)
                                        Spacer()
                                        CopyButton(text: p.pn)
                                    }
                                    Text(p.name).font(.lSubheadline)
                                    Text(p.src).font(.lCaption).foregroundStyle(Theme.muted)
                                    HStack {
                                        Button("Add to wish list") {
                                            Lists.addWish(ctx, group: code, name: p.name, pn: p.pn)
                                            toast = "Added to wish list"
                                        }
                                        Button("Add to spare parts") {
                                            toast = Lists.addOverland(ctx, kind: "spare", group: code, name: p.name, pn: p.pn)
                                                ? "Added to spare parts" : "Already on spare parts"
                                        }
                                    }
                                    .buttonStyle(.web)
                                    .controlSize(.small)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    Section("Add from this group") {
                        TextField("Part description", text: $name)
                        TextField("Part number (from the diagram)", text: $pn)
                        HStack { Text("Quantity"); NumberField(title: "1", text: $qty, decimals: false) }
                        HStack {
                            Button("Add to wish list") {
                                Lists.addWish(ctx, group: code, name: name.isEmpty ? g.name : name, pn: pn, qty: parseMiles(qty) ?? 1)
                                toast = "Added to wish list"
                            }
                            .buttonStyle(.webPrimary)
                            Button("Add to spare parts") {
                                toast = Lists.addOverland(ctx, kind: "spare", group: code, name: name.isEmpty ? g.name : name,
                                                          pn: pn, qty: parseMiles(qty) ?? 1) ? "Added to spare parts" : "Already on spare parts"
                            }
                            .buttonStyle(.web)
                        }
                    }

                    Section("History on this car") {
                        if history.isEmpty {
                            Text("Nothing from this group appears on your invoices.").foregroundStyle(Theme.muted)
                        }
                        ForEach(history) { j in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(j.title).font(.lSubheadline.weight(.medium))
                                    Text("\(j.date.dayText) · \(j.shop)").font(.lCaption).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                if let m = j.miles { Text(m.milesText).font(.lCaption).monospacedDigit().foregroundStyle(Theme.muted) }
                            }
                        }
                    }
                }
                .formStyle(.grouped)
                .navigationTitle(g.name)
                .onAppear { if name.isEmpty { name = g.name } }
            } else {
                Text("Unknown group \(code)")
            }
          }
          .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .toast($toast)
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 680)
        #endif
    }
}

// MARK: - Custom parts

struct CustomPartSheet: View {
    let part: CustomPart?
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var all: [CustomPart]

    @State private var name = ""
    @State private var brand = ""
    @State private var category = ""
    @State private var zone = "cabin"
    @State private var pn = ""
    @State private var notes = ""
    @State private var links = ""
    @State private var loaded = false
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ZoneThumb(zone: zone).frame(height: 140).listRowInsets(EdgeInsets())
                    TextField("Name", text: $name)
                    TextField("Brand", text: $brand)
                    TextField("Category, e.g. Overland gear", text: $category)
                    let cats = Set(all.map(\.category)).filter { !$0.isEmpty && $0 != category }.sorted()
                    if !cats.isEmpty {
                        FlowLayout(spacing: 5) {
                            ForEach(cats, id: \.self) { c in
                                Button(c) { category = c }.buttonStyle(.web).controlSize(.mini)
                            }
                        }
                    }
                    ZonePicker(zone: $zone)
                    TextField("Part number", text: $pn)
                }
                Section {
                    TextField("label | https://…", text: $links, axis: .vertical).lineLimit(2...8)
                } header: {
                    Text("Links, one per line")
                } footer: {
                    Text("Write a label before a | if you like, e.g. “Royalfab | https://royalfab.co.uk/…”.")
                }
                if let part, !part.linkList.isEmpty {
                    Section("Open") {
                        let list = part.linkList
                        ForEach(list.indices, id: \.self) { i in
                            Link((list[i].label.isEmpty ? list[i].url.host() ?? "Link" : list[i].label) + " ↗",
                                 destination: list[i].url)
                        }
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...10)
                }
                if let part {
                    Section {
                        Button("Add to wish list") {
                            Lists.addWish(ctx, customId: part.uid, name: part.name, pn: part.partNumber)
                            toast = "Added to wish list"
                        }
                        Button("Add to overland gear") {
                            toast = Lists.addOverland(ctx, kind: "gear", customId: part.uid, name: part.name, pn: part.partNumber)
                                ? "Added to overland gear" : "Already on overland gear"
                        }
                        Button("Delete custom part", role: .destructive) {
                            ctx.delete(part)
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(part == nil ? "Add custom part" : "Custom part")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let p = part {
                    name = p.name; brand = p.brand; category = p.category; zone = p.zone.isEmpty ? "cabin" : p.zone
                    pn = p.partNumber; notes = p.notes; links = p.links
                }
            }
        }
        .toast($toast)
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 620)
        #endif
    }

    private func save() {
        let p = part ?? CustomPart()
        p.name = name.trimmingCharacters(in: .whitespaces)
        p.brand = brand
        p.category = category.trimmingCharacters(in: .whitespaces).isEmpty ? "Custom" : category.trimmingCharacters(in: .whitespaces)
        p.zone = zone
        p.partNumber = pn
        p.notes = notes
        p.links = links.split(separator: "\n").map { line -> String in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.contains("|") ? t.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "|") : "|" + t
        }.filter { $0 != "|" }.joined(separator: "\n")
        if part == nil { ctx.insert(p) }
        dismiss()
    }
}
