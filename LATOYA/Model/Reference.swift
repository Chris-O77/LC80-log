import Foundation

/// Read-only data bundled with the app: the truck's build data, the garage
/// invoices from before the app existed, the service schedule and the
/// Toyota parts catalogue. It ships in Resources/reference.json and is never
/// written to iCloud, so it can't be duplicated by syncing.
struct Reference: Decodable {
    let vehicle: [String: String]
    let zones: [String: String]
    let history: [HistoryJob]
    let schedule: [ScheduleItem]
    let catalog: [CatalogGroup]
    let suggestedSpares: [Spare]

    static let shared: Reference = {
        guard let url = Bundle.main.url(forResource: "reference", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let ref = try? JSONDecoder().decode(Reference.self, from: data)
        else {
            assertionFailure("reference.json is missing or invalid")
            return Reference(vehicle: [:], zones: [:], history: [], schedule: [], catalog: [], suggestedSpares: [])
        }
        return ref
    }()

    func zoneName(_ key: String) -> String { zones[key] ?? "" }

    var sortedZones: [(key: String, name: String)] {
        zones.map { (key: $0.key, name: $0.value) }.sorted { $0.name < $1.name }
    }

    func catalogGroup(_ code: String) -> CatalogGroup? { catalog.first { $0.code == code } }
    func scheduleItem(_ key: String) -> ScheduleItem? { schedule.first { $0.key == key } }
}

struct HistoryJob: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let date: String
    let miles: Int?
    let shop: String
    let cost: Double
    let invoice: String
    let note: String
    let items: String
    let group: String
    let resets: [String]

    var day: Date { Day.parse(date) ?? .distantPast }
    var itemLines: [String] { items.split(separator: "\n").map(String.init) }
}

struct ScheduleItem: Decodable, Identifiable, Hashable {
    let key: String
    let name: String
    let miles: Int?
    let months: Int?
    let group: String
    let tip: String
    var id: String { key }
}

struct CatalogGroup: Decodable, Identifiable, Hashable {
    let code: String
    let name: String
    let section: String
    let url: String
    let partNumbers: [PartNumber]
    var id: String { code }
}

struct PartNumber: Decodable, Hashable {
    let pn: String
    let name: String
}

struct Spare: Decodable, Hashable {
    let group: String
    let name: String
    let pn: String
    let qty: Int
    let why: String
}
