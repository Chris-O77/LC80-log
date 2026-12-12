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
        shell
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

    #if os(macOS)
    /// The web page's layout: dark sidebar on the left, a top bar, pages on a grey canvas.
    private var shell: some View {
        HStack(spacing: 0) {
            Sidebar(badge: badge)
                .frame(width: 252)
            VStack(spacing: 0) {
                TopBar()
                NavigationStack {
                    page(app.page ?? .dashboard)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.bg)
                }
                .id(app.page)
            }
            .background(Theme.bg.ignoresSafeArea())
        }
        .scrollContentBackground(.hidden)
        .frame(minWidth: 980, minHeight: 620)
    }
    #else
    private var shell: some View {
        @Bindable var app = app
        return NavigationSplitView {
            List(selection: $app.page) {
                Section {
                    EmptyView()
                } header: {
                    HStack(spacing: 10) {
                        PlateView()
                        VStack(alignment: .leading, spacing: 1) {
                            Text("LATOYA").font(Theme.display(20, .bold)).tracking(2).foregroundStyle(Theme.ink)
                            Text("HDJ80R VX · 1HD-FT").font(.lCaption).foregroundStyle(Theme.muted)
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
        } detail: {
            NavigationStack {
                page(app.page ?? .dashboard)
                    .scrollContentBackground(.hidden)
                    .background(Theme.bg)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) { OdometerButton() }
                        ToolbarItem(placement: .primaryAction) {
                            Button { app.showSearch = true } label: { Label("Search", systemImage: "magnifyingglass") }
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Menu {
                                ForEach(QuickAction.allCases) { q in
                                    Button(q.title, systemImage: q.icon) { app.quick = q }
                                }
                            } label: {
                                Label("Add", systemImage: "plus")
                            }
                        }
                    }
            }
        }
    }
    #endif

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

/// Yellow Dutch number plate, as in the web page's sidebar.
struct PlateView: View {
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 1) {
                Spacer(minLength: 0)
                Text("NL").font(.system(size: 7, weight: .bold)).foregroundStyle(.white)
            }
            .padding(.bottom, 3)
            .frame(width: 13)
            .frame(maxHeight: .infinity)
            .background(Theme.eu)
            Text("JD-118-V")
                .font(Theme.display(16, .bold))
                .tracking(0.4)
                .foregroundStyle(Color(hex: 0x111111))
                .padding(.horizontal, 7)
        }
        .frame(height: 26)
        .background(Theme.plate)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.black.opacity(0.5), lineWidth: 1))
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

#if os(macOS)
// MARK: - Mac sidebar and top bar (the web page's layout)

private struct Sidebar: View {
    @Environment(AppState.self) private var app
    let badge: (Page) -> Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                PlateView()
                VStack(alignment: .leading, spacing: 1) {
                    Text("LATOYA")
                        .font(Theme.display(21, .bold))
                        .tracking(2.1)
                        .foregroundStyle(Theme.sideInk)
                    Text("HDJ80R VX · 1HD-FT")
                        .font(Theme.sans(11))
                        .foregroundStyle(Theme.sideMuted)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Page.groups) { group in
                        Text(group.name.uppercased())
                            .font(Theme.sans(10.5, .semibold))
                            .tracking(1.6)
                            .foregroundStyle(Theme.sideMuted)
                            .padding(.horizontal, 22)
                            .padding(.top, 16)
                            .padding(.bottom, 5)
                        ForEach(group.pages) { p in link(p) }
                    }
                }
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)

            Rectangle().fill(Theme.sideLine).frame(height: 1).padding(.horizontal, 14)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Circle().fill(Sync.iCloudEnabled ? Theme.ok : Theme.plate).frame(width: 7, height: 7)
                    Text(Sync.iCloudEnabled ? "Synced with iCloud" : "Saved on this Mac only")
                        .font(Theme.sans(12))
                        .foregroundStyle(Theme.sideMuted)
                }
                Button { app.go(.data) } label: {
                    Text("Back up all data")
                        .font(Theme.sans(13, .semibold))
                        .foregroundStyle(Theme.sideInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(app.page == .data ? Theme.sideHi : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.sideLine))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.side.ignoresSafeArea())
    }

    private func link(_ p: Page) -> some View {
        let on = (app.page ?? .dashboard) == p
        let n = badge(p)
        return Button { app.go(p) } label: {
            HStack(spacing: 11) {
                Image(systemName: p.icon)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                    .foregroundStyle(on ? Theme.plate : Theme.sideMuted)
                Text(p.title)
                    .font(Theme.sans(14, on ? .semibold : .medium))
                    .foregroundStyle(on ? Color.white : Theme.sideInk)
                Spacer(minLength: 4)
                if n > 0 {
                    Text("\(n)")
                        .font(Theme.mono(11))
                        .foregroundStyle(Color(hex: 0x111111))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Theme.plate, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(on ? Theme.sideHi : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .overlay(alignment: .leading) {
                if on {
                    UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 2, topTrailingRadius: 2)
                        .fill(Theme.plate)
                        .frame(width: 4)
                        .offset(x: -12)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
    }
}

private struct TopBar: View {
    @Environment(AppState.self) private var app
    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]

    var body: some View {
        let p = app.page ?? .dashboard
        let odo = Garage(entries: entries, readings: readings, fuel: fuel).odometer.miles
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text((p == .data ? "Settings" : p.groupName).uppercased())
                    .font(Theme.sans(10.5, .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Theme.muted)
                Text(p.title.uppercased())
                    .font(Theme.display(20, .bold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
            }
            .frame(minWidth: 130, alignment: .leading)

            Button { app.showSearch = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                    Text("Search parts, work, pages…").font(Theme.sans(14)).foregroundStyle(Theme.muted)
                    Spacer(minLength: 8)
                    Text("⌘K")
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Theme.sunk, in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: 400)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Search parts, work and pages (⌘K)")

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 0) {
                Text("ODOMETER")
                    .font(Theme.sans(10.5, .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Theme.muted)
                Text("\(odo.formatted()) mi")
                    .font(Theme.mono(16))
                    .foregroundStyle(Theme.ink)
            }
            Button("Update") { app.quick = .odometer }
                .buttonStyle(.plain)
                .font(Theme.sans(15, .semibold))
                .foregroundStyle(Theme.accent)
                .help("Enter a new odometer reading")

            Menu {
                ForEach(QuickAction.allCases) { q in
                    Button(q.title, systemImage: q.icon) { app.quick = q }
                }
            } label: {
                Text("+ Add").font(Theme.sans(14, .semibold))
            }
            .menuStyle(.button)
            .buttonStyle(.borderedProminent)
            .menuIndicator(.hidden)
            .tint(Theme.accent)
            .fixedSize()
            .help("Log work, a fill-up, a snag or the odometer")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(Theme.bg.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}
#endif
