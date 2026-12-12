import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import Charts

struct CostsView: View {
    @Query private var entries: [ServiceEntry]
    @Query private var readings: [OdometerReading]
    @Query private var fuel: [FuelEntry]

    @State private var sortByAmount = false
    @State private var exporting = false
    @State private var csv: JSONFile?

    private struct YearTotal: Identifiable { let year: String; let total: Double; var id: String { year } }
    private struct ShopTotal: Identifiable { let shop: String; let total: Double; var id: String { shop } }

    var body: some View {
        let visits = ShopVisit.all(entries: entries)
        let total = visits.reduce(0) { $0 + $1.total }
        let first = visits.map(\.date).min()
        let months = first.map { max(1, Calendar.current.dateComponents([.month], from: $0, to: .now).month ?? 1) } ?? 1
        let milesSeen = visits.compactMap(\.miles) + readings.map(\.miles)
        let driven = (milesSeen.max() ?? 0) - (milesSeen.min() ?? 0)
        let fuelPaid = fuel.compactMap(\.cost).reduce(0, +)
        let biggest = visits.max { $0.total < $1.total }

        let byYear = Dictionary(grouping: visits) { String(Calendar.current.component(.year, from: $0.date)) }
            .map { YearTotal(year: $0.key, total: $0.value.reduce(0) { $0 + $1.total }) }
            .sorted { $0.year < $1.year }
        let byShop = Dictionary(grouping: visits, by: \.shop)
            .map { ShopTotal(shop: $0.key, total: $0.value.reduce(0) { $0 + $1.total }) }
            .sorted { $0.total > $1.total }
            .prefix(7)
        let rows = sortByAmount ? visits.sorted { $0.total > $1.total } : visits

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(page: .costs) {
                    Button("Export service history", systemImage: "tablecells") {
                        csv = JSONFile(data: Data(csvText(visits).utf8))
                        exporting = true
                    }
                    .buttonStyle(.web)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                    Card { Stat(label: "Total on work", value: total.euro0, detail: "\(visits.count) visits") }
                    Card { Stat(label: "Per month", value: (total / Double(months)).euro0, detail: "over \(months) months") }
                    Card {
                        Stat(label: "Per mile", value: driven > 200 ? (total / Double(driven)).euro : "—",
                             detail: driven > 200 ? "\(driven.formatted()) mi driven" : "needs more readings")
                    }
                    Card { Stat(label: "Biggest visit", value: biggest?.total.euro0 ?? "—", detail: biggest.map { "\($0.shop), \($0.date.dayText)" } ?? "") }
                    Card { Stat(label: "Fuel", value: fuelPaid.euro0, detail: "\(fuel.count) fill-ups logged") }
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    Card(title: "Per year", systemImage: "chart.bar") {
                        Chart(byYear) { y in
                            BarMark(x: .value("Year", y.year), y: .value("Spent", y.total))
                                .annotation(position: .top) { Text(y.total.euro0).font(.lCaption2).foregroundStyle(Theme.muted) }
                        }
                        .frame(height: 200)
                    }
                    Card(title: "Per shop", systemImage: "building.2") {
                        Chart(Array(byShop)) { s in
                            BarMark(x: .value("Spent", s.total), y: .value("Shop", s.shop))
                                .annotation(position: .trailing) { Text(s.total.euro0).font(.lCaption2).foregroundStyle(Theme.muted) }
                        }
                        .chartXAxis(.hidden)
                        .frame(height: CGFloat(max(1, byShop.count)) * 34 + 20)
                    }
                }

                Card(title: "All visits", systemImage: "list.bullet") {
                    Picker("Sort", selection: $sortByAmount) {
                        Text("By date").tag(false)
                        Text("By amount").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 260)
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                        GridRow {
                            Text("Date"); Text("Shop"); Text("Miles"); Text("What"); Text("Amount").gridColumnAlignment(.trailing)
                        }
                        .font(.lCaption.weight(.semibold)).foregroundStyle(Theme.muted)
                        Divider()
                        ForEach(rows) { v in
                            GridRow {
                                Text(v.date.dayText)
                                Text(v.shop)
                                Text(v.miles.map { $0.formatted() } ?? "—").monospacedDigit()
                                Text(v.note).lineLimit(2).foregroundStyle(Theme.muted)
                                Text(v.total.euro).monospacedDigit()
                            }
                            .font(.lCallout)
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Costs")
        .fileExporter(isPresented: $exporting, document: csv, contentType: .commaSeparatedText,
                      defaultFilename: "LATOYA service history \(Day.string(.now)).csv") { _ in }
    }

    private func csvText(_ visits: [ShopVisit]) -> String {
        var rows = [["Date", "Shop", "Miles", "Km", "Amount (EUR)", "What"]]
        for v in visits.sorted(by: { $0.date < $1.date }) {
            rows.append([Day.string(v.date), v.shop, v.miles.map(String.init) ?? "",
                         v.miles.map { String(Int((Double($0) * Garage.kmPerMile).rounded())) } ?? "",
                         String(format: "%.2f", v.total), v.note])
        }
        return csvOf(rows)
    }
}
