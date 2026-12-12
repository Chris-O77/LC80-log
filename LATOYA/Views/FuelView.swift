import SwiftUI
import SwiftData

struct FuelView: View {
    @Environment(\.modelContext) private var ctx
    @Query private var fuel: [FuelEntry]

    @State private var adding = false
    @State private var editing: FuelEntry?

    var body: some View {
        let stats = FuelStats(fuel)
        List {
            Section {
                PageHeader(page: .fuel) {
                    Button("Add fill-up", systemImage: "plus") { adding = true }.buttonStyle(.webPrimary)
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .topLeading)], alignment: .leading, spacing: 12) {
                    Stat(label: "Average", value: stats.average.map { "\(numberText($0, digits: 1)) L/100" } ?? "—",
                         detail: stats.average.map { "\(numberText(282.481 / $0, digits: 1)) mpg (UK)" } ?? "After two full tanks")
                    Stat(label: "Per km", value: stats.costPerKm.map { "€ \(numberText($0, digits: 2))" } ?? "—",
                         detail: "fuel cost")
                    Stat(label: "Logged", value: "\(numberText(stats.litres, digits: 0)) L",
                         detail: stats.paid > 0 ? stats.paid.euro0 + " paid" : "")
                    Stat(label: "Measured", value: "\(numberText(stats.km, digits: 0)) km",
                         detail: "between full tanks")
                }
                .padding(.vertical, 4)
            } footer: {
                Text("Fill to the brim and log each fill-up with the odometer. Consumption is measured between two full tanks; a partial fill counts towards the next full one.")
            }

            if stats.rows.isEmpty {
                EmptyState(title: "No fill-ups yet", systemImage: "fuelpump",
                           message: "Add your first full tank. After the second one, real consumption appears here.")
            } else {
                Section("Fill-ups") {
                    ForEach(stats.rows) { row in
                        let f = row.entry
                        Button { editing = f } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.date.dayText).font(.lBody.weight(.medium))
                                    Text([f.miles.milesText, f.note.isEmpty ? nil : f.note].compactMap { $0 }.joined(separator: " · "))
                                        .font(.lCaption).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(numberText(f.litres)) L" + (f.cost.map { " · \($0.euro)" } ?? ""))
                                        .monospacedDigit()
                                    if let l = row.litresPer100 {
                                        Text("\(numberText(l, digits: 1)) L/100 km").font(.lCaption.weight(.semibold)).foregroundStyle(Color.accentColor)
                                    } else if !f.full {
                                        Text("partial").font(.lCaption).foregroundStyle(Theme.muted)
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) { ctx.delete(f) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Fuel log")
        .sheet(isPresented: $adding) { FuelForm(entry: nil) }
        .sheet(item: $editing) { FuelForm(entry: $0) }
    }
}

struct FuelForm: View {
    let entry: FuelEntry?
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date.now
    @State private var miles = ""
    @State private var litres = ""
    @State private var cost = ""
    @State private var full = true
    @State private var note = ""
    @State private var loaded = false

    private var valid: Bool { (parseMiles(miles) ?? 0) > 0 && (parseNumber(litres) ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    HStack { Text("Odometer (mi)"); NumberField(title: "required", text: $miles, decimals: false) }
                    HStack { Text("Litres"); NumberField(title: "required", text: $litres) }
                    HStack { Text("Total paid (€)"); NumberField(title: "optional", text: $cost) }
                    Toggle("Filled to the brim", isOn: $full)
                    TextField("Station or note", text: $note)
                } footer: {
                    if let l = parseNumber(litres), let c = parseNumber(cost), l > 0 {
                        Text("€ \(numberText(c / l, digits: 3)) per litre")
                    }
                }
                if let entry {
                    Section {
                        Button("Delete fill-up", role: .destructive) { ctx.delete(entry); dismiss() }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(entry == nil ? "Add fill-up" : "Edit fill-up")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(!valid) }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let f = entry {
                    date = f.date; miles = String(f.miles); litres = numberText(f.litres)
                    cost = numberText(f.cost); full = f.full; note = f.note
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 380)
        #endif
    }

    private func save() {
        let f = entry ?? FuelEntry()
        f.date = Day.noon(date)
        f.miles = parseMiles(miles) ?? 0
        f.litres = parseNumber(litres) ?? 0
        f.cost = parseNumber(cost)
        f.full = full
        f.note = note.trimmingCharacters(in: .whitespaces)
        if entry == nil { ctx.insert(f) }
        dismiss()
    }
}
