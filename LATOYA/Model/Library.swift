import Foundation
import SwiftUI

/// Everything the pages show that isn't your own data: the parts catalogue
/// with locations on the photos, the garage jobs with their pins, power and
/// tyre figures, facts, the quiz, checklists and specs (Resources/content.json).
struct Library: Decodable {
    let partsouqVin: String
    let sections: [CatalogSection]
    let groups: [PartGroup]
    let zones: [String: Zone]
    let photos: [String: Photo]
    let knownPN: [String: [KnownPart]]
    let invoices: [String: Invoice]
    let jobs: [GarageJob]
    let power: [PowerSetup]
    let tyrePresets: [TyrePreset]
    let series: [Generation]
    let factCats: [FactCategory]
    let facts: [Fact]
    let quiz: [QuizQuestion]
    let checks: [Checklist]
    let engineSpec: [SpecRow]
    let fluids: [Fluid]
    let gloveHints: [String]
    let spares: [SuggestedSpare]

    static let shared: Library = {
        guard let url = Bundle.main.url(forResource: "content", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { fatalError("content.json is missing from the app bundle") }
        do { return try JSONDecoder().decode(Library.self, from: data) } catch { fatalError("content.json: \(error)") }
    }()

    func group(_ code: String) -> PartGroup? { Library.groupMap[code] }
    private static let groupMap: [String: PartGroup] = Dictionary(uniqueKeysWithValues: shared.groups.map { ($0.code, $0) })

    func zone(_ key: String) -> Zone { zones[key] ?? zones["cabin"] ?? Zone(photo: "front", x: 50, y: 50, name: "") }
    func photo(_ key: String) -> Photo { photos[key] ?? Photo(name: key, w: 1600, h: 900) }
}

struct CatalogSection: Decodable, Identifiable, Hashable { let id: String; let name: String }

struct PartGroup: Decodable, Identifiable, Hashable {
    let code: String
    let name: String
    let zone: String
    let section: String
    let sectionName: String
    let url: String
    var id: String { code }
    var label: String { "\(code) \(name)" }
}

struct Zone: Decodable, Hashable { let photo: String; let x: Double; let y: Double; let name: String }
struct Photo: Decodable, Hashable { let name: String; let w: Double; let h: Double }
struct KnownPart: Decodable, Hashable { let pn: String; let name: String; let src: String }

struct Invoice: Decodable, Hashable {
    let shop: String
    let date: String
    let miles: Int?
    let total: Double
    let note: String
    var day: Date { Day.parse(date) ?? .distantPast }
}

struct PinSpot: Decodable, Hashable { let photo: String; let x: Double; let y: Double }

struct GarageJob: Decodable, Hashable {
    let id: String
    let inv: String
    let title: String
    let items: [String]
    let advice: [String]
    let groups: [String]
    let pins: [PinSpot]
}

struct PowerSetup: Decodable, Identifiable, Hashable {
    let key: String
    let name: String
    let short: String
    let pk: [Double]
    let pkRpm: String
    let nm: [Double]
    let nmRpm: String
    let kmhTop: String
    let l100n: Double
    let l100h: Double
    let torque: [[Double]]
    var id: String { key }

    var color: Color {
        switch key {
        case "std": Color(red: 0.42, green: 0.47, blue: 0.52)
        case "tb": Color(red: 0.72, green: 0.40, blue: 0.10)
        default: Color(red: 0.12, green: 0.44, blue: 0.55)
        }
    }

    /// Monotone cubic (Fritsch–Carlson) through the torque points, as on the web page.
    func torque(at rpm: Double) -> Double {
        let t = torque
        guard let first = t.first, let last = t.last else { return 0 }
        if rpm <= first[0] { return first[1] }
        if rpm >= last[0] { return last[1] }
        let m = tangents
        for i in 1..<t.count where rpm <= t[i][0] {
            let x0 = t[i - 1][0], y0 = t[i - 1][1], x1 = t[i][0], y1 = t[i][1]
            let h = x1 - x0, s = (rpm - x0) / h, s2 = s * s, s3 = s2 * s
            return (2 * s3 - 3 * s2 + 1) * y0 + (s3 - 2 * s2 + s) * h * m[i - 1]
                + (-2 * s3 + 3 * s2) * y1 + (s3 - s2) * h * m[i]
        }
        return last[1]
    }

