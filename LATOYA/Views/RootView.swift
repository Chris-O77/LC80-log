import SwiftUI
import SwiftData

enum Page: String, CaseIterable, Identifiable, Hashable {
    case dashboard, planner, log, fuel, snags, data
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .planner: "Service planner"
        case .log: "Work log"
        case .fuel: "Fuel log"
        case .snags: "Snag list"
        case .data: "Data & sync"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.67percent"
        case .planner: "calendar.badge.clock"
        case .log: "wrench.and.screwdriver"
        case .fuel: "fuelpump"
        case .snags: "exclamationmark.triangle"
        case .data: "icloud"
        }
    }
}

/// Sidebar on Mac and iPad; on iPhone the same list becomes the start screen.
struct RootView: View {
    @State private var page: Page? = .dashboard
    @Query private var snags: [Snag]

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                Section {
                    ForEach([Page.dashboard, .planner, .log, .fuel, .snags]) { p in
                        NavigationLink(value: p) {
                            Label(p.title, systemImage: p.icon)
                                .badge(p == .snags ? snags.filter { !$0.isFixed }.count : 0)
                        }
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LATOYA").font(.title2.weight(.bold)).foregroundStyle(.primary)
                        Text("Land Cruiser HDJ80R · JD-118-V").font(.caption).foregroundStyle(.secondary)
                    }
                    .textCase(nil)
                    .padding(.bottom, 6)
                }
                Section {
                    NavigationLink(value: Page.data) { Label(Page.data.title, systemImage: Page.data.icon) }
                }
            }
            .navigationTitle("LATOYA")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
            #endif
        } detail: {
            NavigationStack {
                switch page ?? .dashboard {
                case .dashboard: DashboardView(page: $page)
                case .planner: PlannerView()
                case .log: LogView()
                case .fuel: FuelView()
                case .snags: SnagsView()
                case .data: DataView()
                }
            }
        }
    }
}
