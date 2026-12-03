import SwiftUI
import SwiftData

@main
struct LATOYAApp: App {
    let container: ModelContainer = {
        let schema = Schema(Store.models)
        // .automatic syncs through the iCloud container in the entitlements.
        // Without an iCloud account it simply stores on this device.
        let cloud = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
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
        }
        .modelContainer(container)
        #if os(macOS)
        .defaultSize(width: 1180, height: 780)
        #endif
    }
}