    private var tangents: [Double] {
        let t = torque, n = t.count
        var d: [Double] = []
        for i in 0..<(n - 1) { d.append((t[i + 1][1] - t[i][1]) / (t[i + 1][0] - t[i][0])) }
        var m = [Double](repeating: 0, count: n)
        m[0] = d[0]
        m[n - 1] = d[n - 2]
        if n > 2 { for i in 1..<(n - 1) { m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2 } }
        for i in 0..<(n - 1) {
            if d[i] == 0 { m[i] = 0; m[i + 1] = 0; continue }
            let a = m[i] / d[i], b = m[i + 1] / d[i], h = a * a + b * b
            if h > 9 { let s = 3 / h.squareRoot(); m[i] = s * a * d[i]; m[i + 1] = s * b * d[i] }
        }
        return m
    }

    /// Metric horsepower (pk) from torque and rpm.
    func power(at rpm: Double) -> Double { torque(at: rpm) * rpm / 7023 }

    static func mid(_ r: [Double]) -> Double { (r[0] + r[1]) / 2 }
    static func range(_ r: [Double], _ unit: String) -> String {
        r[0] == r[1] ? "\(Int(r[0])) \(unit)" : "\(Int(r[0]))–\(Int(r[1])) \(unit)"
    }
}

struct TyrePreset: Decodable, Hashable { let size: String; let note: String }
struct Generation: Decodable, Hashable { let year: String; let name: String; let text: String; let mine: Bool }
struct FactCategory: Decodable, Hashable { let key: String; let label: String }
struct Fact: Decodable, Hashable { let cat: String; let title: String; let body: String }
struct QuizQuestion: Decodable, Hashable { let q: String; let answers: [String]; let correct: Int; let why: String }
struct Checklist: Decodable, Hashable, Identifiable { let key: String; let name: String; let why: String; let items: [String]; var id: String { key } }
struct SpecRow: Decodable, Hashable { let label: String; let value: String }
struct Fluid: Decodable, Hashable { let name: String; let amount: String; let when: String }
struct SuggestedSpare: Decodable, Hashable { let group: String; let name: String; let pn: String; let qty: Int; let why: String }

// MARK: - Jobs on the photos (garage jobs + your own work entries)

struct PhotoPin: Hashable {
    let photo: String
    var x: Double
    var y: Double
}

struct WorkJob: Identifiable {
    let id: String
    let num: Int
    let title: String
    let items: [String]
    let advice: [String]
    let groups: [String]
    var pins: [PhotoPin]
    let date: Date
    let miles: Int?
    let shop: String
    let invoice: String
    let note: String
    let visitTotal: Double?
    let entry: ServiceEntry?

    var isMine: Bool { entry != nil }
    var visitKey: String { entry.map { "u:" + $0.uid } ?? "inv:" + invoice }

