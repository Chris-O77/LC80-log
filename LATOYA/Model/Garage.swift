import Foundation

/// Calendar dates without a time zone problem: stored at local noon.
enum Day {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func parse(_ s: String?) -> Date? {
        guard let s, s.count >= 10, let d = formatter.date(from: String(s.prefix(10))) else { return nil }
        return Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: d)
    }

    static func string(_ d: Date) -> String { formatter.string(from: d) }

    static func noon(_ d: Date) -> Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d
    }
}

enum DueState: Int, Comparable {
    case due = 0, soon = 1, unknown = 2, ok = 3
    static func < (a: DueState, b: DueState) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .due: "Due"
        case .soon: "Due soon"
        case .unknown: "No record"
        case .ok: "OK"
        }
    }
}

struct LastDone {
    let date: Date
    let miles: Int?
    let source: String
}

struct DueInfo {
    let state: DueState
    /// How far through the interval you are: 1.0 = due now.
    let fraction: Double
    let dueMiles: Int?
    let dueDate: Date?
    let last: LastDone?
    let intervalMiles: Int?
    let intervalMonths: Int?
}

/// Everything derived from the bundled history plus your own records.
/// Views build one from their @Query results; it holds no state of its own.
struct Garage {
    let ref = Reference.shared
    var entries: [ServiceEntry] = []
    var readings: [OdometerReading] = []
    var fuel: [FuelEntry] = []
    var overrides: [IntervalOverride] = []
    var snags: [Snag] = []
    var now: Date = .now

    static let kmPerMile = 1.609344

    // MARK: Odometer

    /// The highest reading anywhere: odometer updates, fuel stops, jobs, invoices.
    var odometer: (miles: Int, date: Date?) {
        var best: (Int, Date?) = (0, nil)
        func take(_ m: Int?, _ d: Date) { if let m, m > best.0 { best = (m, d) } }
        readings.forEach { take($0.miles, $0.date) }
        fuel.forEach { take($0.miles, $0.date) }
        entries.forEach { take($0.miles, $0.date) }
        ref.history.forEach { take($0.miles, $0.day) }
        return best
    }

    /// Average miles per day over the last year of readings, for forecasts.
    var milesPerDay: Double? {
        var points: [(Date, Int)] = readings.map { ($0.date, $0.miles) } + fuel.map { ($0.date, $0.miles) }
        points += entries.compactMap { e in e.miles.map { (e.date, $0) } }
        points += ref.history.compactMap { h in h.miles.map { (h.day, $0) } }
        points.sort { $0.0 < $1.0 }
        guard let last = points.last else { return nil }
        let yearAgo = Calendar.current.date(byAdding: .year, value: -1, to: last.0) ?? last.0
        guard let first = points.first(where: { $0.0 >= yearAgo }) ?? points.first else { return nil }
        let days = last.0.timeIntervalSince(first.0) / 86_400
        guard days > 30, last.1 > first.1 else { return nil }
        return Double(last.1 - first.1) / days
    }

    // MARK: Schedule

    func interval(_ s: ScheduleItem) -> (miles: Int?, months: Int?) {
        let o = overrides.first { $0.key == s.key }
        return (o?.milesSet == true ? o?.miles : s.miles,
                o?.monthsSet == true ? o?.months : s.months)
    }

    func lastDone(_ s: ScheduleItem) -> LastDone? {
        var best: LastDone?
        for h in ref.history where h.resets.contains(s.key) {
            if best == nil || h.day > best!.date { best = LastDone(date: h.day, miles: h.miles, source: h.shop) }
        }
        for e in entries where e.resets.contains(s.key) {
            if best == nil || e.date >= best!.date {
                best = LastDone(date: e.date, miles: e.miles, source: e.shop.isEmpty ? "Your log" : e.shop)
            }
        }
        return best
    }

    func due(_ s: ScheduleItem) -> DueInfo {
        let iv = interval(s)
        guard let last = lastDone(s) else {
            return DueInfo(state: .unknown, fraction: 0, dueMiles: nil, dueDate: nil, last: nil,
                           intervalMiles: iv.miles, intervalMonths: iv.months)
        }
        var fraction = 0.0
        var dueMiles: Int?
        var dueDate: Date?
        if let im = iv.miles, im > 0, let lm = last.miles {
            dueMiles = lm + im
            fraction = max(fraction, Double(odometer.miles - lm) / Double(im))
        }
        if let mo = iv.months, mo > 0, let d = Calendar.current.date(byAdding: .month, value: mo, to: last.date) {
            dueDate = d
            let span = d.timeIntervalSince(last.date)
            if span > 0 { fraction = max(fraction, now.timeIntervalSince(last.date) / span) }
        }
        let state: DueState = fraction >= 1 ? .due : fraction >= 0.85 ? .soon : .ok
        return DueInfo(state: state, fraction: fraction, dueMiles: dueMiles, dueDate: dueDate, last: last,
                       intervalMiles: iv.miles, intervalMonths: iv.months)
    }

