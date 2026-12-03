import SwiftUI
import SwiftData

/// Your own entries and the bundled garage invoices, newest first.
struct LogView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \ServiceEntry.date, order: .reverse) private var entries: [ServiceEntry]

    @State private var search = ""
    @State private var adding = false
    @State private var editing: ServiceEntry?
    @State private var viewing: HistoryJob?

    private enum Row: Identifiable {
        case mine(ServiceEntry)
        case garage(HistoryJob)
        var id: String {
            switch self {
            case .mine(let e): "u_" + e.uid
            case .garage(let h): h.id
            }
        }
        var date: Date {
            switch self {
            case .mine(let e): e.date
            case .garage(let h): h.day
            }
        }
        var cost: Double {
            switch self {
            case .mine(let e): e.cost
            case .garage(let h): h.cost
            }
        }
        var haystack: String {
            switch self {
            case .mine(let e): [e.title, e.shop, e.items, e.note, e.invoice].joined(separator: " ")
            case .garage(let h): [h.title, h.shop, h.items, h.note, h.invoice].joined(separator: " ")
            }
        }
    }

    private var rows: [Row] {
        var all = entries.map(Row.mine) + Reference.shared.history.map(Row.garage)
        all.sort { $0.date > $1.date }
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter { $0.haystack.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        let rows = self.rows
        let years = Dictionary(grouping: rows) { Calendar.current.component(.year, from: $0.date) }
        List {
            if rows.isEmpty {
                EmptyState(title: search.isEmpty ? "No work logged" : "Nothing found",
                           systemImage: "wrench.and.screwdriver",
                           message: search.isEmpty ? "Add the jobs you or a garage do. Tick what each job renews and the planner updates itself." : "Try another word.")
            }
            ForEach(years.keys.sorted(by: >), id: \.self) { year in
                let list = years[year] ?? []
                Section {
                    ForEach(list) { row in
                        switch row {
                        case .mine(let e):
                            Button { editing = e } label: { LogRow(title: e.title, date: e.date, miles: e.miles, shop: e.shop.isEmpty ? "Your log" : e.shop, cost: e.cost, mine: true) }
                                .buttonStyle(.plain)
                                .swipeActions {
                                    Button("Delete", systemImage: "trash", role: .destructive) { ctx.delete(e) }
                                }
                        case .garage(let h):
                            Button { viewing = h } label: { LogRow(title: h.title, date: h.day, miles: h.miles, shop: h.shop, cost: h.cost, mine: false) }
                                .buttonStyle(.plain)
                        }
                    }
                } header: {
                    HStack {
                        Text(String(year))
                        Spacer()
                        Text(list.reduce(0.0) { $0 + $1.cost }.euro0)
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Search jobs, parts, invoices")
        .navigationTitle("Work log")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add work", systemImage: "plus") { adding = true }
            }
        }
        .sheet(isPresented: $adding) { EntryForm(entry: nil) }
        .sheet(item: $editing) { e in EntryForm(entry: e) }
        .sheet(item: $viewing) { h in HistoryDetail(job: h) }
    }
}

private struct LogRow: View {
    let title: String
    let date: Date
    let miles: Int?
    let shop: String
    let cost: Double
    let mine: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: mine ? "person.crop.circle" : "doc.text")
                .foregroundStyle(mine ? Color.accentColor : .secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).lineLimit(2)
                Text([date.dayText, miles?.milesText, shop].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if cost > 0 { Text(cost.euro).monospacedDigit().foregroundStyle(.secondary) }
        }
        .contentShape(Rectangle())
    }
}

/// A garage invoice from before the app (read-only).
struct HistoryDetail: View {
    let job: HistoryJob
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Date", value: job.day.dayText)
                    if let m = job.miles { LabeledContent("Odometer", value: "\(m.milesText) · \(m.kmText)") }
                    LabeledContent("Garage", value: job.shop)
                    if !job.invoice.isEmpty { LabeledContent("Invoice", value: job.invoice) }
                    LabeledContent("Total", value: job.cost.euro)
                    if !job.note.isEmpty { Text(job.note).foregroundStyle(.secondary) }
                }
                Section("Work and parts") {
                    ForEach(job.itemLines, id: \.self) { Text($0) }
                }
                if !job.resets.isEmpty {
                    Section("Counts as done for") {
                        ForEach(job.resets, id: \.self) { k in
                            Text(Reference.shared.scheduleItem(k)?.name ?? k)
                        }
                    }
                }
            }
            .navigationTitle(job.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 520)
        #endif
    }
}

/// Add or edit one of your own jobs.
struct EntryForm: View {
    struct Preset {
        var title = ""
        var resets: [String] = []
        var group = ""
    }

    let entry: ServiceEntry?
    var preset = Preset()
    var onSave: (() -> Void)? = nil

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var date = Date.now
    @State private var miles = ""
    @State private var shop = ""
    @State private var cost = ""
    @State private var invoice = ""
    @State private var items = ""
    @State private var note = ""
    @State private var zone = ""
    @State private var resets: Set<String> = []
    @State private var loaded = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What was done", text: $title)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    HStack { Text("Odometer (mi)"); NumberField(title: "optional", text: $miles, decimals: false) }
                    TextField("Garage or shop", text: $shop)
                    HStack { Text("Cost (€)"); NumberField(title: "0", text: $cost) }
                    TextField("Invoice number", text: $invoice)
                    ZonePicker(zone: $zone)
                }
                Section("Parts and work, one per line") {
                    TextField("e.g. Oil filter 90915-YZZJ1", text: $items, axis: .vertical).lineLimit(3...10)
                }
                Section("Notes") {
                    TextField("Notes", text: $note, axis: .vertical).lineLimit(2...6)
                }
                Section {
                    ForEach(Reference.shared.schedule) { s in
                        Toggle(s.name, isOn: Binding(
                            get: { resets.contains(s.key) },
                            set: { on in if on { resets.insert(s.key) } else { resets.remove(s.key) } }
                        ))
                    }
                } header: {
                    Text("This job renews")
                } footer: {
                    Text("Ticked items count as done on this date and mileage in the service planner.")
                }
                if entry != nil {
                    Section {
                        Button("Delete entry", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(entry == nil ? "Add work" : "Edit work")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete this entry?", isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) {
                    if let entry { ctx.delete(entry) }
                    dismiss()
                }
            }
            .onAppear(perform: load)
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 640)
        #endif
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let e = entry {
            title = e.title; date = e.date; miles = e.miles.map(String.init) ?? ""
            shop = e.shop; cost = e.cost > 0 ? numberText(e.cost) : ""; invoice = e.invoice
            items = e.items; note = e.note; zone = e.zone; resets = Set(e.resets)
        } else {
            title = preset.title
            resets = Set(preset.resets)
        }
    }

    private func save() {
        let e = entry ?? ServiceEntry()
        e.title = title.trimmingCharacters(in: .whitespaces)
        e.date = Day.noon(date)
        e.miles = parseMiles(miles)
        e.shop = shop.trimmingCharacters(in: .whitespaces)
        e.cost = parseNumber(cost) ?? 0
        e.invoice = invoice
        e.items = items
        e.note = note
        e.zone = zone
        e.resets = Reference.shared.schedule.map(\.key).filter { resets.contains($0) }
        if entry == nil {
            e.group = preset.group
            ctx.insert(e)
        }
        onSave?()
        dismiss()
    }
}
