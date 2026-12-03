import SwiftUI
import SwiftData

/// A garage visit for the partners and costs pages: an invoice from the
/// bundled history or one of your own log entries with a cost.
struct ShopVisit: Identifiable, Hashable {
    let id: String
    let date: Date
    let shop: String
    let miles: Int?
    let total: Double
    let note: String
    let mine: Bool

    static func all(entries: [ServiceEntry]) -> [ShopVisit] {
        var v = Library.shared.invoices.map { k, i in
            ShopVisit(id: "inv:" + k, date: i.day, shop: i.shop, miles: i.miles, total: i.total, note: i.note, mine: false)
        }
        let known = Set(Library.shared.invoices.keys)
        for e in entries where e.cost > 0 && !(known.contains(e.invoice) && !e.invoice.isEmpty) {
            v.append(ShopVisit(id: "u:" + e.uid, date: e.date, shop: e.shop.isEmpty ? "Your log" : e.shop,
                               miles: e.miles, total: e.cost, note: e.title, mine: true))
        }
        return v.sorted { $0.date > $1.date }
    }
}

struct PartnersView: View {
    @Query(sort: \Partner.name) private var partners: [Partner]
    @Query private var entries: [ServiceEntry]
    @State private var editing: Partner?
    @State private var adding = false

    var body: some View {
        let visits = ShopVisit.all(entries: entries)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("The garages and suppliers you work with: address, route, phone, customer number and what they're good at. Visits and spend come from the invoices and your work log.")
                    .foregroundStyle(.secondary)
                if partners.isEmpty {
                    EmptyState(title: "No partners yet", systemImage: "mappin.and.ellipse",
                               message: "Add the garage you use, or import a backup from the web page.")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(partners) { p in
                        PartnerCard(partner: p, visits: visits.filter { v in p.matchList.contains { v.shop.localizedCaseInsensitiveContains($0) || $0.localizedCaseInsensitiveContains(v.shop) } },
                                    onEdit: { editing = p })
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Partners")
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Button("Add partner", systemImage: "plus.circle") { adding = true }
            }
        }
        .sheet(item: $editing) { PartnerForm(partner: $0) }
        .sheet(isPresented: $adding) { PartnerForm(partner: nil) }
    }
}

private struct PartnerCard: View {
    let partner: Partner
    let visits: [ShopVisit]
    let onEdit: () -> Void

    private var phoneURL: URL? {
        var n = partner.phone.filter { $0.isNumber || $0 == "+" }
        if n.hasPrefix("0") && !n.hasPrefix("00") { n = "+31" + n.dropFirst() }
        return n.isEmpty ? nil : URL(string: "tel:" + n)
    }

