import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Offers found by "Research now" on the web page (stored as StoredBlob "research/<key>").
struct Research: Decodable {
    struct Offer: Decodable, Hashable {
        var seller: String?
        var country: String?
        var cur: String?
        var price: Double?
        var eu: Bool?
        var grade: String?
        var kind: String?
        var item: String?
        var stock: String?
        var ship: String?
        var shipEur: Double?
        var weight: String?
        var notes: String?
        var url: String?
        var found: String?

        var euro: Double? { price.map { $0 * (fxToEuro[cur ?? "EUR"] ?? 1) } }
        var landed: Double? {
            guard let e = euro else { return nil }
            let ship = shipEur ?? 0
            return eu == true ? e + ship : (e + ship) * 1.21 + 15
        }
        var gradeLabel: (String, Color) {
            let g = grade ?? "", k = (kind ?? "") + " " + (item ?? "")
            if g.range(of: "^(original|oem|genuine)", options: [.regularExpression, .caseInsensitive]) != nil { return ("Original · genuine Toyota", .green) }
            if g.localizedCaseInsensitiveContains("supplier") { return ("OE supplier · same maker, own brand", .accentColor) }
            if g.localizedCaseInsensitiveContains("after") { return ("Aftermarket", .gray) }
            if k.localizedCaseInsensitiveContains("genuine") { return ("Original · genuine Toyota", .green) }
            if k.range(of: "OEM maker|OE supplier|OEM supplier", options: [.regularExpression, .caseInsensitive]) != nil { return ("OE supplier · same maker, own brand", .accentColor) }
            return ("Aftermarket", .gray)
        }
        var isOriginal: Bool { gradeLabel.0.hasPrefix("Original") }
    }
    var options: [Offer]?
    var summary: String?
    var updated: String?
}

func normPn(_ s: String) -> String { s.uppercased().filter { ($0.isLetter && $0.isASCII) || $0.isNumber } }

extension WishItem {
    var researchKeys: [String] {
        let n = normPn(partNumber)
        return [n.count >= 5 ? n : "w_" + uid, n]
    }
}

struct WishListView: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var ctx
    @Query(sort: \WishItem.added) private var wish: [WishItem]
    @Query private var custom: [CustomPart]
    @Query private var blobs: [StoredBlob]

    @State private var adding = false
    @State private var exporting = false
    @State private var csv: JSONFile?

    private func research(_ w: WishItem) -> Research? {
        for k in w.researchKeys where !k.isEmpty {
            if let r = Blob.read("research/" + k, as: Research.self, from: blobs) { return r }
        }
        return nil
    }

    var body: some View {
        let open = wish.filter { $0.status != "fitted" }
        let done = wish.filter { $0.status == "fitted" }
        let est = open.reduce(0.0) { sum, w in
            let o = research(w)?.options?.first { $0.price != nil }
            return sum + (o?.euro ?? 0) * Double(max(1, w.qty))
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Parts you picked from the catalog or the spares list. “Find & buy” shows the best researched offers with an estimated landed cost in the Netherlands, plus direct searches by part number and by Land Cruiser 80 / J80 / HDJ80 name.")
                    .foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Card { Stat(label: "Open items", value: "\(open.count)", detail: "\(open.filter { $0.status == "research" }.count) waiting for research") }
                    Card { Stat(label: "Cheapest researched", value: est > 0 ? est.euro0 : "—", detail: "parts only, before transport") }
                    Card { Stat(label: "Fitted", value: "\(done.count)", detail: "log the work in Work done") }
                }
                if wish.isEmpty {
                    EmptyState(title: "Your wish list is empty", systemImage: "heart",
                               message: "Pick groups in the parts catalog or add items from the overland spares.")
                }
                ForEach(open) { w in WishCard(item: w, research: research(w), custom: custom.first { $0.uid == w.customId }) }
                if !done.isEmpty {
                    Text("Fitted").font(.title3.weight(.semibold)).padding(.top, 8)
                    ForEach(done) { w in WishCard(item: w, research: research(w), custom: custom.first { $0.uid == w.customId }) }
                }
                Text("Rates used: 1 USD ≈ €0.86, 1 GBP ≈ €1.14, 1 AUD ≈ €0.56, 1 CAD ≈ €0.62. Shipments from outside the EU pay 21% Dutch VAT on goods plus transport, and the carrier adds about €15 handling. “Research now” runs on the LATOYA Garage web page; its results arrive here through a backup import.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Wish list")
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Button("Add a part", systemImage: "plus.circle") { adding = true }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Export CSV", systemImage: "tablecells") {
                    csv = JSONFile(data: Data(csvText().utf8))
                    exporting = true
                }
                .disabled(wish.isEmpty)
            }
        }
        .sheet(isPresented: $adding) { AddWishSheet() }
        .fileExporter(isPresented: $exporting, document: csv, contentType: .commaSeparatedText,
                      defaultFilename: "LATOYA wish list \(Day.string(.now)).csv") { _ in }
    }

    private func csvText() -> String {
        var rows = [["Name", "Group", "Part number", "Qty", "Priority", "Status", "Quality", "Note"]]
        for w in wish {
            rows.append([w.name, w.group, w.partNumber, String(w.qty), w.priority, w.status, w.quality, w.note])
        }
        return csvOf(rows)
    }
}

