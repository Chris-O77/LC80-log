import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct DataView: View {
    @Environment(\.modelContext) private var ctx

    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]
    @Query private var snags: [Snag]
    @Query private var wish: [WishItem]
    @Query private var custom: [CustomPart]
    @Query private var overland: [OverlandItem]
    @Query private var partners: [Partner]

    @State private var importing = false
    @State private var exporting = false
    @State private var exportFile: JSONFile?
    @State private var message: String?

    private var iCloudSignedIn: Bool { FileManager.default.ubiquityIdentityToken != nil }

    var body: some View {
        Form {
            Section {
                PageHeader(page: .data)
            }
            .listRowBackground(Color.clear)
            Section {
                if Sync.iCloudEnabled {
                    Label(iCloudSignedIn ? "Signed in to iCloud" : "Not signed in to iCloud",
                          systemImage: iCloudSignedIn ? "checkmark.icloud" : "xmark.icloud")
                        .foregroundStyle(iCloudSignedIn ? Theme.ok : Theme.warn)
                    Label(Sync.isCloud ? "Syncing through iCloud" : "Not syncing: saved on this device only",
                          systemImage: Sync.isCloud ? "arrow.triangle.2.circlepath.icloud" : "exclamationmark.icloud")
                        .foregroundStyle(Sync.isCloud ? Theme.ok : Theme.bad)
                    if let err = Sync.cloudError {
                        Text(err).font(Theme.mono(11)).foregroundStyle(Theme.muted).textSelection(.enabled)
                    }
                } else {
                    Label("Saved on this device only", systemImage: "internaldrive")
                        .foregroundStyle(Theme.muted)
                }
            } header: {
                Text("Sync")
            } footer: {
                if !Sync.iCloudEnabled {
                    Text("iCloud sync between Mac and iPhone is switched off in this build. It needs the paid Apple Developer Program; see the README to turn it on. Your data is kept and will sync once it's on.")
                } else if iCloudSignedIn {
                    Text("Everything you add is saved on this device first and synced through your private iCloud when there's a connection. Use the same Apple ID on your Mac and iPhone.")
                } else {
                    Text("Data stays on this device. Sign in to iCloud in Settings to sync between your Mac and iPhone.")
                }
            }

            Section {
                LabeledContent("Work entries", value: "\(entries.count)")
                LabeledContent("Odometer readings", value: "\(readings.count)")
                LabeledContent("Fill-ups", value: "\(fuel.count)")
                LabeledContent("Snags", value: "\(snags.count)")
                LabeledContent("Wish list", value: "\(wish.count)")
                LabeledContent("Own parts & gear", value: "\(custom.count)")
                LabeledContent("Overland kit", value: "\(overland.count)")
                LabeledContent("Garages & suppliers", value: "\(partners.count)")
                LabeledContent("Garage invoices (built in)", value: "\(Reference.shared.history.count)")
            } header: {
                Text("On this device")
            }

            Section {
                Button("Load LATOYA's data (Dec 2026)", systemImage: "car.side") {
                    do { message = try Backup.loadBundledData(into: ctx).summary }
                    catch { message = "Couldn't load it: \(error.localizedDescription)" }
                }
                Button("Import a backup…", systemImage: "square.and.arrow.down") { importing = true }
                Button("Export a backup…", systemImage: "square.and.arrow.up") {
                    do {
                        exportFile = JSONFile(data: try Backup.exportData(from: ctx))
                        exporting = true
                    } catch {
                        message = "Export failed: \(error.localizedDescription)"
                    }
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("The app has LATOYA's records built in, as they stood on 3 Dec 2026 (odometer 227,564 mi). The Mac loads them on first launch; iCloud copies them to your other devices. For anything newer from the LATOYA Garage web page, press Backup there and import that file here. Records already present are skipped.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Data & sync")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    message = try Backup.importData(data, into: ctx).summary
                } catch {
                    message = "Import failed: \(error.localizedDescription)"
                }
            case .failure(let error):
                message = "Couldn't open the file: \(error.localizedDescription)"
            }
        }
        .fileExporter(isPresented: $exporting, document: exportFile, contentType: .json,
                      defaultFilename: "LATOYA backup \(Day.string(.now)).json") { result in
            if case .failure(let error) = result { message = "Export failed: \(error.localizedDescription)" }
        }
        .alert("Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }
}
