import SwiftUI
import SwiftData
import Charts

struct TiresView: View {
    @Environment(\.modelContext) private var ctx
    @Query private var blobs: [StoredBlob]
    @AppStorage("power.mine") private var mine = "tb"
    @AppStorage("tires.selected") private var selectedRaw = "285/75R16\n255/85R16"
    @AppStorage("tires.custom") private var customRaw = ""
    @AppStorage("tires.drivetrain") private var drivetrainRaw = ""

    @State private var editingCurrent = false
    @State private var newSize = ""
    @State private var toast: String?

    private static let palette: [Color] = [
        Color(red: 0.42, green: 0.47, blue: 0.52), Color(red: 0.72, green: 0.40, blue: 0.10),
        Color(red: 0.12, green: 0.44, blue: 0.55), Color(red: 0.45, green: 0.30, blue: 0.60),
    ]

    private var current: CurrentTyres { Blob.read("tires", as: CurrentTyres.self, from: blobs) ?? CurrentTyres() }
    private var selected: [String] { selectedRaw.split(separator: "\n").map(String.init) }
    private var custom: [String] { customRaw.split(separator: "\n").map(String.init) }
    private var drivetrain: Drivetrain {
        (try? JSONDecoder().decode(Drivetrain.self, from: Data(drivetrainRaw.utf8))) ?? Drivetrain()
    }
    private func saveDrivetrain(_ d: Drivetrain) {
        drivetrainRaw = (try? JSONEncoder().encode(d)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    private var presets: [TyrePreset] {
        var seen = Set<String>()
        return (Library.shared.tyrePresets + custom.map { TyrePreset(size: $0, note: "Your size") }).filter { seen.insert($0.size).inserted }
    }

    private var calcs: [TyreCalc] {
        let cur = current
        let base = TyreGeometry(cur.size) ?? TyreGeometry("275/70R16")!
        let engine = Library.shared.power.first { $0.key == mine } ?? Library.shared.power[0]
        let sizes = ([cur.size] + selected.filter { $0 != cur.size }).compactMap(TyreGeometry.init).prefix(4)
        var seen = Set<String>()
        return sizes.filter { seen.insert($0.size).inserted }
            .map { TyreCalc(geo: $0, base: base, dt: drivetrain, engine: engine) }
    }

    private func color(_ i: Int) -> Color { Self.palette[i % Self.palette.count] }

    var body: some View {
        let cs = calcs
        let maxD = cs.map(\.geo.diameter).max() ?? 1
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("What another tire size does to LATOYA: road speed, revs on the motorway, pulling force at the wheels, crawl speed off-road and the speedometer. Everything is compared with the tires on the truck now.")
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    if let now = cs.first { currentCard(now, maxD: maxD) }
                    compareCard
                }

                Card(title: "To scale", systemImage: "circle.circle") {
                    HStack(alignment: .bottom, spacing: 24) {
                        ForEach(cs.indices, id: \.self) { i in
                            let c = cs[i]
                            VStack(spacing: 6) {
                                TyreSide(calc: c, color: color(i), maxD: maxD)
                                Text(c.geo.size).font(.callout.weight(.semibold))
                                Text("\(numberText(c.geo.inches, digits: 1))″ · " + (i == 0 ? "now" : signed(c.pct, "%", 1)))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 420), spacing: 16, alignment: .top)], spacing: 16) {
                    Card(title: "Road speed in 5th gear", systemImage: "speedometer") { speedChart(cs) }
                    Card(title: "Pulling force at the wheels", systemImage: "arrow.right.to.line") { forceChart(cs) }
                    Card(title: "Crawl speed at idle, 1st gear low range", systemImage: "tortoise") {
                        barChart(cs, value: \.crawl, text: { "\(numberText($0, digits: 2)) km/h" }, domain: 0...max(4, (cs.map(\.crawl).max() ?? 4) + 0.5))
                    }
                    Card(title: "Real speed when the speedometer shows 100", systemImage: "gauge.with.needle") {
                        barChart(cs, value: \.speedoAt100, text: { "\(numberText($0, digits: 1)) km/h" }, domain: 90...112)
                    }
                }

                Card(title: "Comparison", systemImage: "tablecells") { table(cs) }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    Card(title: "Before you change size", systemImage: "exclamationmark.bubble") {
                        note("Speedometer.", "EU rules (ECE R39) don't allow the speedometer to show less than your real speed. Taller tires make it read low, so recalibrate it or have it checked at the APK.")
                        note("Load and speed index.", "Keep at least the load index on your registration. Check the size with the RDW or your APK garage.")
                        note("Spare wheel.", "The rear carrier and the spare must take the new size too.")
                        note("Gearing.", "Above about 33 inch, 5th gear gets tall for the 1HD-FT on hills; a diff regear (4.30 or 4.56) gives back pull and crawl.")
                        note("Narrow and tall", "(255/85) works well in sand and mud on the Africa route and is easy to find on 16-inch rims.")
                    }
                    drivetrainCard
                }
            }
            .padding()
        }
        .navigationTitle("Tires")
        .sheet(isPresented: $editingCurrent) { CurrentTyresForm(initial: current) { Blob.write("tires", $0, blobs: blobs, ctx: ctx) } }
        .toast($toast)
    }

    // MARK: cards

    private func currentCard(_ c: TyreCalc, maxD: Double) -> some View {
        let cur = current
        return Card(title: "On LATOYA now", systemImage: "car.side") {
            HStack(alignment: .top, spacing: 16) {
                TyreSide(calc: c, color: color(0), maxD: maxD, height: 120)
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                    GridRow { Text("Size").foregroundStyle(.secondary); Text(c.geo.size).bold() }
                    GridRow { Text("Tire").foregroundStyle(.secondary); Text(cur.brand.isEmpty ? "—" : cur.brand) }
                    GridRow { Text("Diameter").foregroundStyle(.secondary); Text("\(Int(c.geo.diameter.rounded())) mm · \(numberText(c.geo.inches, digits: 1))″") }
                    GridRow { Text("Width").foregroundStyle(.secondary); Text("\(Int(c.geo.width)) mm · sidewall \(Int(c.geo.sidewall.rounded())) mm") }
                    if let d = Day.parse(cur.fitted) { GridRow { Text("Fitted").foregroundStyle(.secondary); Text(d.dayText) } }
                    if !cur.note.isEmpty { GridRow { Text("Note").foregroundStyle(.secondary); Text(cur.note).foregroundStyle(.secondary) } }
                }
                .font(.callout)
            }
            HStack {
                Text("Factory size for the HDJ80 VX: 275/70 R16 on 16-inch rims.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Edit") { editingCurrent = true }
            }
        }
    }

    private var compareCard: some View {
        let cur = current.size
        let sel = selected
        return Card(title: "Compare with", systemImage: "square.stack.3d.up") {
            Text("Pick up to three sizes. They're drawn to scale next to your current tire.").font(.caption).foregroundStyle(.secondary)
            ForEach(presets.filter { $0.size != cur }, id: \.size) { t in
                let on = sel.contains(t.size)
                Toggle(isOn: Binding(get: { on }, set: { setSelected(t.size, $0) })) {
                    HStack {
                        Text(t.size).monospaced()
                        if let g = TyreGeometry(t.size) { Text("\(numberText(g.inches, digits: 1))″").foregroundStyle(.secondary) }
                        Text("· " + t.note).foregroundStyle(.secondary)
                        if custom.contains(t.size) {
                            Button { removeCustom(t.size) } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless)
                        }
                    }
                    .font(.callout)
                }
                #if os(macOS)
                .toggleStyle(.checkbox)
                #endif
                .disabled(!on && sel.filter { $0 != cur }.count >= 3)
            }
            HStack {
                TextField("Another size, e.g. 265/75R16", text: $newSize).textFieldStyle(.roundedBorder).onSubmit(addSize)
                Button("Add size", action: addSize).disabled(TyreGeometry(newSize) == nil)
            }
        }
    }

    private var drivetrainCard: some View {
        let dt = drivetrain
        func field(_ label: String, _ value: Double, _ set: @escaping (inout Drivetrain, Double) -> Void) -> some View {
            HStack {
                Text(label).foregroundStyle(.secondary)
                Spacer()
                TextField(label, value: Binding(get: { value }, set: { v in var d = drivetrain; set(&d, v); saveDrivetrain(d) }),
                          format: .number.precision(.fractionLength(0...3)))
                    .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).frame(width: 90)
            }
            .font(.callout)
        }
        return Card(title: "Drivetrain used for the sums", systemImage: "gearshape.2") {
            Text("Defaults for the HDJ80 with the H151F 5-speed. Check them in your handbook or ask 4x4 Centrum Ermelo; change any value and every chart updates.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 6) {
                ForEach(dt.gears.indices, id: \.self) { i in
                    field("Gear \(i + 1)", dt.gears[i]) { d, v in d.gears[i] = v }
                }
                field("Reverse", dt.reverse) { $0.reverse = $1 }
                field("Transfer high", dt.high) { $0.high = $1 }
                field("Transfer low", dt.low) { $0.low = $1 }
                field("Final drive", dt.diff) { $0.diff = $1 }
                field("Idle rpm", dt.idle) { $0.idle = $1 }
                field("Efficiency", dt.efficiency) { $0.efficiency = $1 }
            }
            Button("Reset to HDJ80 defaults") { drivetrainRaw = "" }
                .disabled(dt == Drivetrain())
        }
    }

    // MARK: charts

    private struct XY: Identifiable { let size: String; let x: Double; let y: Double; var id: String { "\(size)-\(x)" } }

    private func speedChart(_ cs: [TyreCalc]) -> some View {
        let g5 = drivetrain.gears[4]
        let pts = cs.flatMap { c in [1000.0, 4000.0].map { XY(size: c.geo.size, x: $0, y: c.speed(rpm: $0, gear: g5)) } }
        return VStack(alignment: .leading) {
            Chart {
                ForEach(pts) { p in
                    LineMark(x: .value("rpm", p.x), y: .value("km/h", p.y), series: .value("Size", p.size))
                        .foregroundStyle(by: .value("Size", p.size))
                }
                ForEach(cs) { c in
                    PointMark(x: .value("rpm", c.rpm100), y: .value("km/h", 100.0))
                        .foregroundStyle(by: .value("Size", c.geo.size))
                }
                RuleMark(y: .value("100", 100.0)).foregroundStyle(.secondary.opacity(0.4)).lineStyle(StrokeStyle(dash: [3, 3]))
                RuleMark(y: .value("130", 130.0)).foregroundStyle(.secondary.opacity(0.4)).lineStyle(StrokeStyle(dash: [3, 3]))
            }
            .chartForegroundStyleScale(domain: cs.map(\.geo.size), range: cs.indices.map(color))
            .chartXScale(domain: 1000...4000)
            .chartYScale(domain: 0...200)
            .chartXAxisLabel("engine speed in 5th gear (rpm)")
            .chartYAxisLabel("km/h")
            .frame(height: 240)
            Text("Dots mark 100 km/h. Taller tires give a lower rpm at the same speed.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func forceChart(_ cs: [TyreCalc]) -> some View {
        let hi = drivetrain.high
        let pts = cs.flatMap { c in
            stride(from: 3.0, through: 180.0, by: 1).compactMap { v -> XY? in
                let f = c.force(kmh: v, range: hi)
                return f > 0 ? XY(size: c.geo.size, x: v, y: f / 1000) : nil
            }
        }
        return VStack(alignment: .leading) {
            Chart(pts) { p in
                LineMark(x: .value("km/h", p.x), y: .value("kN", p.y), series: .value("Size", p.size))
                    .foregroundStyle(by: .value("Size", p.size))
            }
            .chartForegroundStyleScale(domain: cs.map(\.geo.size), range: cs.indices.map(color))
            .chartXScale(domain: 0...180)
            .chartXAxisLabel("road speed (km/h), high range, best gear")
            .chartYAxisLabel("kN")
            .frame(height: 240)
            Text("With the \(Library.shared.power.first { $0.key == mine }?.name ?? "chosen") engine from the Power page.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func barChart(_ cs: [TyreCalc], value: KeyPath<TyreCalc, Double>, text: @escaping (Double) -> String,
                          domain: ClosedRange<Double>) -> some View {
        Chart(cs) { c in
            BarMark(xStart: .value("from", domain.lowerBound), xEnd: .value("value", c[keyPath: value]), y: .value("Size", c.geo.size))
                .foregroundStyle(by: .value("Size", c.geo.size))
                .annotation(position: .trailing) { Text(text(c[keyPath: value])).font(.caption2).foregroundStyle(.secondary) }
        }
        .chartForegroundStyleScale(domain: cs.map(\.geo.size), range: cs.indices.map(color))
        .chartXScale(domain: domain)
        .chartLegend(.hidden)
        .frame(height: CGFloat(cs.count) * 36 + 30)
    }

    private func table(_ cs: [TyreCalc]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
            GridRow {
                Text("")
                ForEach(cs.indices, id: \.self) { i in
                    Text(cs[i].geo.size + (i == 0 ? " (now)" : "")).font(.subheadline.weight(.semibold)).foregroundStyle(color(i))
                }
            }
            Divider()
            tRow(cs, "Diameter") { c, _ in "\(Int(c.geo.diameter.rounded())) mm · \(numberText(c.geo.inches, digits: 1))″" }
            tRow(cs, "Difference") { c, i in i == 0 ? "—" : signed(c.pct, "%", 1) }
            tRow(cs, "Ground clearance") { c, i in i == 0 ? "—" : signed(c.clearance, " mm", 0) }
            tRow(cs, "Width") { c, _ in "\(Int(c.geo.width)) mm" }
            tRow(cs, "Speedo shows 100, real") { c, _ in "\(numberText(c.speedoAt100, digits: 1)) km/h" }
            tRow(cs, "Rpm at 100 km/h") { c, _ in Int(c.rpm100.rounded()).formatted() }
            tRow(cs, "Rpm at 120 km/h") { c, _ in Int(c.rpm120.rounded()).formatted() }
            tRow(cs, "Top speed at 3,400 rpm") { c, _ in "\(Int(c.top.rounded())) km/h" }
            tRow(cs, "Crawl at idle") { c, _ in "\(numberText(c.crawl, digits: 2)) km/h" }
            tRow(cs, "Crawl ratio (effective)") { c, _ in numberText(c.crawlRatio, digits: 1) + ":1" }
            tRow(cs, "Max. pull, low range") { c, _ in "\(numberText(c.maxPull / 1000, digits: 1)) kN" }
            tRow(cs, "Revs per km") { c, _ in "\(Int(c.revsPerKm.rounded()))" }
            GridRow {
                Text("Fitment").foregroundStyle(.secondary)
                ForEach(cs) { c in Text(c.fitment.text).foregroundStyle(c.fitment.color) }
            }
        }
        .font(.callout)
    }

    private func tRow(_ cs: [TyreCalc], _ label: String, _ f: @escaping (TyreCalc, Int) -> String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            ForEach(cs.indices, id: \.self) { i in Text(f(cs[i], i)).monospacedDigit() }
        }
    }

    private func signed(_ v: Double, _ unit: String, _ digits: Int) -> String {
        if abs(v) < 0.05 { return "same" }
        return (v > 0 ? "+" : "") + numberText(v, digits: digits) + unit
    }

    private func note(_ head: String, _ text: String) -> some View {
        (Text(head).bold() + Text(" " + text)).font(.callout)
    }

    // MARK: actions

    private func setSelected(_ size: String, _ on: Bool) {
        var s = selected.filter { $0 != size }
        if on { s.append(size) }
        selectedRaw = s.joined(separator: "\n")
    }

    private func addSize() {
        guard let g = TyreGeometry(newSize) else { return }
        if !presets.contains(where: { $0.size == g.size }) { customRaw = (custom + [g.size]).joined(separator: "\n") }
        if selected.filter({ $0 != current.size }).count < 3 { setSelected(g.size, true) } else { toast = "Untick a size to compare this one" }
        newSize = ""
    }

    private func removeCustom(_ size: String) {
        customRaw = custom.filter { $0 != size }.joined(separator: "\n")
        setSelected(size, false)
    }
}

/// A tire seen from the side, drawn to scale against the largest in the comparison.
private struct TyreSide: View {
    let calc: TyreCalc
    let color: Color
    let maxD: Double
    var height: CGFloat = 150

    var body: some View {
        let s = height * CGFloat(calc.geo.diameter / maxD)
        let rim = s * CGFloat(calc.geo.rim * 25.4 / calc.geo.diameter)
        ZStack {
            Circle().fill(Color(white: 0.18))
            Circle().stroke(color, lineWidth: 3)
            Circle().fill(Color(white: 0.7)).frame(width: rim, height: rim)
            Circle().fill(Color(white: 0.45)).frame(width: rim * 0.3, height: rim * 0.3)
        }
        .frame(width: s, height: s)
        .frame(height: height, alignment: .bottom)
    }
}

private struct CurrentTyresForm: View {
    let initial: CurrentTyres
    let onSave: (CurrentTyres) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var t = CurrentTyres()
    @State private var hasDate = false
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form {
                TextField("Size, e.g. 275/70R16", text: $t.size)
                TextField("Brand and model", text: $t.brand)
                Toggle("Fitted date known", isOn: $hasDate)
                if hasDate { DatePicker("Fitted", selection: $date, displayedComponents: .date) }
                TextField("Note", text: $t.note, axis: .vertical).lineLimit(2...5)
            }
            .formStyle(.grouped)
            .navigationTitle("Tires on LATOYA")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var out = t
                        out.size = TyreGeometry(t.size)?.size ?? t.size
                        out.fitted = hasDate ? Day.string(date) : ""
                        onSave(out)
                        dismiss()
                    }
                    .disabled(TyreGeometry(t.size) == nil)
                }
            }
            .onAppear {
                t = initial
                if let d = Day.parse(initial.fitted) { hasDate = true; date = d }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 300)
        #endif
    }
}
