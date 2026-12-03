import SwiftUI
import SwiftData

// MARK: - Photo with pins (Work done, catalog groups, custom parts)

struct MapPin: Identifiable {
    let id: String
    let label: String
    let x: Double
    let y: Double
    let color: Color
    var hot = false
    var dim = false
}

struct PhotoMap: View {
    let photo: String
    var pins: [MapPin] = []
    var onPin: ((String) -> Void)? = nil
    var onPhoto: ((Double, Double) -> Void)? = nil

    var body: some View {
        let ph = Library.shared.photo(photo)
        Image(photo.capitalized)
            .resizable()
            .aspectRatio(ph.w / ph.h, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    ZStack(alignment: .topLeading) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(coordinateSpace: .local) { loc in
                                let px = Double(loc.x / geo.size.width) * 100
                                let py = Double(loc.y / geo.size.height) * 100
                                onPhoto?(px, py)
                            }
                        ForEach(pins) { p in
                            PinDot(pin: p)
                                .position(x: geo.size.width * CGFloat(p.x / 100), y: geo.size.height * CGFloat(p.y / 100))
                                .onTapGesture { onPin?(p.id) }
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct PinDot: View {
    let pin: MapPin
    var body: some View {
        Group {
            if pin.label.isEmpty {
                Circle().stroke(.white, lineWidth: 3).background(Circle().fill(pin.color)).frame(width: 18, height: 18)
            } else {
                Text(pin.label)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Circle().fill(pin.color))
                    .overlay(Circle().stroke(.white, lineWidth: pin.hot ? 3 : 1.5))
            }
        }
        .scaleEffect(pin.hot ? 1.35 : 1)
        .opacity(pin.dim ? 0.35 : 1)
        .shadow(radius: 2)
        .animation(.snappy, value: pin.hot)
    }
}

/// A square close-up of the photo around a zone, like the catalog thumbnails on the web page.
struct ZoneThumb: View {
    let zone: String
    var zoom: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            let z = Library.shared.zone(zone)
            let ph = Library.shared.photo(z.photo)
            let w = geo.size.width * zoom
            let h = w * CGFloat(ph.h / ph.w)
            let ox = min(0, max(geo.size.width - w, geo.size.width / 2 - w * CGFloat(z.x / 100)))
            let oy = min(0, max(geo.size.height - h, geo.size.height / 2 - h * CGFloat(z.y / 100)))
            Image(z.photo.capitalized)
                .resizable()
                .frame(width: w, height: h)
                .offset(x: ox, y: oy)
        }
        .clipped()
    }
}

// MARK: - Work done

struct WorkDoneView: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var ctx
    @Query private var entries: [ServiceEntry]
    @Query private var blobs: [StoredBlob]

    @State private var photo = "front"
    @State private var year = "all"
    @State private var editPins = false
    @State private var editing: ServiceEntry?
    @State private var deleting: ServiceEntry?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var wide: Bool { sizeClass == .regular }
    #else
    private let wide = true
    #endif

    private struct Visit: Identifiable {
        let id: String
        let date: Date
        let miles: Int?
        let shop: String
        let invoice: String
        let note: String
        let total: Double?
        let entry: ServiceEntry?
        var jobs: [WorkJob]
    }

