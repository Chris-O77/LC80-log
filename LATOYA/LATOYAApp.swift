import SwiftUI
import SwiftData

/// iCloud sync needs the paid Apple Developer Program. To turn it on:
/// set this to true and copy the two files from Support/iCloud/ over
/// LATOYA/LATOYA.entitlements and LATOYA/LATOYA-macOS.entitlements (see README).
enum Sync {
    static let iCloudEnabled = true
    /// True when the store really opened with iCloud (not the local fallback).
    static var isCloud = false
    /// Why iCloud could not be used, if it fell back to local storage.
    static var cloudError: String?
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
        do {
            let c = try ModelContainer(for: schema, configurations: [cloud])
            Sync.isCloud = Sync.iCloudEnabled
            return c
        } catch {
            Sync.cloudError = String(describing: error)
            print("iCloud store failed, using local storage: \(error)")
        }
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