/// Excel-friendly CSV (UTF-8 with BOM, every field quoted).
func csvOf(_ rows: [[String]]) -> String {
    "\u{FEFF}" + rows.map { r in r.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",") }
        .joined(separator: "\n")
}

private struct WishCard: View {
    @Bindable var item: WishItem
    let research: Research?
    let custom: CustomPart?

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var ctx
    @State private var showOffers = false
    @State private var newTerm = ""
    @State private var qtyText = ""

    private let statuses = ["want", "research", "ordered", "fitted"]
    private func statusLabel(_ s: String) -> String {
        ["want": "Wanted", "research": "Research", "ordered": "Ordered", "fitted": "Fitted"][s] ?? s
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).font(.headline)
                    HStack(spacing: 6) {
                        if let g = Library.shared.group(item.group) {
                            Button(g.label) { app.openGroup = g.code }.buttonStyle(.borderless)
                        } else if let c = custom {
                            Text("Custom · \(c.category)")
                        } else {
                            Text("Own entry")
                        }
                        if !item.partNumber.isEmpty { Text("· " + item.partNumber).monospaced() }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Status", selection: $item.status) {
                    ForEach(statuses, id: \.self) { Text(statusLabel($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 360)
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    TextField("Part number", text: $item.partNumber).textFieldStyle(.roundedBorder)
                    TextField("Qty", text: Binding(get: { String(item.qty) }, set: { item.qty = max(1, parseMiles($0) ?? 1) }))
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 70)
                    Picker("Quality", selection: $item.quality) {
                        ForEach(["Any", "Original only", "Aftermarket ok"], id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    Picker("Priority", selection: $item.priority) {
                        ForEach(["High", "Normal", "Trip spare", "Someday"], id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
                GridRow {
                    TextField("Note", text: $item.note).textFieldStyle(.roundedBorder).gridCellColumns(4)
                }
            }

            HStack {
                Button(showOffers ? "Hide offers" : "Find & buy") { showOffers.toggle() }
                    .buttonStyle(.borderedProminent)
                if let n = research?.options?.count, n > 0 {
                    Pill(text: "\(n) offer\(n == 1 ? "" : "s") researched" + (Day.parse(research?.updated).map { " " + $0.dayText } ?? ""), color: .green)
                } else if item.status == "research" {
                    Pill(text: "Waiting for research", color: .orange)
                }
                Spacer()
                Button("Remove", role: .destructive) { ctx.delete(item) }.controlSize(.small)
            }

            if showOffers { offers }
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private var offers: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let opts = research?.options, !opts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(Array(opts.prefix(3).indices), id: \.self) { i in offerCard(opts[i], rank: i + 1) }
                    }
                }
                if let s = research?.summary, !s.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary) }
            } else {
                Text("No researched offers yet. The links below search the main shops.").font(.callout).foregroundStyle(.secondary)
            }

