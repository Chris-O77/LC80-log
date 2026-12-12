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
        case .due: Theme.bad
        case .soon: Theme.warn
        case .unknown: Theme.muted
        case .ok: Theme.ok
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
        case .urgent: Theme.bad
        case .soon: Theme.warn
        case .watch: Theme.muted
        }
    }
    init(_ raw: String) { self = Severity(rawValue: raw) ?? .watch }
}

// MARK: - Small views

struct Pill: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text.uppercased())
            .font(Theme.sans(11, .bold, relativeTo: .caption))
            .tracking(0.7)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.soft(color), in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(color)
    }
}

/// The page's `.card`: white surface, thin border, 12 pt corners, a soft shadow.
struct Card<Content: View, Trailing: View>: View {
    var title: String? = nil
    var systemImage: String? = nil
    var subtitle: String? = nil
    var padding: CGFloat = 18
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if title != nil || Trailing.self != EmptyView.self {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        if let title {
                            Text(title)
                                .font(Theme.display(21, .semibold, relativeTo: .title3))
                                .foregroundStyle(Theme.ink)
                        }
                        if let subtitle {
                            Text(subtitle).font(Theme.sans(13)).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 8)
                    trailing
                        .buttonStyle(.webSmall)
                }
            }
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground()
    }
}

extension Card where Trailing == EmptyView {
    init(title: String? = nil, systemImage: String? = nil, subtitle: String? = nil, padding: CGFloat = 18,
         @ViewBuilder content: () -> Content) {
        self.init(title: title, systemImage: systemImage, subtitle: subtitle, padding: padding,
                  trailing: { EmptyView() }, content: content)
    }
}

extension View {
    /// White card surface with the page's border and shadow.
    func cardBackground(radius: CGFloat = 12) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
        )
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    }
}

struct Stat: View {
    let label: String
    let value: String
    var detail: String = ""
    var valueColor: Color = Theme.ink
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(Theme.sans(11.5, .semibold, relativeTo: .caption))
                .tracking(0.9)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(Theme.display(31, .bold, relativeTo: .title))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !detail.isEmpty {
                Text(detail).font(Theme.sans(13)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
                Capsule().fill(Theme.sunk)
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
                        .font(.lSubheadline.weight(.medium))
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
