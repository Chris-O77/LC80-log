import SwiftUI
import SwiftData

enum Page: String, CaseIterable, Identifiable, Hashable {
    case dashboard, planner, workDone, snags, checks
    case fuel, costs
    case catalog, wishlist, partners
    case overland, power, tires, specs
    case facts
    case data
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .planner: "Service planner"
        case .workDone: "Work done"
        case .snags: "Snag list"
        case .checks: "Checklists"
        case .fuel: "Fuel log"
        case .costs: "Costs"
        case .catalog: "Parts catalog"
        case .wishlist: "Wish list"
        case .partners: "Partners"
        case .overland: "Overland"
        case .power: "Power"
        case .tires: "Tires"
        case .specs: "Specs & tools"
        case .facts: "Land Cruiser facts"
        case .data: "Data & sync"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.67percent"
        case .planner: "wrench.adjustable"
        case .workDone: "list.bullet.rectangle"
        case .snags: "exclamationmark.triangle"
        case .checks: "checklist"
        case .fuel: "fuelpump"
        case .costs: "eurosign.circle"
        case .catalog: "square.grid.2x2"
        case .wishlist: "heart"
        case .partners: "mappin.and.ellipse"
        case .overland: "safari"
        case .power: "bolt"
        case .tires: "circle.circle"
        case .specs: "book.closed"
        case .facts: "star"
        case .data: "icloud"
        }
    }

    /// The same five groups as the web page's menu.
    static let groups: [PageGroup] = [
        PageGroup(name: "Garage", pages: [.dashboard, .planner, .workDone, .snags, .checks]),
        PageGroup(name: "Running", pages: [.fuel, .costs]),
        PageGroup(name: "Parts", pages: [.catalog, .wishlist, .partners]),
        PageGroup(name: "Trip & tech", pages: [.overland, .power, .tires, .specs]),
        PageGroup(name: "Discover", pages: [.facts]),
    ]

    var groupName: String { Page.groups.first { $0.pages.contains(self) }?.name ?? "" }
}

struct PageGroup: Identifiable {
    let name: String
    let pages: [Page]
    var id: String { name }
}

enum QuickAction: String, Identifiable, CaseIterable {
    case work, fuel, snag, odometer
    var id: String { rawValue }
    var title: String {
        switch self {
        case .work: "Log work"
        case .fuel: "Fuel fill-up"
        case .snag: "Report a snag"
        case .odometer: "Update odometer"
        }
    }
    var icon: String {
        switch self {
        case .work: "wrench.and.screwdriver"
        case .fuel: "fuelpump"
        case .snag: "exclamationmark.triangle"
        case .odometer: "speedometer"
        }
    }
}

/// Shared navigation state, so menus, search and pages can steer each other.
@Observable
final class AppState {
    var page: Page? = .dashboard
    var quick: QuickAction?
    var showSearch = false
    /// Catalog group to open in a sheet (from search, work done, wish list…).
    var openGroup: String?
    /// Job highlighted on the Work done page.
    var hotJob: String?
    /// Fact shown in the spotlight on the facts page (nil: fact of the day).
    var spotFact: Int?

    func go(_ p: Page) { page = p }
}