    var pinColor: Color {
        if isMine { return .green }
        return Calendar.current.component(.year, from: date) <= 2024
            ? Color(red: 0.31, green: 0.50, blue: 0.66) : Color(red: 0.88, green: 0.48, blue: 0.12)
    }
}

/// Moved pins are stored as {"jobId:index": {"x": …, "y": …}} in StoredBlob "pins".
typealias PinMoves = [String: [String: Double]]

extension Library {
    func workJobs(entries: [ServiceEntry], moves: PinMoves) -> [WorkJob] {
        var out: [WorkJob] = []
        for j in jobs {
            let inv = invoices[j.inv]
            out.append(WorkJob(id: j.id, num: 0, title: j.title, items: j.items, advice: j.advice, groups: j.groups,
                               pins: j.pins.map { PhotoPin(photo: $0.photo, x: $0.x, y: $0.y) },
                               date: inv?.day ?? .distantPast, miles: inv?.miles, shop: inv?.shop ?? "",
                               invoice: j.inv, note: inv?.note ?? "", visitTotal: inv?.total, entry: nil))
        }
        for e in entries.sorted(by: { $0.created < $1.created }) {
            let z = zone(e.zone.isEmpty ? "eng" : e.zone)
            out.append(WorkJob(id: "u_" + e.uid, num: 0, title: e.title, items: e.itemLines, advice: [],
                               groups: e.group.isEmpty ? [] : [e.group], pins: [PhotoPin(photo: z.photo, x: z.x, y: z.y)],
                               date: e.date, miles: e.miles, shop: e.shop.isEmpty ? "Your log" : e.shop,
                               invoice: e.invoice, note: e.note, visitTotal: e.cost > 0 ? e.cost : nil, entry: e))
        }
        return out.enumerated().map { i, j in
            var pins = j.pins
            for k in pins.indices {
                if let m = moves["\(j.id):\(k)"], let x = m["x"], let y = m["y"] { pins[k].x = x; pins[k].y = y }
            }
            return WorkJob(id: j.id, num: i + 1, title: j.title, items: j.items, advice: j.advice, groups: j.groups,
                           pins: pins, date: j.date, miles: j.miles, shop: j.shop, invoice: j.invoice, note: j.note,
                           visitTotal: j.visitTotal, entry: j.entry)
        }
    }

    /// Search links for a part, specialists first (same list as the web page).
    func shopLinks(name: String, pn: String) -> [(group: String, name: String, url: URL)] {
        let clean = pn.range(of: "xx", options: .caseInsensitive) == nil ? pn : ""
        let base = name.replacingOccurrences(of: #"\s*[×x]\d+$"#, with: "", options: .regularExpression)
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s }
        func y(_ s: String) -> String { s.contains("1997") ? s : s + " 1997" }
        let norm = clean.uppercased().filter { $0.isLetter || $0.isNumber }
        var list: [(String, String, String)] = [
            ("Specialists", "Rough Trax (UK)", "https://www.roughtrax4x4.com/Toyota-Land-Cruiser-HDJ80R-Diesel-4200cc-24Valve-1HDFT/#vehicle-parts-section"),
            ("Specialists", "Roadrunner (AU)", "https://roadrunneroffroad.com.au/search.php?search_query=\(enc(clean.isEmpty ? base + " 80 series" : clean))"),
            ("Specialists", "All Four 4x4 (AU)", "https://www.allfourx4.com.au/?rf=kw&kw=\(enc(clean.isEmpty ? base + " 80 series" : clean))"),
            ("Specialists", "HD Automotive (AU)", "https://hdautomotive.com.au/?s=\(enc(clean.isEmpty ? base + " 1HD-FT" : clean))&post_type=product"),
        ]
        if clean.isEmpty {
            list.append(("Specialists", "Amayama (JP)", "https://www.amayama.com/en/search?q=\(enc(base))"))
        } else {
            list.append(("Specialists", "Amayama (JP)", "https://www.amayama.com/en/part/toyota/\(enc(norm))"))
            list.append(("Specialists", "Nengun (JP)", "https://www.nengun.com/oem/toyota/\(enc(clean))"))
        }
        let ebayQ = enc(y((clean.isEmpty ? "" : clean + " ") + base + " land cruiser 80"))
        list += [
            ("eBay", "eBay.de", "https://www.ebay.de/sch/i.html?_nkw=\(ebayQ)"),
            ("eBay", "eBay.co.uk", "https://www.ebay.co.uk/sch/i.html?_nkw=\(ebayQ)"),
            ("Other", "Partsouq", "https://partsouq.com/en/search/all?q=\(enc(clean.isEmpty ? base : clean))"),
            ("Other", "Winparts.nl", "https://www.winparts.nl/zoeken?q=\(enc(base + " land cruiser"))"),
            ("Other", "Google Shopping", "https://www.google.com/search?tbm=shop&q=\(enc(y(clean.isEmpty ? base + " land cruiser 80 HDJ80" : clean)))"),
        ]
        return list.compactMap { g, n, u in URL(string: u).map { (g, n, $0) } }
    }
}

// MARK: - Tyres and gearing

struct Drivetrain: Codable, Equatable {
    var gears: [Double] = [4.081, 2.294, 1.490, 1.000, 0.881]
    var reverse = 4.313
    var high = 1.000
    var low = 2.488
    var diff = 4.10
    var idle = 700.0
    var efficiency = 0.85
}

struct TyreGeometry {
    let width: Double, aspect: Double, rim: Double
    var size: String { "\(Int(width))/\(Int(aspect))R\(Int(rim))" }
    var sidewall: Double { width * aspect / 100 }
    var diameter: Double { rim * 25.4 + 2 * sidewall }       // mm
    var inches: Double { diameter / 25.4 }
    var circumference: Double { Double.pi * diameter / 1000 } // m

