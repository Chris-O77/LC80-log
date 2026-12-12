import SwiftUI
import SwiftData

/// iCloud sync needs the paid Apple Developer Program. To turn it on:
/// set this to true and copy the two files from Support/iCloud/ over
/// LATOYA/LATOYA.entitlements and LATOYA/LATOYA-macOS.entitlements (see README).
enum Sync {
    static let iCloudEnabled = true
}

@main
struct LATOYAApp: App {
    @State private var app = AppState()

    init() { Theme.registerFonts() }

    let container: ModelContainer = {
        let schema = Schema(Store.models)
        // .automatic syncs through the iCloud container in the entitlements.
        // Without an iCloud account it simply stores on this device.
        let cloud = ModelConfiguration(schema: schema, cloudKitDatabase: Sync.iCloudEnabled ? .automatic : .none)
        if let c = try? ModelContainer(for: schema, configurations: [cloud]) { return c }
        let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [local])
        } catch {
            fatalError("Could not open the data store: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .task { Backup.loadBundledDataIfNeeded(into: container.mainContext) }
                .tint(Theme.accent)
                .font(.lBody)
        }
        .modelContainer(container)
        .commands { LATOYACommands(app: app) }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 860)
        #endif
    }
}
