import SwiftUI
import SwiftData

struct PlannerView: View {
    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]
    @Query private var overrides: [IntervalOverride]

    @State private var editing: ScheduleItem?
    @State private var logging: ScheduleItem?

    var body: some View {
        let g = Garage(entries: entries, readings: readings, fuel: fuel, overrides: overrides)
        List {
            Section {
                PageHeader(page: .planner)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            Section {
                ForEach(g.plan) { row in
                    PlanRowView(row: row, forecast: g.forecast(row.info))
                        .contentShape(Rectangle())
                        .onTapGesture { editing = row.item }
                        .contextMenu {
                            Button("Log as done", systemImage: "checkmark.circle") { logging = row.item }
                            Button("Change interval", systemImage: "slider.horizontal.3") { editing = row.item }
                        }
                        .swipeActions(edge: .leading) {
                            Button("Done", systemImage: "checkmark") { logging = row.item }.tint(.green)
                        }
                }
            } header: {
                Text("At \(g.odometer.miles.milesText). Tap an item to change its interval, swipe right to log it as done.")
                    .textCase(nil)
            }
        }
        .navigationTitle("Service planner")
        .sheet(item: $editing) { item in IntervalEditor(item: item, logDone: { logging = item }) }
        .sheet(item: $logging) { item in
            EntryForm(entry: nil, preset: .init(title: item.name, resets: [item.key], group: item.group))
        }
    }
}

private struct PlanRowView: View {
    let row: Garage.PlanRow
    let forecast: Date?

    var body: some View {
        let i = row.info
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.item.name).font(.lBody.weight(.medium))
                Spacer()
                Pill(text: i.state.label, color: i.state.color)
            }
            if i.state != .unknown { ProgressBar(fraction: i.fraction, color: i.state.color) }
            HStack {
                Text(lastText(i))
                Spacer()
                Text(nextText(i)).multilineTextAlignment(.trailing)
            }
            .font(.lCaption)
            .foregroundStyle(Theme.muted)
            if !row.item.tip.isEmpty {
                Label(row.item.tip, systemImage: "lightbulb").font(.lCaption).foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 4)
    }

    private func lastText(_ i: DueInfo) -> String {
        guard let l = i.last else { return "No record yet" }
        var s = "Done \(l.date.dayText)"
        if let m = l.miles { s += " at \(m.milesText)" }
        return s + " · \(l.source)"
    }

    private func nextText(_ i: DueInfo) -> String {
        var parts: [String] = []
        if let m = i.dueMiles { parts.append(m.milesText) }
        if let d = i.dueDate { parts.append(d.dayText) }
        var s = parts.isEmpty ? intervalText(i) : "Next: " + parts.joined(separator: " or ")
        if let f = forecast, i.state != .unknown { s += "\n≈ \(f.formatted(.dateTime.month(.abbreviated).year()))" }
        return s
    }

    private func intervalText(_ i: DueInfo) -> String {
        var p: [String] = []
        if let m = i.intervalMiles { p.append("every \(m.milesText)") }
        if let mo = i.intervalMonths { p.append("every \(mo) months") }
        return p.joined(separator: " or ")
    }
}

/// Change how often an item comes round; the default comes from the schedule.
struct IntervalEditor: View {
    let item: ScheduleItem
    var logDone: () -> Void

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var overrides: [IntervalOverride]

    @State private var miles = ""
    @State private var months = ""
    @State private var loaded = false

    private var current: IntervalOverride? { overrides.first { $0.key == item.key } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack { Text("Miles"); NumberField(title: "off", text: $miles, decimals: false) }
                    HStack { Text("Months"); NumberField(title: "off", text: $months, decimals: false) }
                } header: {
                    Text("Interval")
                } footer: {
                    Text("Default: \(item.miles.map { $0.milesText } ?? "no mileage") / \(item.months.map { "\($0) months" } ?? "no time limit"). Leave a field empty to switch that limit off. Whichever comes first makes the item due.")
                }
                if !item.tip.isEmpty {
                    Section { Label(item.tip, systemImage: "lightbulb") }
                }
                Section {
                    Button("Log as done…", systemImage: "checkmark.circle") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { logDone() }
                    }
                    if current != nil {
                        Button("Back to the default", role: .destructive) {
                            if let c = current { ctx.delete(c) }
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(item.name)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                let mi = current?.milesSet == true ? current?.miles : item.miles
                let mo = current?.monthsSet == true ? current?.months : item.months
                miles = mi.map(String.init) ?? ""
                months = mo.map(String.init) ?? ""
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }

    private func save() {
        let mi = parseMiles(miles), mo = parseMiles(months)
        if mi == item.miles && mo == item.months {
            if let c = current { ctx.delete(c) }
        } else {
            let o = current ?? {
                let n = IntervalOverride()
                n.key = item.key
                ctx.insert(n)
                return n
            }()
            o.milesSet = true
            o.miles = mi
            o.monthsSet = true
            o.months = mo
        }
        dismiss()
    }
}
