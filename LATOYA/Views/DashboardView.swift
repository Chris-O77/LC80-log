import SwiftUI
import SwiftData
import Charts

struct DashboardView: View {
    @Environment(AppState.self) private var app

    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]
    @Query private var overrides: [IntervalOverride]
    @Query private var snags: [Snag]


    private var g: Garage {
        Garage(entries: entries, readings: readings, fuel: fuel, overrides: overrides, snags: snags)
    }

    var body: some View {
        let g = self.g
        let odo = g.odometer
        let health = g.health
        let upcoming = g.plan.filter { $0.info.state != .ok }

        ScrollView {
            VStack(spacing: 16) {
                hero(odo: odo)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16, alignment: .top)], spacing: 16) {
                    Card(title: "Odometer", systemImage: "speedometer") {
                        Text(odo.miles.milesText).font(.system(size: 34, weight: .bold)).monospacedDigit()
                        Text(odo.miles.kmText + (odo.date.map { " · read \($0.dayText)" } ?? ""))
                            .font(.subheadline).foregroundStyle(.secondary)
                        if let mpd = g.milesPerDay {
                            Text("About \(Int((mpd * 365).rounded()).formatted()) mi a year")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Button("Update reading") { app.quick = .odometer }
                            .buttonStyle(.borderedProminent)
                    }

                    Card(title: "Health", systemImage: "heart.text.square") {
                        HStack(spacing: 16) {
                            Gauge(value: Double(health.score), in: 0...100) {
                                EmptyView()
                            } currentValueLabel: {
                                Text("\(health.score)").font(.title2.weight(.bold))
                            }
                            .gaugeStyle(.accessoryCircularCapacity)
                            .tint(health.score >= 80 ? .green : health.score >= 60 ? .orange : .red)
                            .scaleEffect(1.3)
                            .frame(width: 80, height: 80)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(health.ok) OK · \(health.soon) due soon · \(health.due) due")
                                if health.unknown > 0 { Text("\(health.unknown) without a record").foregroundStyle(.secondary) }
                                Text("\(g.openSnags.count) open snag\(g.openSnags.count == 1 ? "" : "s")").foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }

                    Card(title: "Coming up", systemImage: "calendar.badge.clock") {
                        if upcoming.isEmpty {
                            Text("Everything on the schedule is up to date.").foregroundStyle(.secondary)
                        } else {
                            ForEach(upcoming.prefix(5)) { p in
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(p.item.name).font(.subheadline.weight(.medium))
                                        Text(dueLine(p.info)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Pill(text: p.info.state.label, color: p.info.state.color)
                                }
                            }
                        }
                        Button("Open the planner") { app.go(.planner) }.buttonStyle(.borderless)
                    }

                    Card(title: "Snags", systemImage: "exclamationmark.triangle") {
                        let open = g.openSnags
                        if open.isEmpty {
                            Text("Nothing on the list. Note rattles, drips and warning lights here so they get fixed at the next garage visit.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            ForEach(open.prefix(4)) { s in
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(s.title).font(.subheadline.weight(.medium))
                                        Text(Reference.shared.zoneName(s.zone)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Pill(text: Severity(s.severity).label, color: Severity(s.severity).color)
                                }
                            }
                        }
                        HStack {
                            Button("Report a snag") { app.quick = .snag }
                            Spacer()
                            Button("All snags") { app.go(.snags) }
                        }
                        .buttonStyle(.borderless)
                    }

                    Card(title: "Spending", systemImage: "eurosign.circle") {
                        let years = g.spendByYear
                        let thisYear = Calendar.current.component(.year, from: .now)
                        HStack {
                            Stat(label: "This year", value: (years.first { $0.year == thisYear }?.total ?? 0).euro0)
                            Stat(label: "Since 2024", value: g.totalSpend.euro0)
                        }
                        if !years.isEmpty {
                            Chart(years) { y in
                                BarMark(x: .value("Year", String(y.year)), y: .value("Work", y.work))
                                    .foregroundStyle(by: .value("Kind", "Work"))
                                BarMark(x: .value("Year", String(y.year)), y: .value("Fuel", y.fuel))
                                    .foregroundStyle(by: .value("Kind", "Fuel"))
                            }
                            .chartForegroundStyleScale(domain: ["Work", "Fuel"], range: [Color.accentColor, Color.orange])
                            .chartYAxis {
                                AxisMarks { v in
                                    AxisGridLine()
                                    AxisValueLabel { if let d = v.as(Double.self) { Text(d >= 1000 ? "€\(Int(d / 1000))k" : "€\(Int(d))") } }
                                }
                            }
                            .frame(height: 140)
                        }
                    }

                    Card(title: "The truck", systemImage: "car.side") {
                        let v = Reference.shared.vehicle
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                            ForEach([["Model", "model"], ["Built", "build"], ["Engine", "engine"],
                                     ["Gearbox", "trans"], ["Colour", "color"], ["VIN", "vin"]], id: \.self) { row in
                                GridRow {
                                    Text(row[0]).foregroundStyle(.secondary)
                                    Text(v[row[1]] ?? "—").textSelection(.enabled)
                                }
                            }
                        }
                        .font(.subheadline)
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Dashboard")
    }

    private func hero(odo: (miles: Int, date: Date?)) -> some View {
        Image("Front")
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(height: 220)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(alignment: .bottomLeading) {
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("LATOYA").font(.system(size: 34, weight: .heavy)).foregroundStyle(.white)
                    HStack(spacing: 8) {
                        Text("JD-118-V")
                            .font(.system(.subheadline, design: .monospaced).weight(.bold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color(red: 0.95, green: 0.76, blue: 0), in: RoundedRectangle(cornerRadius: 3))
                            .foregroundStyle(.black)
                        Text("Toyota Land Cruiser HDJ80R VX · 1HD-FT · 1997")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                    }
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func dueLine(_ i: DueInfo) -> String {
        var parts: [String] = []
        if let m = i.dueMiles { parts.append("at \(m.milesText)") }
        if let d = i.dueDate { parts.append("by \(d.dayText)") }
        if parts.isEmpty { return i.state == .unknown ? "No record yet: log it once" : "" }
        return parts.joined(separator: " or ")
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
