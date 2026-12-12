import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Reads the "LATOYA backup <date>.json" file that the LATOYA Garage web page
/// exports (Backup button), and writes the same format back out.
/// Importing skips records whose id is already in the store, so running it
/// twice does no harm. Still: import on ONE device only and let iCloud sync it.
enum Backup {
    struct ImportResult {
        var counts: [String: Int] = [:]
        var skipped = 0
        var summary: String {
            let parts = counts.filter { $0.value > 0 }.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }
            let added = parts.isEmpty ? "Nothing new to add." : "Added " + parts.joined(separator: ", ") + "."
            return skipped > 0 ? added + " \(skipped) already present." : added
        }
        mutating func add(_ k: String) { counts[k, default: 0] += 1 }
    }

    enum Failure: LocalizedError {
        case notABackup
        var errorDescription: String? { "This file isn't a LATOYA backup." }
    }

    // MARK: Import

    @MainActor
    static func importData(_ data: Data, into ctx: ModelContext) throws -> ImportResult {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["log"] != nil || root["odometer"] != nil || root["wishlist"] != nil
        else { throw Failure.notABackup }

        var r = ImportResult()
        func existing<T: PersistentModel>(_ t: T.Type, _ key: (T) -> String) -> Set<String> {
            Set(((try? ctx.fetch(FetchDescriptor<T>())) ?? []).map(key))
        }

        // Odometer
        if let o = root["odometer"] as? [String: Any], let m = int(o["miles"]), m > 0 {
            let have = existing(OdometerReading.self) { "\($0.miles)" }
            if have.contains("\(m)") { r.skipped += 1 } else {
                let x = OdometerReading()
                x.uid = "odo-\(m)"
                x.miles = m
                x.date = Day.parse(str(o["date"])) ?? .now
                x.source = str(o["src"])
                ctx.insert(x)
                r.add("odometer reading")
            }
        }

        // Intervals: {"oil": {"mo": 12}, "valves": {"mi": null}}
        if let iv = root["intervals"] as? [String: Any] {
            let have = (try? ctx.fetch(FetchDescriptor<IntervalOverride>())) ?? []
            for (key, v) in iv {
                guard let d = v as? [String: Any], !d.isEmpty else { continue }
                let o: IntervalOverride
                if let found = have.first(where: { $0.key == key }) {
                    o = found
                } else {
                    o = IntervalOverride()
                    o.key = key
                    ctx.insert(o)
                    r.add("interval")
                }
                if d.keys.contains("mi") { o.milesSet = true; o.miles = int(d["mi"]) }
                if d.keys.contains("mo") { o.monthsSet = true; o.months = int(d["mo"]) }
            }
        }

        // Work log
        let haveLog = existing(ServiceEntry.self) { $0.uid }
        for d in list(root["log"]) {
            let id = str(d["id"])
            if !id.isEmpty, haveLog.contains(id) { r.skipped += 1; continue }
            let e = ServiceEntry()
            if !id.isEmpty { e.uid = id }
            e.title = str(d["title"])
            e.date = Day.parse(str(d["date"])) ?? .now
            e.miles = int(d["miles"])
            e.shop = str(d["shop"])
            e.cost = double(d["cost"]) ?? 0
            e.invoice = str(d["invoice"])
            e.items = str(d["items"])
            e.note = str(d["note"])
            e.group = str(d["group"])
            e.zone = str(d["zone"])
            e.resets = strings(d["resets"])
            e.created = Day.parse(str(d["created"])) ?? .now
            ctx.insert(e)
            r.add("work entries")
        }

        // Fuel
        let haveFuel = existing(FuelEntry.self) { $0.uid }
        for d in list(root["fuel"]) {
            let id = str(d["id"])
            if !id.isEmpty, haveFuel.contains(id) { r.skipped += 1; continue }
            let f = FuelEntry()
            if !id.isEmpty { f.uid = id }
            f.date = Day.parse(str(d["date"])) ?? .now
            f.miles = int(d["miles"]) ?? 0
            f.litres = double(d["litres"]) ?? 0
            f.cost = double(d["cost"])
            f.full = bool(d["full"]) ?? true
            f.note = str(d["note"])
            ctx.insert(f)
            r.add("fill-ups")
        }

        // Snags
        let haveSnag = existing(Snag.self) { $0.uid }
        for d in list(root["snags"]) {
            let id = str(d["id"])
            if !id.isEmpty, haveSnag.contains(id) { r.skipped += 1; continue }
            let s = Snag()
            if !id.isEmpty { s.uid = id }
            s.title = str(d["title"])
            s.zone = str(d["zone"])
            s.severity = str(d["sev"]).isEmpty ? "watch" : str(d["sev"])
            s.date = Day.parse(str(d["date"])) ?? .now
            s.miles = int(d["miles"])
            s.note = str(d["note"])
            s.status = str(d["status"]) == "fixed" ? "fixed" : "open"
            s.fixedDate = Day.parse(str(d["fixed"]))
            ctx.insert(s)
            r.add("snags")
        }

        // Wish list
        let haveWish = existing(WishItem.self) { $0.uid }
        for d in list(root["wishlist"]) {
            let id = str(d["id"])
            if !id.isEmpty, haveWish.contains(id) { r.skipped += 1; continue }
            let w = WishItem()
            if !id.isEmpty { w.uid = id }
            w.name = str(d["name"])
            w.group = str(d["group"])
            w.partNumber = str(d["pn"])
            w.qty = int(d["qty"]) ?? 1
            w.priority = str(d["prio"]).isEmpty ? "Normal" : str(d["prio"])
            let st = str(d["status"]).lowercased()
            w.status = ["want", "research", "ordered", "fitted"].contains(st) ? st : (st.isEmpty ? "research" : "want")
            w.note = str(d["note"])
            w.searchTerms = strings(d["terms"]).joined(separator: "\n")
            w.customId = str(d["customId"])
            let q = str(d["quality"])
            w.quality = q.isEmpty ? "Any" : (q == "OEM only" ? "Original only" : q)
            w.added = Day.parse(str(d["added"])) ?? .now
            ctx.insert(w)
            r.add("wish-list items")
        }

        // Own parts & gear
        let haveCustom = existing(CustomPart.self) { $0.uid }
        for d in list(root["custom"]) {
            let id = str(d["id"])
            if !id.isEmpty, haveCustom.contains(id) { r.skipped += 1; continue }
            let c = CustomPart()
            if !id.isEmpty { c.uid = id }
            c.name = str(d["name"])
            c.brand = str(d["brand"])
            c.category = str(d["cat"])
            c.zone = str(d["zone"])
            c.partNumber = str(d["pn"])
            c.notes = str(d["notes"])
            c.links = list(d["links"]).map { "\(str($0["label"]))|\(str($0["url"]))" }.joined(separator: "\n")
            c.added = Day.parse(str(d["added"])) ?? .now
            ctx.insert(c)
            r.add("own parts")
        }

        // Overland kit
        let haveOver = existing(OverlandItem.self) { $0.uid }
        for d in list(root["overland"]) {
            let id = str(d["id"])
            if !id.isEmpty, haveOver.contains(id) { r.skipped += 1; continue }
            let o = OverlandItem()
            if !id.isEmpty { o.uid = id }
            o.name = str(d["name"])
            o.kind = str(d["type"]).isEmpty ? "gear" : str(d["type"])
            o.qty = int(d["qty"]) ?? 1
            o.packed = bool(d["packed"]) ?? false
            o.partNumber = str(d["pn"])
            o.group = str(d["group"])
            o.note = str(d["note"])
            o.customId = str(d["customId"])
            o.added = Day.parse(str(d["added"])) ?? .now
            ctx.insert(o)
            r.add("overland items")
        }

        // Garages & suppliers
        let havePartner = existing(Partner.self) { $0.uid }
        for d in list(root["partners"]) {
            let id = str(d["id"])
            if !id.isEmpty, havePartner.contains(id) { r.skipped += 1; continue }
            let p = Partner()
            if !id.isEmpty { p.uid = id }
            p.name = str(d["name"])
            p.city = str(d["city"])
            p.country = str(d["country"])
            p.phone = str(d["phone"])
            p.email = str(d["email"])
            p.contact = str(d["contact"])
            p.customerNo = str(d["customerNo"])
            p.rate = str(d["rate"])
            p.specialties = str(d["specialties"])
            p.notes = str(d["notes"])
            p.json = jsonString(d)
            p.fillFromJSON()
            ctx.insert(p)
            r.add("partners")
        }

        // Everything else is kept as JSON under a key.
        let haveBlobs = (try? ctx.fetch(FetchDescriptor<StoredBlob>())) ?? []
        func blob(_ key: String, _ value: Any?) {
            guard let value, !(value is NSNull) else { return }
            let json = jsonString(value)
            if let b = haveBlobs.first(where: { $0.key == key }) {
                if b.json != json { b.json = json; b.updated = .now }
            } else {
                let b = StoredBlob(); b.key = key; b.json = json; ctx.insert(b); r.add("other records")
            }
        }
        for key in ["checks", "tires", "pins"] { blob(key, root[key]) }

        // Glovebox notes
        let haveGlove = existing(GloveNote.self) { $0.uid }
        for d in list(root["glove"]) {
            let id = str(d["id"])
            if !id.isEmpty, haveGlove.contains(id) { r.skipped += 1; continue }
            let g = GloveNote()
            if !id.isEmpty { g.uid = id }
            g.label = str(d["label"])
            g.value = str(d["value"])
            ctx.insert(g)
            r.add("glovebox notes")
        }
        // research arrives as a list of {id, options:[…]} or a map keyed by group
        if let rs = root["research"] as? [[String: Any]] {
            for d in rs { blob("research/" + str(d["id"]), d) }
        } else if let rs = root["research"] as? [String: Any] {
            for (k, v) in rs { blob("research/" + k, v) }
        }

        try ctx.save()
        return r
    }

    // MARK: Bundled data

    /// LATOYA's records as they stood on the web page (Resources/seed.json).
    @MainActor
    static func loadBundledData(into ctx: ModelContext) throws -> ImportResult {
        guard let url = Bundle.main.url(forResource: "seed", withExtension: "json") else { throw Failure.notABackup }
        return try importData(Data(contentsOf: url), into: ctx)
    }

    /// On the Mac's first launch with an empty store, load the bundled data.
    /// Only the Mac does this automatically: if two devices did it before
    /// iCloud had synced, each record would arrive twice. Other devices get
    /// the data through iCloud, or with the button on the Data & sync screen.
    @MainActor
    static func loadBundledDataIfNeeded(into ctx: ModelContext) {
        // Partners imported before the address fields existed get them from their stored record.
        for p in (try? ctx.fetch(FetchDescriptor<Partner>())) ?? [] where p.street.isEmpty && !p.json.isEmpty {
            p.fillFromJSON()
        }
        #if os(macOS)
        let flag = "bundledDataLoaded-2026-12"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        UserDefaults.standard.set(true, forKey: flag)
        let entries = (try? ctx.fetchCount(FetchDescriptor<ServiceEntry>())) ?? 0
        let wishes = (try? ctx.fetchCount(FetchDescriptor<WishItem>())) ?? 0
        guard entries == 0, wishes == 0 else { return }
        _ = try? loadBundledData(into: ctx)
        #endif
    }

    // MARK: Export (same shape as the web page's backup)

    @MainActor
    static func exportData(from ctx: ModelContext) throws -> Data {
        func all<T: PersistentModel>(_ t: T.Type) -> [T] { (try? ctx.fetch(FetchDescriptor<T>())) ?? [] }
        let g = Garage(readings: all(OdometerReading.self))
        var root: [String: Any] = [
            "vehicle": Reference.shared.vehicle,
            "exported": ISO8601DateFormatter().string(from: .now),
            "odometer": ["miles": g.odometer.miles, "date": Day.string(g.odometer.date ?? .now), "src": "LATOYA app"],
        ]
        var iv: [String: Any] = [:]
        for o in all(IntervalOverride.self) {
            var d: [String: Any] = [:]
            if o.milesSet { d["mi"] = orNull(o.miles) }
            if o.monthsSet { d["mo"] = orNull(o.months) }
            iv[o.key] = d
        }
        root["intervals"] = iv
        root["log"] = all(ServiceEntry.self).map { e -> [String: Any] in
            ["id": e.uid, "title": e.title, "date": Day.string(e.date), "miles": orNull(e.miles),
             "shop": e.shop, "cost": e.cost, "invoice": e.invoice, "items": e.items, "note": e.note,
             "group": e.group, "zone": e.zone, "resets": e.resets, "created": Day.string(e.created)]
        }
        root["fuel"] = all(FuelEntry.self).map { f -> [String: Any] in
            ["id": f.uid, "date": Day.string(f.date), "miles": f.miles, "litres": f.litres,
             "cost": orNull(f.cost), "full": f.full, "note": f.note]
        }
        root["snags"] = all(Snag.self).map { s -> [String: Any] in
            ["id": s.uid, "title": s.title, "zone": s.zone, "sev": s.severity, "date": Day.string(s.date),
             "miles": orNull(s.miles), "note": s.note, "status": s.status,
             "fixed": orNull(s.fixedDate.map(Day.string))]
        }
        root["wishlist"] = all(WishItem.self).map { w -> [String: Any] in
            ["id": w.uid, "name": w.name, "group": w.group, "pn": w.partNumber, "qty": w.qty, "prio": w.priority,
             "status": w.status, "note": w.note, "customId": w.customId, "added": Day.string(w.added), "quality": w.quality,
             "terms": w.searchTerms.split(separator: "\n").map(String.init)]
        }
        root["custom"] = all(CustomPart.self).map { c -> [String: Any] in
            let links = c.links.split(separator: "\n").map { line -> [String: String] in
                let p = line.split(separator: "|", maxSplits: 1).map(String.init)
                return p.count == 2 ? ["label": p[0], "url": p[1]] : ["label": "", "url": String(line)]
            }
            return ["id": c.uid, "name": c.name, "brand": c.brand, "cat": c.category, "zone": c.zone,
                    "pn": c.partNumber, "notes": c.notes, "links": links, "added": Day.string(c.added)]
        }
        root["overland"] = all(OverlandItem.self).map { o -> [String: Any] in
            ["id": o.uid, "name": o.name, "type": o.kind, "qty": o.qty, "packed": o.packed,
             "pn": o.partNumber, "group": o.group, "note": o.note, "customId": o.customId]
        }
        root["partners"] = all(Partner.self).map { p -> Any in
            var d = ((try? JSONSerialization.jsonObject(with: Data(p.json.utf8))) as? [String: Any]) ?? [:]
            let fields: [String: Any] = [
                "id": p.uid, "name": p.name, "type": p.kind, "street": p.street, "postcode": p.postcode,
                "city": p.city, "country": p.country, "phone": p.phone, "email": p.email, "website": p.website,
                "contact": p.contact, "customerNo": p.customerNo, "rate": p.rate, "kvk": p.kvk, "hours": p.hours,
                "specialties": p.specialties, "notes": p.notes, "match": p.matchList,
            ]
            d.merge(fields) { _, new in new }
            return d
        }
        root["glove"] = all(GloveNote.self).map { ["id": $0.uid, "label": $0.label, "value": $0.value] }
        var research: [Any] = []
        for b in all(StoredBlob.self) {
            guard let v = try? JSONSerialization.jsonObject(with: Data(b.json.utf8), options: .fragmentsAllowed) else { continue }
            if b.key.hasPrefix("research/") { research.append(v) } else { root[b.key] = v }
        }
        root["research"] = research
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    // MARK: Loose JSON helpers

    private static func orNull<T>(_ v: T?) -> Any { v.map { $0 as Any } ?? NSNull() }

    private static func str(_ v: Any?) -> String {
        switch v {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        default: return ""
        }
    }
    private static func double(_ v: Any?) -> Double? {
        switch v {
        case let n as NSNumber: return n.doubleValue
        case let s as String: return Double(s.replacingOccurrences(of: ",", with: "."))
        default: return nil
        }
    }
    private static func int(_ v: Any?) -> Int? { double(v).map { Int($0.rounded()) } }
    private static func bool(_ v: Any?) -> Bool? { (v as? NSNumber)?.boolValue }
    private static func list(_ v: Any?) -> [[String: Any]] { v as? [[String: Any]] ?? [] }
    private static func strings(_ v: Any?) -> [String] { (v as? [Any])?.map { str($0) }.filter { !$0.isEmpty } ?? [] }
    private static func jsonString(_ v: Any) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: v, options: [.sortedKeys, .fragmentsAllowed]) else { return "" }
        return String(decoding: d, as: UTF8.self)
    }
}

/// Wraps JSON data for SwiftUI's file exporter and importer.
struct JSONFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
