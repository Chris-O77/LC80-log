import SwiftUI
import SwiftData

struct SpecsView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var app
    @Query(sort: \GloveNote.label) private var glove: [GloveNote]
    @State private var label = ""
    @State private var value = ""
    @State private var toast: String?

    private struct PN: Identifiable { let group: String; let part: KnownPart; var id: String { group + part.pn } }

    var body: some View {
        let lib = Library.shared
        let pns = lib.knownPN.keys.sorted().flatMap { g in lib.knownPN[g]!.map { PN(group: g, part: $0) } }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("The numbers you look up at the parts counter or under the truck, a unit converter for a British-market Land Cruiser living in a metric country, and your own glovebox notes.")
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    Card(title: "1HD-FT and driveline", systemImage: "engine.combustion") {
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                            ForEach(lib.engineSpec, id: \.label) { r in
                                GridRow { Text(r.label).foregroundStyle(.secondary); Text(r.value).textSelection(.enabled) }
                            }
                        }
                        .font(.callout)
                        Text("Toyota's published figures for the 1HD-FT. For torque settings and clearances, use the workshop manual for your VIN.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Card(title: "Unit converter", systemImage: "arrow.left.arrow.right") {
                        ConverterRow(a: "Miles", b: "Kilometres", toB: { $0 * Garage.kmPerMile }, toA: { $0 / Garage.kmPerMile })
                        ConverterRow(a: "L/100 km", b: "mpg (UK)", toB: { $0 > 0 ? 282.481 / $0 : 0 }, toA: { $0 > 0 ? 282.481 / $0 : 0 })
                        ConverterRow(a: "bar", b: "psi", toB: { $0 * 14.5038 }, toA: { $0 / 14.5038 })
                        ConverterRow(a: "Nm", b: "lb·ft", toB: { $0 * 0.737562 }, toA: { $0 / 0.737562 })
                        ConverterRow(a: "pk", b: "kW", toB: { $0 * 0.7355 }, toA: { $0 / 0.7355 })
                        Text("Type in either box. “1 op X” (km per litre) is 100 divided by L/100 km.").font(.caption).foregroundStyle(.secondary)
                    }
                }

                Card(title: "Fluids", systemImage: "drop") {
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                        GridRow {
                            Text("Fluid"); Text("Amount that went in"); Text("When, from your invoices")
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach(lib.fluids, id: \.name) { f in
                            GridRow { Text(f.name); Text(f.amount).monospacedDigit(); Text(f.when).foregroundStyle(.secondary) }
                        }
                    }
                    .font(.callout)
                }

                Card(title: "Part numbers on file", systemImage: "number") {
                    ForEach(pns) { p in
                        HStack {
                            Text(p.part.pn).font(.callout.monospaced()).textSelection(.enabled).frame(width: 130, alignment: .leading)
                            Text(p.part.name).font(.callout)
                            Spacer()
                            CopyButton(text: p.part.pn)
                            Button("Group \(p.group)") { app.openGroup = p.group }.controlSize(.small)
                        }
                    }
                    Text("Checked against seller fitment for the HDJ80 1HD-FT. Confirm by VIN before ordering.").font(.caption).foregroundStyle(.secondary)
                }

                Card(title: "Glovebox notes", systemImage: "note.text") {
                    Text("Your own reference values: pressures you run, the oil you buy, a phone number for when it matters.")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(glove) { g in
                        HStack {
                            Text(g.label).foregroundStyle(.secondary).frame(width: 200, alignment: .leading)
                            Text(g.value).textSelection(.enabled)
                            Spacer()
                            CopyButton(text: g.value)
                            Button { ctx.delete(g) } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                        }
                        .font(.callout)
                    }
                    HStack {
                        TextField("Label", text: $label).textFieldStyle(.roundedBorder).frame(maxWidth: 240)
                        TextField("Value", text: $value).textFieldStyle(.roundedBorder).onSubmit(addGlove)
                        Button("Add", action: addGlove)
                            .disabled(label.trimmingCharacters(in: .whitespaces).isEmpty || value.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    FlowLayout(spacing: 6) {
                        ForEach(lib.gloveHints.filter { h in !glove.contains { $0.label == h } }, id: \.self) { h in
                            Button(h) { label = h }.controlSize(.small)
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Specs & tools")
        .toast($toast)
    }

    private func addGlove() {
        let l = label.trimmingCharacters(in: .whitespaces), v = value.trimmingCharacters(in: .whitespaces)
        guard !l.isEmpty, !v.isEmpty else { return }
        let g = GloveNote()
        g.label = l
        g.value = v
        ctx.insert(g)
        label = ""; value = ""
        toast = "Saved to the glovebox"
    }
}

private struct ConverterRow: View {
    let a: String
    let b: String
    let toB: (Double) -> Double
    let toA: (Double) -> Double
    @State private var left = ""
    @State private var right = ""

    var body: some View {
        HStack {
            TextField(a, text: $left).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                .onChange(of: left) { _, new in
                    guard let v = parseNumber(new) else { return }
                    let out = numberText(toB(v), digits: 2)
                    if out != right { right = out }
                }
            Text(a).frame(width: 70, alignment: .leading).font(.callout)
            Text("=").foregroundStyle(.secondary)
            TextField(b, text: $right).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                .onChange(of: right) { _, new in
                    guard let v = parseNumber(new) else { return }
                    let out = numberText(toA(v), digits: 2)
                    if out != left, parseNumber(left).map({ abs(toB($0) - v) > 0.006 }) ?? true { left = out }
                }
            Text(b).frame(width: 80, alignment: .leading).font(.callout)
        }
    }
}

// MARK: - Facts

struct FactsView: View {
    @Environment(AppState.self) private var app
    @State private var category = "all"
    @State private var quiz: QuizRun?

    private struct QuizRun { var index = 0; var score = 0; var pick: Int? }

    private var lib: Library { Library.shared }
    private var dayIndex: Int { (Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0) % max(1, lib.facts.count) }
    private func catLabel(_ k: String) -> String { lib.factCats.first { $0.key == k }?.label ?? k }

    var body: some View {
        let spotIndex = app.spotFact ?? dayIndex
        let spot = lib.facts[min(spotIndex, lib.facts.count - 1)]
        let list = lib.facts.filter { category == "all" || $0.cat == category }

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Seventy-five years of history behind the truck in your driveway: where the name came from, what made the 80 Series different, and what LATOYA's own badges and codes tell you.")
                    .foregroundStyle(.secondary)

                Image("Rear")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(height: 240)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay { LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom) }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(catLabel(spot.cat).uppercased()).font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.8))
                            Text(spot.title).font(.title2.weight(.bold)).foregroundStyle(.white)
                            Text(spot.body).foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
                            Button("Show me another") {
                                var n = Int.random(in: 0..<lib.facts.count)
                                if n == spotIndex { n = (n + 1) % lib.facts.count }
                                app.spotFact = n
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(18)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                Card(title: "Ten generations", systemImage: "clock.arrow.circlepath") {
                    ScrollView(.horizontal, showsIndicators: true) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(lib.series, id: \.year) { g in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(g.year).font(.caption.weight(.bold)).foregroundStyle(g.mine ? Color.accentColor : .secondary)
                                    Text(g.name).font(.subheadline.weight(.semibold))
                                    Text(g.text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                    if g.mine { Pill(text: "LATOYA", color: .accentColor) }
                                }
                                .padding(10)
                                .frame(width: 190, alignment: .topLeading)
                                .background(g.mine ? Color.accentColor.opacity(0.1) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(g.mine ? Color.accentColor : Color.secondary.opacity(0.2)))
                            }
                        }
                        .padding(.bottom, 6)
                    }
                }

                FlowLayout(spacing: 6) {
                    ForEach(lib.factCats, id: \.key) { c in
                        let n = c.key == "all" ? lib.facts.count : lib.facts.filter { $0.cat == c.key }.count
                        Chip(title: "\(c.label) \(n)", on: category == c.key) { category = c.key }
                    }
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(list, id: \.title) { f in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(catLabel(f.cat).uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Color.accentColor)
                            Text(f.title).font(.headline)
                            Text(f.body).font(.callout).foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                Card(title: "Test yourself", systemImage: "questionmark.bubble") { quizView }

                Text("Dates and figures follow Toyota's own model history and published engine data. Details differ per market, so treat a fact about “the 80 Series” as the general rule and your VIN as the final word.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Land Cruiser facts")
    }

    @ViewBuilder
    private var quizView: some View {
        let qs = lib.quiz
        if let run = quiz {
            if run.index >= qs.count {
                Text("\(run.score) / \(qs.count)").font(.largeTitle.weight(.bold))
                Text(run.score == qs.count ? "Full marks. You could sell these trucks." : run.score >= 4 ? "Solid. You know your Land Cruisers." : "Read a few more cards and try again.")
                Button("Play again") { quiz = QuizRun() }.buttonStyle(.borderedProminent)
            } else {
                let q = qs[run.index]
                Text("Question \(run.index + 1) of \(qs.count) · score \(run.score)").font(.caption).foregroundStyle(.secondary)
                Text(q.q).font(.headline)
                ForEach(q.answers.indices, id: \.self) { i in
                    Button {
                        guard quiz?.pick == nil else { return }
                        quiz?.pick = i
                        if i == q.correct { quiz?.score += 1 }
                    } label: {
                        HStack {
                            Text(q.answers[i])
                            Spacer()
                            if run.pick != nil, i == q.correct { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            else if run.pick == i { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .disabled(run.pick != nil && i != q.correct && run.pick != i)
                }
                if let p = run.pick {
                    Text((p == q.correct ? "Correct. " : "Not quite. ") + q.why).font(.callout)
                    Button(run.index + 1 < qs.count ? "Next question" : "See your score") {
                        quiz?.index += 1
                        quiz?.pick = nil
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        } else {
            Text("Six questions, all answered somewhere on this page.").foregroundStyle(.secondary)
            Button("Start the quiz") { quiz = QuizRun() }.buttonStyle(.borderedProminent)
        }
    }
}