    var body: some View {
        let moves = Blob.read("pins", as: PinMoves.self, from: blobs) ?? [:]
        let all = Library.shared.workJobs(entries: entries, moves: moves)
        let years = Set(all.map { String(Calendar.current.component(.year, from: $0.date)) }).sorted()
        let vis = all.filter { year == "all" || String(Calendar.current.component(.year, from: $0.date)) == year }

        Group {
            if wide {
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { mapColumn(vis, moves: moves).padding() }
                        .frame(minWidth: 380, idealWidth: 480, maxWidth: 560)
                    Divider()
                    ScrollView { visitsColumn(vis, years: years).padding() }
                }
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        mapColumn(vis, moves: moves)
                        visitsColumn(vis, years: years)
                    }
                    .padding()
                }
            }
        }
        .navigationTitle("Work done")
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Button("Log new work", systemImage: "square.and.pencil") { app.quick = .work }
            }
        }
        .sheet(item: $editing) { EntryForm(entry: $0) }
        .confirmationDialog("Delete this work entry?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete", role: .destructive) {
                if let d = deleting { ctx.delete(d) }
                deleting = nil
            }
        }
        .onChange(of: app.hotJob) { _, id in
            if let id, let j = all.first(where: { $0.id == id }), let p = j.pins.first { photo = p.photo; year = "all" }
        }
    }

    // MARK: Map column

    @ViewBuilder
    private func mapColumn(_ vis: [WorkJob], moves: PinMoves) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Photo", selection: $photo) {
                ForEach(["front", "rear", "bay"], id: \.self) { k in
                    let n = vis.reduce(0) { $0 + $1.pins.filter { $0.photo == k }.count }
                    Text("\(Library.shared.photo(k).name) · \(n)").tag(k)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            PhotoMap(photo: photo, pins: mapPins(vis),
                     onPin: { id in app.hotJob = String(id.split(separator: ":").first ?? "") },
                     onPhoto: { x, y in movePin(to: x, y, jobs: vis, moves: moves) })

            HStack(spacing: 14) {
                legend(Color(red: 0.31, green: 0.50, blue: 0.66), "2024")
                legend(Color(red: 0.88, green: 0.48, blue: 0.12), "2025–2026")
                legend(.green, "Your log")
                Spacer()
                Toggle(editPins ? "Done moving pins" : "Move pins", isOn: $editPins)
                    .toggleStyle(.button)
                    .controlSize(.small)
            }
            .font(.caption)
            if editPins {
                Text(app.hotJob == nil ? "Select a job in the list, then click the photo where that part really sits."
                     : "Click the photo where this part really sits. The pin moves there and stays.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if photo == "bay" {
                Text("The engine-bay picture is a reference photo of another HDJ80 with the same 1HD-FT engine.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func mapPins(_ jobs: [WorkJob]) -> [MapPin] {
        var out: [MapPin] = []
        for j in jobs {
            for k in j.pins.indices where j.pins[k].photo == photo {
                let p = j.pins[k]
                out.append(MapPin(id: "\(j.id):\(k)", label: "\(j.num)", x: p.x, y: p.y, color: j.pinColor,
                                  hot: app.hotJob == j.id, dim: app.hotJob != nil && app.hotJob != j.id))
            }
        }
        return out
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 9, height: 9); Text(t) }
    }

    private func movePin(to x: Double, _ y: Double, jobs: [WorkJob], moves: PinMoves) {
        guard editPins, let id = app.hotJob, let j = jobs.first(where: { $0.id == id }),
              let k = j.pins.firstIndex(where: { $0.photo == photo }) else {
            if !editPins { app.hotJob = nil }
            return
        }
        var m = moves
        m["\(id):\(k)"] = ["x": (x * 10).rounded() / 10, "y": (y * 10).rounded() / 10]
        Blob.write("pins", m, blobs: blobs, ctx: ctx)
    }

    // MARK: Visits column

    @ViewBuilder
    private func visitsColumn(_ vis: [WorkJob], years: [String]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Every part the invoices show was renewed, pinned where it sits on LATOYA. Click a pin or a job to find its partner.")
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    Chip(title: "All years", on: year == "all") { year = "all" }
                    ForEach(years, id: \.self) { y in Chip(title: y, on: year == y) { year = y } }
                }
            }
            ForEach(visits(vis)) { v in visitCard(v) }
            if vis.isEmpty {
                EmptyState(title: "No work in this year", systemImage: "wrench.and.screwdriver", message: "Pick another year or log new work.")
            }
        }
    }

    private func visits(_ jobs: [WorkJob]) -> [Visit] {
        var map: [String: Visit] = [:]
        var order: [String] = []
        for j in jobs {
            if map[j.visitKey] == nil {
                map[j.visitKey] = Visit(id: j.visitKey, date: j.date, miles: j.miles, shop: j.shop, invoice: j.invoice,
                                        note: j.isMine ? "" : j.note, total: j.visitTotal, entry: j.entry, jobs: [])
                order.append(j.visitKey)
            }
            map[j.visitKey]?.jobs.append(j)
        }
        return order.compactMap { map[$0] }.sorted { $0.date > $1.date }
    }

    private func visitCard(_ v: Visit) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.date.dayText).font(.headline)
                    Text([v.shop, v.invoice.isEmpty ? nil : "invoice \(v.invoice)", v.note.isEmpty ? nil : v.note]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if let m = v.miles { Text(m.milesText).monospacedDigit() }
                    if let t = v.total { Text(t.euro).font(.caption).monospacedDigit().foregroundStyle(.secondary) }
                    if let e = v.entry {
                        HStack(spacing: 6) {
                            Button("Edit") { editing = e }
                            Button("Delete") { deleting = e }
                        }
                        .controlSize(.small)
                    }
                }
            }
            ForEach(v.jobs) { j in jobRow(j) }
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func jobRow(_ j: WorkJob) -> some View {
        let hot = app.hotJob == j.id
        return HStack(alignment: .top, spacing: 10) {
            Text("\(j.num)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(j.pinColor))
            VStack(alignment: .leading, spacing: 4) {
                Text(j.title).font(.subheadline.weight(.semibold))
                ForEach(j.items, id: \.self) { i in
                    Text("• " + i).font(.caption).foregroundStyle(.secondary)
                }
                if !j.advice.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Pill(text: "Hemcar advice", color: .accentColor)
                        ForEach(j.advice, id: \.self) { Text("• " + $0).font(.caption) }
                    }
                    .padding(8)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                if !j.groups.isEmpty {
                    FlowLayout(spacing: 5) {
                        ForEach(j.groups, id: \.self) { code in
                            if let g = Library.shared.group(code) {
                                Button { app.openGroup = code } label: {
                                    Text(g.label).font(.caption2.monospaced())
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(hot ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture {
            app.hotJob = hot ? nil : j.id
            if let p = j.pins.first { photo = p.photo }
        }
    }
}

// MARK: - Small shared pieces

struct Chip: View {
    let title: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(on ? Color.accentColor : Color.secondary.opacity(0.12), in: Capsule())
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

/// Wraps its children onto new lines like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { y += rowH + spacing; x = 0; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { y += rowH + spacing; x = bounds.minX; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}