            Text("SEARCH TERMS").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            FlowLayout(spacing: 6) {
                ForEach(item.terms, id: \.self) { t in
                    HStack(spacing: 4) {
                        Text(withYear(t)).font(.caption.monospaced())
                        Button { item.terms = item.terms.filter { $0 != t } } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain).font(.caption2)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
                ForEach(autoTerms, id: \.self) { t in
                    Text(t).font(.caption.monospaced()).foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.1), in: Capsule())
                }
            }
            HStack {
                TextField("Add your own search term, e.g. Koyo bearing HDJ80", text: $newTerm)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addTerm)
                Button("Add term", action: addTerm).disabled(newTerm.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .frame(maxWidth: 520)

            if let c = custom, !c.linkList.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(c.linkList.indices, id: \.self) { i in
                        let l = c.linkList[i]
                        Link((l.label.isEmpty ? l.url.host() ?? "Link" : l.label) + " ↗", destination: l.url)
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
            }
            if !item.terms.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(item.terms, id: \.self) { t in
                        if let u = URL(string: "https://www.google.com/search?tbm=shop&q=" + (withYear(t).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? t)) {
                            Link(withYear(t) + " ↗", destination: u).buttonStyle(.bordered).controlSize(.small)
                        }
                    }
                }
            }
            let links = Library.shared.shopLinks(name: item.name, pn: item.partNumber)
            ForEach(["Specialists", "eBay", "Other"], id: \.self) { group in
                HStack(alignment: .firstTextBaseline) {
                    Text(group.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).frame(width: 80, alignment: .leading)
                    FlowLayout(spacing: 6) {
                        let mine = links.filter { $0.group == group }
                        ForEach(mine.indices, id: \.self) { i in
                            Link(mine[i].name + " ↗", destination: mine[i].url).buttonStyle(.bordered).controlSize(.small)
                        }
                    }
                }
            }
        }
    }

    private func offerCard(_ o: Research.Offer, rank: Int) -> some View {
        let g = o.gradeLabel
        let miss = (item.quality == "Original only" || item.quality == "OEM only") && !o.isOriginal
        return VStack(alignment: .leading, spacing: 6) {
            HStack { Text("#\(rank)").font(.caption.weight(.bold)).foregroundStyle(.secondary); Pill(text: g.0, color: g.1) }
            Text(o.seller ?? "").font(.subheadline.weight(.semibold))
            Text(o.country ?? "").font(.caption).foregroundStyle(.secondary)
            if let p = o.price {
                Text("\(o.cur ?? "EUR") \(numberText(p, digits: 2))").font(.title3.weight(.bold)).monospacedDigit()
                if (o.cur ?? "EUR") != "EUR", let e = o.euro { Text("≈ \(e.euro)").font(.caption).foregroundStyle(.secondary) }
            } else {
                Text("Price on site").font(.title3.weight(.bold))
            }
            Group {
                if let k = o.kind { Text("Type: ").bold() + Text(k) }
                if let i = o.item { Text("Item: ").bold() + Text(i) }
                if let s = o.stock { Text("Stock: ").bold() + Text(s) }
                if let s = o.ship { Text("Transport: ").bold() + Text(s) }
                if let n = o.notes { Text("Note: ").bold() + Text(n) }
            }
            .font(.caption)
            if let l = o.landed {
                HStack { Text("Est. landed in NL"); Spacer(); Text(l.euro).bold().monospacedDigit() }
                    .font(.caption)
                    .padding(6)
                    .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                Text(o.eu == true ? "incl. est. transport" : "incl. est. transport, 21% import VAT and ~€15 customs handling")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            if let s = o.url, let u = URL(string: s) {
                Link("View listing ↗", destination: u).buttonStyle(.bordered).controlSize(.small)
            }
            if let f = Day.parse(o.found) { Text("Found \(f.dayText)").font(.caption2).foregroundStyle(.secondary) }
        }
        .padding(10)
        .frame(width: 260, alignment: .topLeading)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .opacity(miss ? 0.55 : 1)
    }

    private func withYear(_ t: String) -> String { t.contains("1997") ? t : t + " 1997" }

    private var autoTerms: [String] {
        let pn = item.partNumber.range(of: "xx", options: .caseInsensitive) == nil ? item.partNumber : ""
        let base = item.name.replacingOccurrences(of: #"\s*[×x]\d+$"#, with: "", options: .regularExpression)
        var t: [String] = []
        if !pn.isEmpty { t += [pn, normPn(pn)] }
        t += ["\(base) Land Cruiser 80", "\(base) HDJ80", "\(base) J80", "\(base) LC80 1HD-FT"]
        return t.map(withYear)
    }

    private func addTerm() {
        let t = newTerm.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !item.terms.contains(t) else { return }
        item.terms = item.terms + [t]
        newTerm = ""
    }
}

private struct AddWishSheet: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var group = ""
    @State private var pn = ""
    @State private var qty = "1"
    @State private var priority = "Normal"
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Part", text: $name)
                Picker("Catalog group", selection: $group) {
                    Text("—").tag("")
                    ForEach(Library.shared.groups) { g in Text(g.label).tag(g.code) }
                }
                TextField("Part number", text: $pn)
                HStack { Text("Quantity"); NumberField(title: "1", text: $qty, decimals: false) }
                Picker("Priority", selection: $priority) {
                    ForEach(["High", "Normal", "Trip spare", "Someday"], id: \.self) { Text($0).tag($0) }
                }
                TextField("Note", text: $note)
            }
            .formStyle(.grouped)
            .navigationTitle("Add a part")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        _ = Lists.addWish(ctx, group: group, name: name.trimmingCharacters(in: .whitespaces), pn: pn,
                                      qty: parseMiles(qty) ?? 1, priority: priority, note: note)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 360)
        #endif
    }
}
