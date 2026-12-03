import SwiftUI
import Charts

struct PowerView: View {
    @AppStorage("power.mine") private var mine = "tb"
    @AppStorage("power.tank") private var tank = 95.0
    @AppStorage("power.trip") private var trip = 1000.0
    @AppStorage("power.metric") private var metricTorque = true
    @State private var hidden: Set<String> = []
    @State private var selectedRpm: Double?

    private let setups = Library.shared.power

    private struct CurvePoint: Identifiable {
        let key: String
        let name: String
        let rpm: Double
        let torque: Double
        let power: Double
        var id: String { "\(key)-\(Int(rpm))" }
    }

    private var points: [CurvePoint] {
        setups.filter { !hidden.contains($0.key) }.flatMap { s in
            stride(from: 1000.0, through: 4000.0, by: 50).map { r in
                CurvePoint(key: s.key, name: s.short, rpm: r, torque: s.torque(at: r), power: s.power(at: r))
            }
        }
    }

    /// Torque in the chosen unit; power is scaled onto the same axis (×2 so both curves fill the chart).
    private func tq(_ nm: Double) -> Double { metricTorque ? nm : nm * 0.7376 }

    var body: some View {
        let base = setups.first!
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom) {
                    Text("What an upgrade turbo, and an intercooler on top of it, does to power, torque and fuel use. Peak figures come from your research note; the curves between them are drawn to match those peaks.")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 20)
                    Picker("LATOYA runs", selection: $mine) {
                        ForEach(setups) { Text($0.name).tag($0.key) }
                    }
                    .frame(maxWidth: 300)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                    ForEach(setups) { s in configCard(s, base: base) }
                }

                Card(title: "Torque and power", systemImage: "chart.xyaxis.line") {
                    HStack {
                        ForEach(setups) { s in
                            Toggle(isOn: Binding(get: { !hidden.contains(s.key) },
                                                 set: { on in if on { hidden.remove(s.key) } else { hidden.insert(s.key) } })) {
                                Label(s.short, systemImage: "circle.fill").foregroundStyle(s.color)
                            }
                            .toggleStyle(.button)
                        }
                        Spacer()
                        Picker("Torque unit", selection: $metricTorque) {
                            Text("Nm").tag(true)
                            Text("lb·ft").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 140)
                    }
                    chart
                    Text("Solid line torque, dashed line power (pk, ×2 to share the scale). Move over the chart to read the values at any engine speed. Upgrades shift peak torque lower: about 2,000 rpm with the turbo and 1,800 rpm with the intercooler, which is where the truck feels stronger when climbing or pulling.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Card(title: "Side by side", systemImage: "tablecells") {
                    table
                    Text("The HDJ80 main tank holds about 95 L; add a sub-tank or jerrycans for the Africa trip.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    Card(title: "Why the intercooler helps", systemImage: "snowflake") {
                        bullet("Cooler, denser intake air.", "Compressed air leaves the turbo hot; cooling it packs in more oxygen per stroke.")
                        bullet("More power on top of the turbo.", "Denser air lets the pump deliver more fuel safely: about 30 pk and 100 Nm extra in this overview.")
                        bullet("Lower exhaust temperatures.", "Typically 50–100 °C less under load, which protects the pistons, head and turbo of a 30-year-old engine.")
                        bullet("Same or better economy.", "Cleaner combustion: slightly better at cruising speed, equal to standard under heavy load.")
                    }
                    Card(title: "Is LATOYA ready for it?", systemImage: "checkmark.seal") {
                        ForEach(readiness, id: \.title) { c in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: c.ok ? "checkmark.circle.fill" : "questionmark.circle")
                                    .foregroundStyle(c.ok ? .green : .orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.title).font(.subheadline.weight(.medium))
                                    Text(c.detail).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Text("Source: your research note “LATOYA turbo en intercooler” (an AI search summary citing HD Automotive, Performance Diesel Intercoolers and GO Eco Chiptuning). Treat the upgrade figures as estimates for a healthy engine with a dyno-set pump; the real result depends on the turbo (16G/18G or hybrid) and the tune. Toyota's own spec gives standard peak torque at 2,500 rpm rather than 2,200. Top speed is limited by drag and gearing, so it barely rises. The curves are drawn to fit the peak figures and are not dyno measurements.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Power")
        .onChange(of: mine) { hidden.remove(mine) }
    }

    private func pct(_ a: [Double], _ b: [Double]) -> Int { Int(((PowerSetup.mid(a) / PowerSetup.mid(b) - 1) * 100).rounded()) }

    private func configCard(_ s: PowerSetup, base: PowerSetup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(s.color).frame(width: 10, height: 10)
                Text(s.name).font(.headline)
                Spacer()
                if s.key == mine { Pill(text: "LATOYA", color: s.color) }
            }
            Text(PowerSetup.range(s.pk, "pk")).font(.title2.weight(.bold)).monospacedDigit()
            Text(PowerSetup.range(s.nm, "Nm")).font(.title3.weight(.semibold)).monospacedDigit()
            if s.key != base.key {
                Text("+\(pct(s.pk, base.pk))% power · +\(pct(s.nm, base.nm))% torque vs standard")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Factory 1HD-FT").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(s.key == mine ? s.color : .clear, lineWidth: 2))
        .onTapGesture { mine = s.key }
    }

    private var chart: some View {
        let pts = points
        let shown = setups.filter { !hidden.contains($0.key) }
        return Chart {
            ForEach(shown) { s in
                RectangleMark(xStart: .value("from", 1000.0), xEnd: .value("to", 4000.0),
                              yStart: .value("min", tq(s.nm[0])), yEnd: .value("max", tq(s.nm[1])))
                    .foregroundStyle(s.color.opacity(s.nm[0] == s.nm[1] ? 0 : 0.06))
            }
            ForEach(pts) { p in
                LineMark(x: .value("rpm", p.rpm), y: .value("Torque", tq(p.torque)), series: .value("Curve", p.key + "t"))
                    .foregroundStyle(by: .value("Setup", p.name))
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                LineMark(x: .value("rpm", p.rpm), y: .value("Power", p.power * 2), series: .value("Curve", p.key + "p"))
                    .foregroundStyle(by: .value("Setup", p.name))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
            if let r = selectedRpm {
                RuleMark(x: .value("rpm", r))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .annotation(position: .top, alignment: .leading, overflowResolution: .init(x: .fit, y: .disabled)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Int(r).formatted()) rpm").font(.caption.weight(.bold))
                            ForEach(shown) { s in
                                Text("\(s.short): \(Int(tq(s.torque(at: r)).rounded())) \(metricTorque ? "Nm" : "lb·ft") · \(Int(s.power(at: r).rounded())) pk")
                                    .font(.caption2).foregroundStyle(s.color)
                            }
                        }
                        .padding(6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                    }
            }
        }
        .chartForegroundStyleScale(domain: setups.map(\.short), range: setups.map(\.color))
        .chartXScale(domain: 1000...4000)
        .chartXAxisLabel("Engine speed (rpm)")
        .chartYAxisLabel(metricTorque ? "Nm  ·  pk ×2" : "lb·ft  ·  pk ×2")
        .chartXSelection(value: $selectedRpm)
        .frame(height: 320)
    }

    private var table: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
            GridRow {
                Text("")
                ForEach(setups) { Text($0.short).font(.subheadline.weight(.semibold)).foregroundStyle($0.color) }
            }
            Divider()
            tableRow("Power") { s in "\(PowerSetup.range(s.pk, "pk")) · \(Int((s.pk[0] * 0.7355).rounded()))\(s.pk[0] != s.pk[1] ? "–\(Int((s.pk[1] * 0.7355).rounded()))" : "") kW" }
            tableRow("Max. power at") { $0.pkRpm }
            tableRow("Torque") { PowerSetup.range($0.nm, "Nm") }
            tableRow("Max. torque at") { $0.nmRpm }
            tableRow("Top speed") { "\($0.kmhTop) km/h" }
            tableRow("Fuel, normal") { "\(numberText($0.l100n, digits: 1)) L/100 km · 1 in \(numberText(100 / $0.l100n, digits: 1))" }
            tableRow("Fuel, heavy load") { "\(numberText($0.l100h, digits: 1)) L/100 km · 1 in \(numberText(100 / $0.l100h, digits: 1))" }
            tableRow("Range on one tank") { "\(Int(tank / $0.l100n * 100)) km · \(Int(tank / $0.l100h * 100)) km loaded" }
            tableRow("Diesel for \(Int(trip).formatted()) km") { "\(Int(trip * $0.l100n / 100)) L · \(Int(trip * $0.l100h / 100)) L loaded" }
            Divider()
            GridRow {
                Text("Tank (L)").foregroundStyle(.secondary)
                TextField("95", value: $tank, format: .number).textFieldStyle(.roundedBorder).frame(width: 90)
                Text("Trip (km)").foregroundStyle(.secondary)
                TextField("1000", value: $trip, format: .number).textFieldStyle(.roundedBorder).frame(width: 90)
            }
        }
        .font(.callout)
    }

    private func tableRow(_ label: String, _ value: @escaping (PowerSetup) -> String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            ForEach(setups) { s in Text(value(s)).monospacedDigit() }
        }
    }

    private func bullet(_ head: String, _ text: String) -> some View {
        (Text(head).bold() + Text(" " + text)).font(.callout)
    }

    private struct Ready { let ok: Bool; let title: String; let detail: String }

    private var readiness: [Ready] {
        let lib = Library.shared
        func inv(_ job: String) -> Invoice? { lib.jobs.first { $0.id == job }.flatMap { lib.invoices[$0.inv] } }
        let t = inv("turbo"), c = inv("clutch"), e = inv("exh")
        let td = t?.day.dayText ?? "—", tm = t?.miles?.milesText ?? ""
        return [
            Ready(ok: true, title: "Upgrade turbo fitted", detail: "Sport turbo set, 4x4 Centrum Ermelo, \(td) at \(tm)"),
            Ready(ok: true, title: "EGR blanked off", detail: "Blanking plate fitted with the turbo, \(td). Keeps soot out of the inlet and the intercooler."),
            Ready(ok: true, title: "Heavy-duty clutch", detail: "HD clutch kit + new master and slave cylinders, \(c?.day.dayText ?? "—"). The standard clutch slips above roughly 500 Nm."),
            Ready(ok: true, title: "Free-flowing exhaust", detail: "Complete stainless exhaust, \(e?.day.dayText ?? "—"). The invoice doesn't state the diameter; 3 inch is the usual target."),
            Ready(ok: mine == "ic", title: "Intercooler", detail: mine == "ic" ? "Marked as fitted on this page." : "Not on any invoice. Choose “Turbo + intercooler” above if it is fitted."),
            Ready(ok: false, title: "EGT gauge (exhaust gas temperature)", detail: "Not on any invoice. Strongly advised before turning up the fuel pump; keep sustained EGT below about 650 °C pre-turbo."),
            Ready(ok: false, title: "Fuel pump adjusted on a dyno", detail: "Not on any invoice. The extra power only comes with more fuel, set while watching EGT."),
        ]
    }
}
