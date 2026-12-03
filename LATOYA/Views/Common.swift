import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - Formatting

extension Int {
    var milesText: String { "\(formatted()) mi" }
    var kmText: String { "\(Int((Double(self) * Garage.kmPerMile).rounded()).formatted()) km" }
}

extension Double {
    var euro: String { formatted(.currency(code: "EUR")) }
    var euro0: String { formatted(.currency(code: "EUR").precision(.fractionLength(0))) }
}

extension Date {
    var dayText: String { formatted(date: .abbreviated, time: .omitted) }
}

/// Parses what people type: "1.234,5", "1,234.5", "227564".
func parseNumber(_ s: String) -> Double? {
    var t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "")
    if t.isEmpty { return nil }
    if t.contains(",") && t.contains(".") {
        // whichever comes last is the decimal separator
        if t.lastIndex(of: ",")! > t.lastIndex(of: ".")! {
            t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else {
            t = t.replacingOccurrences(of: ",", with: "")
        }
    } else {
        t = t.replacingOccurrences(of: ",", with: ".")
    }
    return Double(t)
}

func parseMiles(_ s: String) -> Int? {
    let digits = s.filter(\.isNumber)
    return digits.isEmpty ? nil : Int(digits)
}

func numberText(_ d: Double?, digits: Int = 2) -> String {
    guard let d else { return "" }
    return d.formatted(.number.precision(.fractionLength(0...digits)).grouping(.never))
}

// MARK: - Colours

extension DueState {
    var color: Color {
        switch self {
        case .due: .red
        case .soon: .orange
        case .unknown: .gray
        case .ok: .green
        }
    }
}

enum Severity: String, CaseIterable, Identifiable {
    case urgent, soon, watch
    var id: String { rawValue }
    var label: String {
        switch self {
        case .urgent: "Urgent"
        case .soon: "Fix soon"
        case .watch: "Watch"
        }
    }
    var color: Color {
        switch self {
        case .urgent: .red
        case .soon: .orange
        case .watch: .gray
        }
    }
    init(_ raw: String) { self = Severity(rawValue: raw) ?? .watch }
}

// MARK: - Small views

struct Pill: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

struct Card<Content: View>: View {
    var title: String? = nil
    var systemImage: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Label(title, systemImage: systemImage ?? "circle")
                    .labelStyle(.titleAndIcon)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct Stat: View {
    let label: String
    let value: String
    var detail: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary).textCase(.uppercase)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ProgressBar: View {
    let fraction: Double
    let color: Color
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color).frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 6)
    }
}

/// Number field that brings up the number pad on iPhone.
struct NumberField: View {
    let title: String
    @Binding var text: String
    var decimals = true

    var body: some View {
        TextField(title, text: $text)
            #if os(iOS)
            .keyboardType(decimals ? .decimalPad : .numberPad)
            #endif
            .multilineTextAlignment(.trailing)
    }
}

struct ZonePicker: View {
    @Binding var zone: String
    var body: some View {
        Picker("Location on the truck", selection: $zone) {
            Text("Not set").tag("")
            ForEach(Reference.shared.sortedZones, id: \.key) { z in
                Text(z.name).tag(z.key)
            }
        }
    }
}

struct EmptyState: View {
    let title: String
    let systemImage: String
    let message: String
    var body: some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text(message))
    }
}

// MARK: - Toast and clipboard

struct ToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let m = message {
                    Text(m)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(radius: 4)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: m) {
                            try? await Task.sleep(for: .seconds(2))
                            message = nil
                        }
                }
            }
            .animation(.snappy, value: message)
    }
}

extension View {
    /// Shows a short confirmation at the bottom that disappears by itself.
    func toast(_ message: Binding<String?>) -> some View { modifier(ToastModifier(message: message)) }
}

func copyToClipboard(_ s: String) {
    #if os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
    #else
    UIPasteboard.general.string = s
    #endif
}

struct CopyButton: View {
    let text: String
    var body: some View {
        Button { copyToClipboard(text) } label: { Label("Copy", systemImage: "doc.on.doc") }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Copy \(text)")
    }
}