    struct PlanRow: Identifiable {
        let item: ScheduleItem
        let info: DueInfo
        var id: String { item.key }
    }

    /// All schedule items, most urgent first.
    var plan: [PlanRow] {
        ref.schedule.map { PlanRow(item: $0, info: due($0)) }.sorted {
            $0.info.state != $1.info.state ? $0.info.state < $1.info.state : $0.info.fraction > $1.info.fraction
        }
    }

    /// When an item will be due, using whichever comes first: the date or the
    /// mileage at your average daily distance.
    func forecast(_ info: DueInfo) -> Date? {
        var dates: [Date] = []
        if let d = info.dueDate { dates.append(d) }
        if let m = info.dueMiles, let mpd = milesPerDay, mpd > 0 {
            let days = Double(m - odometer.miles) / mpd
            dates.append(now.addingTimeInterval(days * 86_400))
        }
        return dates.min()
    }

    // MARK: Health

    var openSnags: [Snag] {
        let rank = ["urgent": 0, "soon": 1, "watch": 2]
        return snags.filter { !$0.isFixed }.sorted {
            let a = rank[$0.severity] ?? 2, b = rank[$1.severity] ?? 2
            return a != b ? a < b : $0.date > $1.date
        }
    }

    /// 0–100, the same score as the web app: share of known items that are OK
    /// (items due soon count 60 %), minus 10 per urgent and 4 per fix-soon snag.
    var health: (score: Int, ok: Int, soon: Int, due: Int, unknown: Int) {
        var ok = 0, soon = 0, due = 0, unknown = 0
        for p in plan {
            switch p.info.state {
            case .ok: ok += 1
            case .soon: soon += 1
            case .due: due += 1
            case .unknown: unknown += 1
            }
        }
        let known = ok + soon + due
        var score = known > 0 ? Int(((Double(ok) + Double(soon) * 0.6) / Double(known) * 100).rounded()) : 0
        let open = openSnags
        score -= open.filter { $0.severity == "urgent" }.count * 10
        score -= open.filter { $0.severity == "soon" }.count * 4
        return (max(0, score), ok, soon, due, unknown)
    }

    // MARK: Money

    struct Spend: Identifiable {
        let year: Int
        var work: Double
        var fuel: Double
        var id: Int { year }
        var total: Double { work + fuel }
    }

    var spendByYear: [Spend] {
        var map: [Int: Spend] = [:]
        let cal = Calendar.current
        func add(_ d: Date, work: Double = 0, fuel: Double = 0) {
            let y = cal.component(.year, from: d)
            var s = map[y] ?? Spend(year: y, work: 0, fuel: 0)
            s.work += work
            s.fuel += fuel
            map[y] = s
        }
        ref.history.forEach { add($0.day, work: $0.cost) }
        entries.forEach { add($0.date, work: $0.cost) }
        fuel.forEach { add($0.date, fuel: $0.cost ?? 0) }
        return map.values.sorted { $0.year < $1.year }
    }

    var totalSpend: Double { spendByYear.reduce(0) { $0 + $1.total } }
}

// MARK: - Fuel consumption

struct FuelStats {
    struct Row: Identifiable {
        let entry: FuelEntry
        /// L/100 km for this tank, set on full fills that close a segment.
        let litresPer100: Double?
        var id: String { entry.uid }
    }

    let rows: [Row]          // newest first
    let average: Double?     // L/100 km over all closed segments
    let km: Double
    let litres: Double
    let paid: Double
    let costPerKm: Double?

    init(_ fuel: [FuelEntry]) {
        let sorted = fuel.filter { $0.miles > 0 && $0.litres > 0 }
            .sorted { $0.miles != $1.miles ? $0.miles < $1.miles : $0.date < $1.date }
        var rows: [Row] = []
        var lastFull: FuelEntry?
        var acc = 0.0, accCost = 0.0, costKnown = true
        var segLitres = 0.0, segKm = 0.0, costSum = 0.0, costKm = 0.0
        for f in sorted {
            acc += f.litres
            if let c = f.cost { accCost += c } else { costKnown = false }
            var l100: Double?
            if f.full {
                if let prev = lastFull, f.miles > prev.miles {
                    let km = Double(f.miles - prev.miles) * Garage.kmPerMile
                    l100 = acc / km * 100
                    segLitres += acc
                    segKm += km
                    if costKnown { costSum += accCost; costKm += km }
                }
                lastFull = f
                acc = 0; accCost = 0; costKnown = true
            }
            rows.append(Row(entry: f, litresPer100: l100))
        }
        self.rows = rows.reversed()
        average = segKm > 0 ? segLitres / segKm * 100 : nil
        km = segKm
        litres = fuel.reduce(0) { $0 + $1.litres }
        paid = fuel.reduce(0) { $0 + ($1.cost ?? 0) }
        costPerKm = costKm > 0 ? costSum / costKm : nil
    }
}
