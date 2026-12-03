import Foundation
import SwiftData

// Every model follows the CloudKit rules for SwiftData:
// each attribute has a default value or is optional, there are no unique
// constraints and no relationships. Records are linked by `uid` strings.

/// A job you log yourself (the bundled garage invoices live in Reference.json).
@Model
final class ServiceEntry {
    var uid: String = UUID().uuidString
    var title: String = ""
    var date: Date = Date.now
    var miles: Int? = nil
    var shop: String = ""
    var cost: Double = 0
    var invoice: String = ""
    var items: String = ""
    var note: String = ""
    var group: String = ""
    var zone: String = ""
    /// Schedule keys this job resets, comma separated (e.g. "oil,airf").
    var resetsRaw: String = ""
    var created: Date = Date.now

    init() {}

    var resets: [String] {
        get { resetsRaw.split(separator: ",").map { String($0) }.filter { !$0.isEmpty } }
        set { resetsRaw = newValue.joined(separator: ",") }
    }

    var itemLines: [String] {
        items.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

@Model
final class OdometerReading {
    var uid: String = UUID().uuidString
    var miles: Int = 0
    var date: Date = Date.now
    var source: String = ""

    init() {}
}

@Model
final class FuelEntry {
    var uid: String = UUID().uuidString
    var date: Date = Date.now
    var miles: Int = 0
    var litres: Double = 0
    var cost: Double? = nil
    var full: Bool = true
    var note: String = ""

    init() {}
}

@Model
final class Snag {
    var uid: String = UUID().uuidString
    var title: String = ""
    var zone: String = ""
    /// "watch", "soon" or "urgent"
    var severity: String = "watch"
    var date: Date = Date.now
    var miles: Int? = nil
    var note: String = ""
    /// "open" or "fixed"
    var status: String = "open"
    var fixedDate: Date? = nil

    init() {}

    var isFixed: Bool { status == "fixed" }
}

/// Your own interval for a schedule item. A nil value with the `set` flag on
/// means "switched off" (for example no mileage interval for brake fluid).
@Model
final class IntervalOverride {
    var key: String = ""
    var milesSet: Bool = false
    var miles: Int? = nil
    var monthsSet: Bool = false
    var months: Int? = nil

    init() {}
}

// Collections from the web app that get their own screens in round 2.
// They are imported now so nothing from the backup is lost.

@Model
final class WishItem {
    var uid: String = UUID().uuidString
    var name: String = ""
    var group: String = ""
    var partNumber: String = ""
    var qty: Int = 1
    var priority: String = "Normal"
    var status: String = "research"
    var note: String = ""
    var searchTerms: String = ""
    var customId: String = ""
    /// "Any", "Original only" or "Aftermarket ok"
    var quality: String = "Any"
    var added: Date = Date.now

    init() {}

    var terms: [String] {
        get { searchTerms.split(separator: "\n").map(String.init).filter { !$0.isEmpty } }
        set { searchTerms = newValue.joined(separator: "\n") }
    }
}

@Model
final class CustomPart {
    var uid: String = UUID().uuidString
    var name: String = ""
    var brand: String = ""
    var category: String = ""
    var zone: String = ""
    var partNumber: String = ""
    var notes: String = ""
    /// One link per line: "label|url"
    var links: String = ""
    var added: Date = Date.now

    init() {}

    var linkList: [(label: String, url: URL)] {
        links.split(separator: "\n").compactMap { line in
            let p = line.split(separator: "|", maxSplits: 1).map(String.init)
            let raw = p.count == 2 ? p[1] : p.first ?? ""
            guard let u = URL(string: raw.trimmingCharacters(in: .whitespaces)), u.scheme != nil else { return nil }
            return (p.count == 2 ? p[0] : "", u)
        }
    }
}

@Model
final class OverlandItem {
    var uid: String = UUID().uuidString
    var name: String = ""
    var kind: String = "gear"
    var qty: Int = 1
    var packed: Bool = false
    var partNumber: String = ""
    var group: String = ""
    var note: String = ""
    var customId: String = ""
    var added: Date = Date.now

    init() {}
}

@Model
final class Partner {
    var uid: String = UUID().uuidString
    var name: String = ""
    var city: String = ""
    var country: String = ""
    var phone: String = ""
    var email: String = ""
    var contact: String = ""
    var customerNo: String = ""
    var rate: String = ""
    var specialties: String = ""
    var notes: String = ""
    var kind: String = ""
    var street: String = ""
    var postcode: String = ""
    var website: String = ""
    var kvk: String = ""
    var hours: String = ""
    /// Names as they appear on invoices, comma separated, for the visit history.
    var matchNames: String = ""
    /// The full record from the web app as JSON, so no field is lost.
    var json: String = ""

    init() {}
}

/// Your own reference values: tyre pressures, the oil you buy, phone numbers.
@Model
final class GloveNote {
    var uid: String = UUID().uuidString
    var label: String = ""
    var value: String = ""

    init() {}
}

/// Free-form JSON stored under a key: price research per part group,
/// checklist state, glovebox, tyres and photo pins from the web app.
@Model
final class StoredBlob {
    var key: String = ""
    var json: String = ""
    var updated: Date = Date.now

    init() {}
}

enum Store {
    static let models: [any PersistentModel.Type] = [
        ServiceEntry.self, OdometerReading.self, FuelEntry.self, Snag.self, IntervalOverride.self,
        WishItem.self, CustomPart.self, OverlandItem.self, Partner.self, GloveNote.self, StoredBlob.self,
    ]
}

extension Partner {
    var addressLine: String {
        [street, [postcode, city].filter { !$0.isEmpty }.joined(separator: " "), country].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    var matchList: [String] {
        let m = matchNames.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return m.isEmpty ? [name] : m
    }

    /// Fill the newer fields from the web page's full record (kept in `json`).
    func fillFromJSON() {
        guard let d = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { return }
        func s(_ k: String) -> String { (d[k] as? String) ?? "" }
        if kind.isEmpty { kind = s("type") }
        if street.isEmpty { street = s("street") }
        if postcode.isEmpty { postcode = s("postcode") }
        if website.isEmpty { website = s("website") }
        if kvk.isEmpty { kvk = s("kvk") }
        if hours.isEmpty { hours = s("hours") }
        if matchNames.isEmpty, let m = d["match"] as? [String] { matchNames = m.joined(separator: ", ") }
    }
}

/// Typed access to StoredBlob JSON.
enum Blob {
    static func read<T: Decodable>(_ key: String, as type: T.Type, from blobs: [StoredBlob]) -> T? {
        guard let b = blobs.first(where: { $0.key == key }) else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(b.json.utf8))
    }

    @MainActor
    static func write<T: Encodable>(_ key: String, _ value: T, blobs: [StoredBlob], ctx: ModelContext) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let json = String(decoding: data, as: UTF8.self)
        if let b = blobs.first(where: { $0.key == key }) {
            b.json = json
            b.updated = .now
        } else {
            let b = StoredBlob()
            b.key = key
            b.json = json
            ctx.insert(b)
        }
    }
}

/// Checklist ticks ("weekly:3") and the date each list was last finished.
struct ChecklistState: Codable {
    var ticks: [String: Bool] = [:]
    var done: [String: String] = [:]
}

struct CurrentTyres: Codable {
    var size = "275/70R16"
    var brand = "BFGoodrich All-Terrain T/A KO2"
    var fitted = ""
    var note = "Brand from the photos; size assumed factory, change it if different"
}