    private func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s }

    var body: some View {
        let p = partner
        let addr = p.addressLine
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.title3.weight(.semibold))
                    if !p.kind.isEmpty { Text(p.kind).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer()
                Button("Edit", action: onEdit).controlSize(.small)
            }

            HStack(spacing: 12) {
                Stat(label: "Visits", value: "\(visits.count)")
                Stat(label: "Spent", value: visits.reduce(0) { $0 + $1.total }.euro0)
                Stat(label: "Last visit", value: visits.first?.date.formatted(.dateTime.month(.abbreviated).year()) ?? "—")
            }

            if !addr.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "mappin").foregroundStyle(.secondary)
                        Text(addr).textSelection(.enabled)
                        CopyButton(text: addr)
                    }
                    HStack {
                        if let u = URL(string: "https://maps.apple.com/?daddr=\(enc(addr))") { Link("Apple Maps", destination: u) }
                        if let u = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(enc(addr))") { Link("Google Maps", destination: u) }
                        if let u = URL(string: "https://waze.com/ul?q=\(enc(addr))&navigate=yes") { Link("Waze", destination: u) }
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                }
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                if !p.phone.isEmpty {
                    GridRow {
                        Text("Phone").foregroundStyle(.secondary)
                        HStack {
                            if let u = phoneURL { Link(p.phone, destination: u) } else { Text(p.phone) }
                            CopyButton(text: p.phone)
                        }
                    }
                }
                if !p.email.isEmpty {
                    GridRow {
                        Text("Email").foregroundStyle(.secondary)
                        HStack {
                            if let u = URL(string: "mailto:\(p.email)?subject=\(enc("Toyota Land Cruiser JD-118-V"))") { Link(p.email, destination: u) }
                            CopyButton(text: p.email)
                        }
                    }
                }
                if !p.website.isEmpty, let u = URL(string: p.website.hasPrefix("http") ? p.website : "https://" + p.website) {
                    GridRow { Text("Website").foregroundStyle(.secondary); Link(u.host() ?? p.website, destination: u) }
                }
                row("Contact", p.contact)
                row("Hours", p.hours)
                if !p.customerNo.isEmpty {
                    GridRow {
                        Text("Customer no.").foregroundStyle(.secondary)
                        HStack { Text(p.customerNo).monospaced().textSelection(.enabled); CopyButton(text: p.customerNo) }
                    }
                }
                row("Rate", p.rate)
                row("KvK", p.kvk)
            }
            .font(.callout)

            if !p.specialties.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(p.specialties.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, id: \.self) {
                        Pill(text: $0, color: .accentColor)
                    }
                }
            }
            if !p.notes.isEmpty { Text(p.notes).font(.callout).foregroundStyle(.secondary) }

            if !visits.isEmpty {
                DisclosureGroup("Visit history (\(visits.count))") {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(visits) { v in
                            HStack(alignment: .firstTextBaseline) {
                                Text(v.date.dayText).frame(width: 100, alignment: .leading)
                                Text(v.note).lineLimit(2).foregroundStyle(.secondary)
                                Spacer()
                                Text(v.total.euro0).monospacedDigit()
                            }
                            .font(.callout)
                        }
                    }
                    .padding(.top, 6)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            GridRow { Text(label).foregroundStyle(.secondary); Text(value).textSelection(.enabled) }
        }
    }
}

struct PartnerForm: View {
    let partner: Partner?
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var kind = ""
    @State private var street = ""
    @State private var postcode = ""
    @State private var city = ""
    @State private var country = "Netherlands"
    @State private var phone = ""
    @State private var email = ""
    @State private var website = ""
    @State private var contact = ""
    @State private var hours = ""
    @State private var customerNo = ""
    @State private var rate = ""
    @State private var kvk = ""
    @State private var specialties = ""
    @State private var matchNames = ""
    @State private var notes = ""
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Type (e.g. Toyota specialist, parts supplier)", text: $kind)
                }
                Section("Address") {
                    TextField("Street", text: $street)
                    TextField("Postcode", text: $postcode)
                    TextField("City", text: $city)
                    TextField("Country", text: $country)
                }
                Section("Contact") {
                    TextField("Phone", text: $phone)
                    TextField("Email", text: $email)
                    TextField("Website", text: $website)
                    TextField("Contact person", text: $contact)
                    TextField("Opening hours", text: $hours)
                }
                Section("Business") {
                    TextField("Customer number", text: $customerNo)
                    TextField("Hourly rate", text: $rate)
                    TextField("KvK number", text: $kvk)
                    TextField("Specialties, comma separated", text: $specialties)
                    TextField("Names on invoices, comma separated", text: $matchNames)
                }
                Section("Notes") {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...8)
                }
                if partner != nil {
                    Section {
                        Button("Delete partner", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(partner == nil ? "Add partner" : "Edit partner")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete \(name)?", isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) {
                    if let p = partner { ctx.delete(p) }
                    dismiss()
                }
            }
            .onAppear(perform: load)
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 600)
        #endif
    }

    private func load() {
        guard let p = partner else { return }
        name = p.name; kind = p.kind; street = p.street; postcode = p.postcode; city = p.city; country = p.country
        phone = p.phone; email = p.email; website = p.website; contact = p.contact; hours = p.hours
        customerNo = p.customerNo; rate = p.rate; kvk = p.kvk; specialties = p.specialties
        matchNames = p.matchNames; notes = p.notes
    }

    private func save() {
        let p = partner ?? Partner()
        p.name = name.trimmingCharacters(in: .whitespaces); p.kind = kind; p.street = street; p.postcode = postcode
        p.city = city; p.country = country; p.phone = phone; p.email = email; p.website = website
        p.contact = contact; p.hours = hours; p.customerNo = customerNo; p.rate = rate; p.kvk = kvk
        p.specialties = specialties; p.matchNames = matchNames; p.notes = notes
        if partner == nil { ctx.insert(p) }
        dismiss()
    }
}