    init?(_ text: String) {
        let t = text.uppercased().replacingOccurrences(of: " ", with: "")
        guard let m = t.wholeMatch(of: #/(\d{3})/(\d{2})(?:Z?R|-)(\d{2})/#) else { return nil }
        width = Double(m.1)!; aspect = Double(m.2)!; rim = Double(m.3)!
    }
}

struct TyreCalc: Identifiable {
    static let roll = 0.97
    let geo: TyreGeometry
    let base: TyreGeometry
    let dt: Drivetrain
    let engine: PowerSetup
    var id: String { geo.size }

    var rollC: Double { geo.circumference * Self.roll }
    var pct: Double { (geo.diameter / base.diameter - 1) * 100 }
    var clearance: Double { (geo.diameter - base.diameter) / 2 }
    var speedoAt100: Double { 100 * geo.diameter / base.diameter }
    func speed(rpm: Double, gear: Double, range: Double? = nil) -> Double {
        rpm * rollC * 60 / (gear * (range ?? dt.high) * dt.diff * 1000)
    }
    func rpm(kmh: Double, gear: Double) -> Double { kmh * 1000 / 60 / rollC * gear * dt.high * dt.diff }
    var rpm100: Double { rpm(kmh: 100, gear: dt.gears[4]) }
    var rpm120: Double { rpm(kmh: 120, gear: dt.gears[4]) }
    var crawl: Double { speed(rpm: dt.idle, gear: dt.gears[0], range: dt.low) }
    var top: Double { speed(rpm: 3400, gear: dt.gears[4]) }
    var revsPerKm: Double { 1000 / rollC }
    var crawlRatio: Double { dt.gears[0] * dt.low * dt.diff * (base.diameter / geo.diameter) }

    /// Best pulling force at the wheels (N) at a road speed.
    func force(kmh: Double, range: Double) -> Double {
        let r = geo.diameter / 2000 * Self.roll
        var best = 0.0
        for g in dt.gears {
            let rpm = rpm(kmh: kmh, gear: g) * (range / dt.high)
            if rpm >= 1000 && rpm <= 4000 {
                best = max(best, engine.torque(at: rpm) * g * range * dt.diff * dt.efficiency / r)
            }
        }
        return best
    }
    var maxPull: Double { force(kmh: max(1, speed(rpm: 1800, gear: dt.gears[0], range: dt.low)), range: dt.low) }

    var fitment: (text: String, color: Color) {
        let a = abs(pct)
        if pct < -2 { return ("Smaller than now: less clearance", .orange) }
        if a < 2 { return ("Fits like the factory size", .green) }
        if pct < 6 { return ("Usually fits; a 2-inch lift helps at full lock", .green) }
        if pct < 9 { return ("Needs a 2–3 inch lift and some trimming", .orange) }
        return ("Needs a 3-inch+ lift, trimming; regearing advised", .red)
    }
}

/// Exchange rates used for researched offers (same as the web page).
let fxToEuro: [String: Double] = ["EUR": 1, "USD": 0.86, "GBP": 1.14, "AUD": 0.56, "CAD": 0.62, "NZD": 0.51, "JPY": 0.0057, "AED": 0.23]