struct RootView: View {
    @Environment(AppState.self) private var app
    @Query private var snags: [Snag]
    @Query private var wish: [WishItem]
    @Query private var overland: [OverlandItem]

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            List(selection: $app.page) {
                Section {
                    EmptyView()
                } header: {
                    HStack(spacing: 10) {
                        PlateView()
                        VStack(alignment: .leading, spacing: 1) {
                            Text("LATOYA").font(.headline).foregroundStyle(.primary)
                            Text("HDJ80R VX · 1HD-FT").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .textCase(nil)
                    .padding(.vertical, 4)
                }
                ForEach(Page.groups) { group in
                    Section(group.name) {
                        ForEach(group.pages) { p in
                            NavigationLink(value: p) {
                                Label(p.title, systemImage: p.icon).badge(badge(p))
                            }
                        }
                    }
                }
                Section {
                    NavigationLink(value: Page.data) { Label(Page.data.title, systemImage: Page.data.icon) }
                }
            }
            .navigationTitle("LATOYA")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 210, ideal: 240)
            #endif
        } detail: {
            NavigationStack {
                page(app.page ?? .dashboard)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) { OdometerButton() }
                        ToolbarItem(placement: .primaryAction) {
                            Button { app.showSearch = true } label: { Label("Search", systemImage: "magnifyingglass") }
                                .help("Search parts, work and pages (⌘K)")
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Menu {
                                ForEach(QuickAction.allCases) { q in
                                    Button(q.title, systemImage: q.icon) { app.quick = q }
                                }
                            } label: {
                                Label("Add", systemImage: "plus")
                            }
                            .help("Log work, a fill-up, a snag or the odometer")
                        }
                    }
            }
        }
        .sheet(item: $app.quick) { q in
            switch q {
            case .work: EntryForm(entry: nil)
            case .fuel: FuelForm(entry: nil)
            case .snag: SnagForm(snag: nil)
            case .odometer: OdometerSheet()
            }
        }
        .sheet(isPresented: $app.showSearch) { SearchView() }
        .sheet(item: Binding(get: { app.openGroup.map(GroupRef.init) }, set: { app.openGroup = $0?.code })) { g in
            GroupSheet(code: g.code)
        }
    }

    @ViewBuilder
    private func page(_ p: Page) -> some View {
        switch p {
        case .dashboard: DashboardView()
        case .planner: PlannerView()
        case .workDone: WorkDoneView()
        case .snags: SnagsView()
        case .checks: ChecklistsView()
        case .fuel: FuelView()
        case .costs: CostsView()
        case .catalog: CatalogView()
        case .wishlist: WishListView()
        case .partners: PartnersView()
        case .overland: OverlandView()
        case .power: PowerView()
        case .tires: TiresView()
        case .specs: SpecsView()
        case .facts: FactsView()
        case .data: DataView()
        }
    }

    private func badge(_ p: Page) -> Int {
        switch p {
        case .snags: snags.filter { !$0.isFixed }.count
        case .wishlist: wish.filter { $0.status != "fitted" }.count
        case .overland: overland.filter { !$0.packed }.count
        default: 0
        }
    }
}

struct GroupRef: Identifiable { let code: String; var id: String { code } }

/// Yellow Dutch number plate.
struct PlateView: View {
    var body: some View {
        HStack(spacing: 0) {
            Text("NL")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 14)
                .frame(maxHeight: .infinity)
                .background(Color(red: 0.12, green: 0.24, blue: 0.6))
            Text("JD-118-V")
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundStyle(.black)
                .padding(.horizontal, 6)
        }
        .frame(height: 24)
        .background(Color(red: 0.95, green: 0.76, blue: 0))
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// The odometer in the top bar; click to update it.
struct OdometerButton: View {
    @Environment(AppState.self) private var app
    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]

    var body: some View {
        let odo = Garage(entries: entries, readings: readings, fuel: fuel).odometer.miles
        Button { app.quick = .odometer } label: {
            Label(odo.milesText, systemImage: "speedometer").labelStyle(.titleAndIcon).monospacedDigit()
        }
        .help("Odometer (miles). Click to update.")
    }
}

/// Menu bar commands on the Mac (and keyboard shortcuts on iPad).
struct LATOYACommands: Commands {
    let app: AppState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Log Work…") { app.quick = .work }.keyboardShortcut("n")
            Button("Fuel Fill-up…") { app.quick = .fuel }.keyboardShortcut("f", modifiers: [.command, .option])
            Button("Report a Snag…") { app.quick = .snag }.keyboardShortcut("s", modifiers: [.command, .option])
            Button("Update Odometer…") { app.quick = .odometer }.keyboardShortcut("o", modifiers: [.command, .option])
        }
        CommandMenu("Go") {
            Button("Search Everything…") { app.showSearch = true }.keyboardShortcut("k")
            Divider()
            ForEach(Page.groups) { group in
                Divider()
                ForEach(group.pages) { p in
                    if let key = shortcut(p) {
                        Button(p.title) { app.go(p) }.keyboardShortcut(key)
                    } else {
                        Button(p.title) { app.go(p) }
                    }
                }
            }
            Divider()
            Button(Page.data.title) { app.go(.data) }
        }
    }

    private func shortcut(_ p: Page) -> KeyEquivalent? {
        switch p {
        case .dashboard: "1"
        case .planner: "2"
        case .workDone: "3"
        case .snags: "4"
        case .fuel: "5"
        case .catalog: "6"
        case .wishlist: "7"
        case .overland: "8"
        case .power: "9"
        default: nil
        }
    }
}
