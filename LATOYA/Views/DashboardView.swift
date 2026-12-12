import SwiftUI
import SwiftData
import Charts

/// The web page's dashboard: hero photo, health ring and stat tiles, what's
/// coming up, open snags, two charts, latest work, VIN data, photos and a fact.
struct DashboardView: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL

    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]
    @Query private var overrides: [IntervalOverride]
    @Query private var snags: [Snag]
    @Query private var wish: [WishItem]
    @Query private var overland: [OverlandItem]

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var wide: Bool { sizeClass == .regular }
    #else
    private let wide = true
    #endif

    private var g: Garage {
        Garage(entries: entries, readings: readings, fuel: fuel, overrides: overrides, snags: snags)
    }

    var body: some View {
        let g = self.g
        let jobs = Library.shared.workJobs(entries: entries, moves: [:])
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero(g)
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        healthCard(g).frame(width: 330)
                        statGrid(g, columns: 3)
                    }
                } else {
                    healthCard(g)
                    statGrid(g, columns: 2)
                }
                pair({ comingUp(g) }, { openSnags(g) })
                pair({ spendChart(g) }, { odometerChart(g) })
                pair({ latestWork(jobs) }, { vehicleCard })
                pair({ photoTile("rear", title: "Rear ¾, Corsica", jobs: jobs, place: "on this photo") },
                     { photoTile("bay", title: "Under the hood", jobs: jobs, place: "on the 1HD-FT") })
                factCard
            }
            .padding(wide ? 22 : 16)
            .frame(maxWidth: 1280)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.bg)
        .navigationTitle("Dashboard")
    }

    /// Two cards side by side on a wide screen, stacked on a phone.
    @ViewBuilder
    private func pair<A: View, B: View>(@ViewBuilder _ a: () -> A, @ViewBuilder _ b: () -> B) -> some View {
        if wide {
            HStack(alignment: .top, spacing: 16) {
                a().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                b().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            a()
            b()
        }
    }

    // MARK: Hero

    private func hero(_ g: Garage) -> some View {
        let miles = g.odometer.miles
        return Color.clear
            .aspectRatio(wide ? 21.0 / 8.0 : 4.0 / 3.0, contentMode: .fit)
            .overlay {
                Image("Front").resizable().aspectRatio(contentMode: .fill)
            }
            .clipped()
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.45),
                                       .init(color: .black.opacity(0.72), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TOYOTA LAND CRUISER HDJ80R VX · BUILT 02/1997")
                        .font(Theme.sans(11.5, .bold))
                        .tracking(1.6)
                        .foregroundStyle(Theme.plate)
                    Text("LATOYA")
                        .font(Theme.display(wide ? 78 : 52, .bold, relativeTo: .largeTitle))
                        .tracking(2)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                    FlowLayout(spacing: 6) {
                        MonoChip(text: "1HD-FT 4.2 TD 24V", onDark: true)
                        MonoChip(text: "5-speed manual", onDark: true)
                        MonoChip(text: "Moonglow Pearl 1A6", onDark: true)
                        MonoChip(text: "\(miles.formatted()) mi · \(miles.kmText)", onDark: true)
                    }
                }
                .padding(wide ? 22 : 16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Health and tiles

    private func healthCard(_ g: Garage) -> some View {
        let h = g.health
        let ringColor = h.score >= 80 ? Theme.ok : h.score >= 45 ? Theme.warn : Theme.bad
        return Card(title: "Maintenance health", trailing: {
            Button("Planner") { app.go(.planner) }
        }) {
            HStack(alignment: .center, spacing: 18) {
                ZStack {
                    Circle().stroke(Theme.sunk, lineWidth: 11)
                    Circle()
                        .trim(from: 0, to: CGFloat(h.score) / 100)
                        .stroke(ringColor, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(h.score)").font(Theme.display(34, .bold)).foregroundStyle(Theme.ink)
                        Text("OF 100").font(Theme.sans(9.5, .semibold)).tracking(1).foregroundStyle(Theme.muted)
                    }
                }
                .frame(width: 112, height: 112)
                VStack(alignment: .leading, spacing: 7) {
                    legend("On schedule", h.ok, Theme.ok)
                    legend("Due soon", h.soon, Theme.warn)
                    legend("Overdue", h.due, Theme.bad)
                    legend("No record", h.unknown, Theme.line)
                    legend("Open snags", g.openSnags.count, Theme.accent)
                }
            }
            Text("Share of service items inside their interval, less points for open snags. Items without a record don't count until you log them.")
                .font(Theme.sans(12.5))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func legend(_ label: String, _ n: Int, _ c: Color) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 9, height: 9)
            Text(label).font(Theme.sans(13.5))
            Spacer(minLength: 8)
            Text("\(n)").font(Theme.sans(13.5, .semibold)).monospacedDigit()
        }
    }

    private func statGrid(_ g: Garage, columns: Int) -> some View {
        let odo = g.odometer
        let work = g.spendByYear.reduce(0) { $0 + $1.work }
        let invoices = Set(Reference.shared.history.map(\.invoice).filter { !$0.isEmpty }).count
        let points = mileagePoints(g)
        let driven = (points.last?.miles ?? 0) - (points.first?.miles ?? 0)
        let stats = FuelStats(fuel)
        let openWish = wish.filter { $0.status != "fitted" }.count
        let toPack = overland.filter { !$0.packed }.count

        var odoDetail = "miles · \(odo.miles.kmText)"
        if let d = odo.date { odoDetail += "\nread \(d.dayText)" }

        var paceValue = "—"
        var paceDetail = "needs more readings"
        if let mpd = g.milesPerDay {
            let perYear = Int((mpd * 365).rounded())
            paceValue = perYear.formatted()
            paceDetail = "miles a year · \(perYear.kmText)"
        }
        if let first = points.first?.date {
            paceDetail += "\nsince \(first.formatted(.dateTime.month(.abbreviated).year()))"
        }

        var upkeepValue = "—"
        var upkeepDetail = "after more readings"
        if driven > 0 {
            let perMile = work / Double(driven)
            upkeepValue = perMile.euro
            upkeepDetail = "over \(driven.formatted()) mi driven\n\((perMile / Garage.kmPerMile).euro) per km"
        }

        var fuelValue = "—"
        var fuelDetail = "Log two full tanks to measure it"
        if let avg = stats.average {
            fuelValue = "\(numberText(avg, digits: 1)) L/100"
            fuelDetail = "\(numberText(282.481 / avg, digits: 1)) mpg (UK)"
        }

        let logged = invoices + entries.count
        let investDetail = "\(logged) invoices and log entries\nincl. VAT"
        let wishDetail = "open parts\n" + (toPack > 0 ? "\(toPack) overland items to pack" : "overland lists empty")
        let cols = Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: columns)

        return LazyVGrid(columns: cols, spacing: 16) {
            tile(Stat(label: "Odometer", value: odo.miles.formatted(), detail: odoDetail))
            tile(Stat(label: "Your pace", value: paceValue, detail: paceDetail))
            tile(Stat(label: "Invested since 2024", value: work.euro0, detail: investDetail))
            tile(Stat(label: "Upkeep per mile", value: upkeepValue, detail: upkeepDetail))
            tile(Stat(label: "Fuel use", value: fuelValue, detail: fuelDetail))
            tile(Stat(label: "Wish list", value: "\(openWish)", detail: wishDetail))
        }
    }

    private func tile(_ s: Stat) -> some View {
        s.padding(16)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
            .cardBackground()
    }

    // MARK: Coming up and snags

    private func comingUp(_ g: Garage) -> some View {
        let rows = Array(g.plan.filter { $0.info.state != .ok }.prefix(7))
        return Card(title: "Coming up", trailing: {
            Button("Service planner") { app.go(.planner) }
        }) {
            if rows.isEmpty {
                Text("Everything is within its interval.").foregroundStyle(Theme.muted)
            } else {
                VStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { i in
                        let p = rows[i]
                        if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                        listRow(title: p.item.name, sub: expected(p.info, g)) {
                            Pill(text: p.info.state.label, color: p.info.state.color)
                        }
                    }
                }
            }
        }
    }

    private func expected(_ info: DueInfo, _ g: Garage) -> String {
        guard info.state != .unknown else { return "Never logged" }
        var parts: [String] = []
        if let d = g.forecast(info) {
            parts.append(d <= .now ? "Expected now" : "Expected \(d.formatted(.dateTime.month(.abbreviated).year()))")
        }
        if let m = info.dueMiles { parts.append("at \(m.milesText)") }
        return parts.joined(separator: " · ")
    }

    private func openSnags(_ g: Garage) -> some View {
        let open = Array(g.openSnags.prefix(7))
        return Card(title: "Open snags", trailing: {
            HStack(spacing: 6) {
                Button("All snags") { app.go(.snags) }
                Button("Report a snag") { app.quick = .snag }.buttonStyle(.webSmallPrimary)
            }
        }) {
            if open.isEmpty {
                Text("Nothing on the list. When you notice a rattle, a drip or a warning light, note it here so it gets fixed at the next garage visit instead of forgotten.")
                    .font(Theme.sans(15))
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 0) {
                    ForEach(open.indices, id: \.self) { i in
                        let s = open[i]
                        if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                        listRow(title: s.title, sub: [Reference.shared.zoneName(s.zone), s.date.dayText].filter { !$0.isEmpty }.joined(separator: " · ")) {
                            Pill(text: Severity(s.severity).label, color: Severity(s.severity).color)
                        }
                    }
                }
            }
        }
    }

    private func listRow<T: View>(title: String, sub: String, @ViewBuilder trailing: () -> T) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.sans(15, .semibold)).foregroundStyle(Theme.ink)
                if !sub.isEmpty { Text(sub).font(Theme.sans(13)).foregroundStyle(Theme.muted) }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 9)
    }

    // MARK: Charts

    private func spendChart(_ g: Garage) -> some View {
        let years = g.spendByYear.filter { $0.work > 0 }
        return Card(title: "Spend per year", subtitle: "Invoices and log entries, incl. VAT.") {
            Chart(years) { y in
                BarMark(x: .value("Spent", y.work), y: .value("Year", String(y.year)), height: .ratio(0.62))
                    .foregroundStyle(Theme.accent)
                    .annotation(position: .trailing, alignment: .leading, spacing: 5) {
                        Text(y.work.euro0).font(Theme.sans(11.5, .semibold)).foregroundStyle(Theme.ink)
                    }
            }
            .chartXScale(domain: 0...((years.map(\.work).max() ?? 1) * 1.2))
            .chartXAxis {
                AxisMarks { v in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel {
                        if let d = v.as(Double.self) { Text(d >= 1000 ? "\(Int(d / 1000))k" : "\(Int(d))").font(Theme.sans(11)).foregroundStyle(Theme.muted) }
                    }
                }
            }
            .chartYAxis {
                AxisMarks { _ in AxisValueLabel().font(Theme.sans(11.5, .bold)).foregroundStyle(Theme.ink) }
            }
            .frame(height: CGFloat(max(years.count, 2)) * 44 + 30)
        }
    }

    private struct MilePoint: Identifiable {
        let date: Date
        let miles: Int
        var id: Date { date }
    }

    /// Every odometer reading: invoices, your log, fill-ups and updates.
    private func mileagePoints(_ g: Garage) -> [MilePoint] {
        var pts: [MilePoint] = Reference.shared.history.compactMap { h in h.miles.map { MilePoint(date: h.day, miles: $0) } }
        pts += entries.compactMap { e in e.miles.map { MilePoint(date: e.date, miles: $0) } }
        pts += readings.map { MilePoint(date: $0.date, miles: $0.miles) }
        pts += fuel.filter { $0.miles > 0 }.map { MilePoint(date: $0.date, miles: $0.miles) }
        var byDay: [String: MilePoint] = [:]
        for p in pts {
            let k = Day.string(p.date)
            if (byDay[k]?.miles ?? 0) < p.miles { byDay[k] = p }
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    private func odometerChart(_ g: Garage) -> some View {
        let pts = mileagePoints(g)
        let start = pts.first?.date ?? .now
        let months: (Date) -> Double = { $0.timeIntervalSince(start) / (86_400 * 30.44) }
        let lo = Double(pts.map(\.miles).min() ?? 0) / 1000
        let hi = Double(pts.map(\.miles).max() ?? 0) / 1000
        return Card(title: "Odometer history",
                    subtitle: "Every reading on an invoice, log entry or fill-up.") {
            Chart(pts) { p in
                LineMark(x: .value("Months", months(p.date)), y: .value("k mi", Double(p.miles) / 1000))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                PointMark(x: .value("Months", months(p.date)), y: .value("k mi", Double(p.miles) / 1000))
                    .foregroundStyle(Theme.accent)
                    .symbolSize(22)
            }
            .chartYScale(domain: (floor(lo / 5) * 5)...(ceil(hi / 5) * 5 + 0.001))
            .chartXAxisLabel("months since \(start.formatted(.dateTime.month(.abbreviated).year()))", alignment: .center)
            .chartYAxisLabel("k mi", position: .topLeading)
            .chartXAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().font(Theme.sans(11)).foregroundStyle(Theme.muted)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().font(Theme.sans(11)).foregroundStyle(Theme.muted)
                }
            }
            .frame(height: 220)
        }
    }

    // MARK: Latest work and VIN

    private func latestWork(_ jobs: [WorkJob]) -> some View {
        let recent = Array(jobs.sorted { $0.date > $1.date }.prefix(5))
        return Card(title: "Latest work", trailing: {
            Button("Work done") { app.go(.workDone) }
        }) {
            VStack(spacing: 0) {
                ForEach(recent.indices, id: \.self) { i in
                    let j = recent[i]
                    if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                    Button {
                        app.hotJob = j.id
                        app.go(.workDone)
                    } label: {
                        listRow(title: j.title, sub: "\(j.date.dayText) · \(j.shop)") {
                            if let m = j.miles { Text(m.milesText).font(Theme.mono(13)).foregroundStyle(Theme.muted) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var vehicleCard: some View {
        let v = Reference.shared.vehicle
        let rows: [(String, String, Bool)] = [
            ("Frame no.", v["frame"] ?? "", true),
            ("Model code", v["model"] ?? "", true),
            ("Built", v["build"] ?? "", false),
            ("Grade", [v["grade"], v["spec"]].compactMap { $0 }.joined(separator: " · "), false),
            ("Engine", v["engine"] ?? "", false),
            ("Gearbox", v["trans"] ?? "", false),
            ("Body", v["body"] ?? "", false),
            ("Paint / trim", "\(v["color"] ?? "") · trim \(v["trim"] ?? "")", false),
        ]
        return Card(title: "Vehicle data (from VIN)") {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text("VIN").foregroundStyle(Theme.muted)
                    HStack(spacing: 10) {
                        Text(v["vin"] ?? "").font(Theme.mono(13.5)).textSelection(.enabled)
                        Button("Copy") { copyToClipboard(v["vin"] ?? "") }.buttonStyle(.webSmall)
                    }
                }
                ForEach(rows.indices, id: \.self) { i in
                    GridRow {
                        Text(rows[i].0).foregroundStyle(Theme.muted)
                        Text(rows[i].1)
                            .font(rows[i].2 ? Theme.mono(13.5) : Theme.sans(14.5))
                            .textSelection(.enabled)
                    }
                }
                GridRow {
                    Text("Catalogs").foregroundStyle(Theme.muted)
                    HStack(spacing: 6) {
                        if let u = URL(string: Library.shared.partsouqVin) {
                            Link("Partsouq (by VIN)", destination: u).underline()
                        }
                        Text("·").foregroundStyle(Theme.muted)
                        if let u = URL(string: "https://japan-parts.eu/toyota/eu/1997/land-cruiser-80/hdj80r-gnmeww/3_791540_017_/tool-engine-fuel") {
                            Link("Japan Parts EU", destination: u).underline()
                        }
                    }
                }
            }
            .font(Theme.sans(14.5))
        }
    }

    // MARK: Photos and fact

    private func photoTile(_ key: String, title: String, jobs: [WorkJob], place: String) -> some View {
        let n = jobs.filter { $0.pins.contains { $0.photo == key } }.count
        return Button { app.go(.workDone) } label: {
            Color.clear
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay { Image(key.capitalized).resizable().aspectRatio(contentMode: .fill) }
                .clipped()
                .overlay {
                    LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.7), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title.uppercased()).font(Theme.display(19, .bold)).tracking(0.8).foregroundStyle(.white)
                        Text("\(n) jobs pinned \(place)").font(Theme.sans(13)).foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(14)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var factCard: some View {
        let lib = Library.shared
        let i = (Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0) % max(1, lib.facts.count)
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: "star").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: "Land Cruiser fact of the day")
                if lib.facts.indices.contains(i) {
                    let f = lib.facts[i]
                    Text(f.title).font(Theme.display(23, .bold)).foregroundStyle(Theme.ink)
                    Text(f.body).font(Theme.sans(15.5)).foregroundStyle(Theme.ink).lineSpacing(3)
                        .frame(maxWidth: 720, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("More facts") { app.spotFact = nil; app.go(.facts) }
                    .buttonStyle(.webSmall)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12)
                .fill(Theme.plate)
                .frame(width: 5)
        }
    }
}

/// Enter a new odometer reading.
struct OdometerSheet: View {
    @Environment(\.modelContext) private var ctx
    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]
    private var current: Int { Garage(entries: entries, readings: readings, fuel: fuel).odometer.miles }
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Miles")
                        NumberField(title: current.formatted(), text: $text, decimals: false)
                    }
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                } footer: {
                    if let m = parseMiles(text) {
                        Text("\(m.kmText)" + (m < current ? ". That's lower than the last reading (\(current.milesText))." : ""))
                    } else {
                        Text("The dial reads miles. Last known: \(current.milesText).")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Odometer")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let m = parseMiles(text), m > 0 else { return }
                        let r = OdometerReading()
                        r.miles = m
                        r.date = Day.noon(date)
                        r.source = "your reading"
                        ctx.insert(r)
                        dismiss()
                    }
                    .disabled(parseMiles(text) == nil)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 220)
        #endif
    }
}
