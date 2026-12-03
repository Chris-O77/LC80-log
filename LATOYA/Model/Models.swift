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
    var added: Date = Date.now

    init() {}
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
    /// The full record from the web app as JSON, so no field is lost.
    var json: String = ""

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
        WishItem.self, CustomPart.self, OverlandItem.self, Partner.self, StoredBlob.self,
    ]
}
