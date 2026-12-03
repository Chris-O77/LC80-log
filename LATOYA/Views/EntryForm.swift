import SwiftUI
import SwiftData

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
    @State private var group = ""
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
                    Picker("Catalog group", selection: $group) {
                        Text("—").tag("")
                        ForEach(Library.shared.groups) { g in Text(g.label).tag(g.code) }
                    }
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
            items = e.items; note = e.note; zone = e.zone; resets = Set(e.resets); group = e.group
        } else {
            title = preset.title
            resets = Set(preset.resets)
            group = preset.group
            if let g = Library.shared.group(preset.group) { zone = g.zone }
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
        e.group = group
        e.resets = Reference.shared.schedule.map(\.key).filter { resets.contains($0) }
        if entry == nil {
            ctx.insert(e)
        }
        onSave?()
        dismiss()
    }
}
