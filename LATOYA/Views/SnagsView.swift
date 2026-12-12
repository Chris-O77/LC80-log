import SwiftUI
import SwiftData

struct SnagsView: View {
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Snag.date, order: .reverse) private var snags: [Snag]

    @State private var showFixed = false
    @State private var adding = false
    @State private var editing: Snag?
    @State private var turningIntoWork: Snag?

    var body: some View {
        let list = showFixed
            ? snags.filter(\.isFixed).sorted { ($0.fixedDate ?? $0.date) > ($1.fixedDate ?? $1.date) }
            : Garage(snags: snags).openSnags
        List {
            Section {
                PageHeader(page: .snags) {
                    Button("Report a snag", systemImage: "plus") { adding = true }.buttonStyle(.webPrimary)
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            Section {
                Picker("Show", selection: $showFixed) {
                    Text("Open (\(snags.filter { !$0.isFixed }.count))").tag(false)
                    Text("Fixed (\(snags.filter(\.isFixed).count))").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if list.isEmpty {
                EmptyState(title: showFixed ? "Nothing fixed yet" : "No open snags",
                           systemImage: "checkmark.seal",
                           message: showFixed ? "Snags you mark as fixed show up here." : "Note a rattle, a drip or a warning light, with where it is and how urgent. Show the list at the next garage visit.")
            }
            ForEach(list) { s in
                Button { editing = s } label: { SnagRow(snag: s) }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .leading) {
                        if !s.isFixed {
                            Button("Fixed", systemImage: "checkmark") {
                                s.status = "fixed"
                                s.fixedDate = Day.noon(.now)
                            }
                            .tint(.green)
                        } else {
                            Button("Reopen", systemImage: "arrow.uturn.backward") {
                                s.status = "open"
                                s.fixedDate = nil
                            }
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", systemImage: "trash", role: .destructive) { ctx.delete(s) }
                    }
                    .contextMenu {
                        Button("Turn into a work entry", systemImage: "wrench.and.screwdriver") { turningIntoWork = s }
                    }
            }
        }
        .navigationTitle("Snag list")
        .sheet(isPresented: $adding) { SnagForm(snag: nil) }
        .sheet(item: $editing) { SnagForm(snag: $0) }
        .sheet(item: $turningIntoWork) { s in
            EntryForm(entry: nil, preset: .init(title: s.title, resets: [], group: ""), onSave: {
                s.status = "fixed"
                s.fixedDate = s.fixedDate ?? Day.noon(.now)
            })
        }
    }
}

private struct SnagRow: View {
    let snag: Snag
    var body: some View {
        let sev = Severity(snag.severity)
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(snag.isFixed ? Color.green : sev.color)
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(snag.title).font(.lBody.weight(.medium)).strikethrough(snag.isFixed)
                    Spacer()
                    Pill(text: snag.isFixed ? "Fixed" : sev.label, color: snag.isFixed ? Theme.ok : sev.color)
                }
                let place = Reference.shared.zoneName(snag.zone)
                Text([place.isEmpty ? nil : place, "noticed \(snag.date.dayText)", snag.miles?.milesText]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.lCaption).foregroundStyle(Theme.muted)
                if !snag.note.isEmpty {
                    Text(snag.note).font(.lSubheadline).foregroundStyle(Theme.muted).lineLimit(3)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct SnagForm: View {
    let snag: Snag?
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var zone = ""
    @State private var severity = Severity.watch
    @State private var date = Date.now
    @State private var miles = ""
    @State private var note = ""
    @State private var fixed = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What did you notice?", text: $title)
                    ZonePicker(zone: $zone)
                    Picker("Urgency", selection: $severity) {
                        ForEach(Severity.allCases) { Text($0.label).tag($0) }
                    }
                    DatePicker("Noticed", selection: $date, displayedComponents: .date)
                    HStack { Text("Odometer (mi)"); NumberField(title: "optional", text: $miles, decimals: false) }
                }
                Section("Notes") {
                    TextField("When does it happen, what does it sound like…", text: $note, axis: .vertical).lineLimit(3...8)
                }
                if snag != nil {
                    Section {
                        Toggle("Fixed", isOn: $fixed)
                        Button("Delete snag", role: .destructive) {
                            if let snag { ctx.delete(snag) }
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(snag == nil ? "Report a snag" : "Edit snag")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let s = snag {
                    title = s.title; zone = s.zone; severity = Severity(s.severity); date = s.date
                    miles = s.miles.map(String.init) ?? ""; note = s.note; fixed = s.isFixed
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 420)
        #endif
    }

    private func save() {
        let s = snag ?? Snag()
        s.title = title.trimmingCharacters(in: .whitespaces)
        s.zone = zone
        s.severity = severity.rawValue
        s.date = Day.noon(date)
        s.miles = parseMiles(miles)
        s.note = note
        if fixed != s.isFixed {
            s.status = fixed ? "fixed" : "open"
            s.fixedDate = fixed ? Day.noon(.now) : nil
        }
        if snag == nil { ctx.insert(s) }
        dismiss()
    }
}
