import SwiftUI
import CoreText
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The look of the web page (LATOYA Garage): the same colours, typefaces and
/// component shapes, so the apps and the page feel like one product.
enum Theme {
    // MARK: Colours (light / dark, straight from the page's CSS tokens)

    static let bg = Color(light: 0xE9ECEC, dark: 0x0E1316)
    static let surface = Color(light: 0xFFFFFF, dark: 0x171E22)
    static let sunk = Color(light: 0xDDE2E3, dark: 0x202A2F)
    static let ink = Color(light: 0x131A1E, dark: 0xE4EAEC)
    static let muted = Color(light: 0x56636B, dark: 0x93A1A9)
    static let line = Color(light: 0xCED5D8, dark: 0x2B363C)

    static let accent = Color(light: 0x17607A, dark: 0x5DB4D0)
    static let accentSoft = Color(light: 0xD8E9EF, dark: 0x16323D)
    static let accentInk = Color(light: 0x0F4A60, dark: 0x9AD3E6)

    static let side = Color(light: 0x10181C, dark: 0x090E11)
    static let sideHi = Color(light: 0x1C282E, dark: 0x172127)
    static let sideInk = Color(hex: 0xE6ECEE)
    static let sideMuted = Color(hex: 0x8D9BA3)
    static let sideLine = Color(light: 0x26343B, dark: 0x1D282E)

    static let plate = Color(hex: 0xF2C300)
    static let eu = Color(hex: 0x1F3E9A)

    static let ok = Color(light: 0x2E7A4E, dark: 0x6CC28E)
    static let okSoft = Color(light: 0xDDEFE3, dark: 0x1D3327)
    static let warn = Color(light: 0x9A6A10, dark: 0xE3B45A)
    static let warnSoft = Color(light: 0xF6EBCF, dark: 0x3A2F17)
    static let bad = Color(light: 0xB23A2E, dark: 0xEE7D70)
    static let badSoft = Color(light: 0xF6DEDB, dark: 0x3D2120)

    static let pin = Color(light: 0xE07A1F, dark: 0xF08A2C)
    static let pinOld = Color(light: 0x4E7FA8, dark: 0x79A8D1)
    static let pinUser = Color(light: 0x2E7A4E, dark: 0x6CC28E)

    static let cStd = Color(light: 0x6B7785, dark: 0x9AA6B2)
    static let cTb = Color(light: 0xB8671A, dark: 0xE79A4C)
    static let cIc = Color(light: 0x1F6F8B, dark: 0x4FB3D3)
    static let c4 = Color(light: 0x7B4FA6, dark: 0xB994E0)

    /// Soft background for a status colour (pills, badges).
    static func soft(_ c: Color) -> Color {
        if c == ok { return okSoft }
        if c == warn { return warnSoft }
        if c == bad { return badSoft }
        if c == accent { return accentSoft }
        return sunk
    }

    // MARK: Type

    #if os(macOS)
    static let scale: CGFloat = 1
    #else
    static let scale: CGFloat = 1.15
    #endif

    /// Archivo Narrow: headings, big numbers, the LATOYA name.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold, relativeTo style: Font.TextStyle = .title) -> Font {
        let name = weight == .medium ? "ArchivoNarrow-Medium" : weight == .semibold ? "ArchivoNarrow-SemiBold" : "ArchivoNarrow-Bold"
        return .custom(name, size: size * scale, relativeTo: style)
    }

    /// IBM Plex Sans: everything else.
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let name: String
        switch weight {
        case .medium: name = "IBMPlexSans-Medium"
        case .semibold: name = "IBMPlexSans-SemiBold"
        case .bold, .heavy, .black: name = "IBMPlexSans-Bold"
        default: name = "IBMPlexSans-Regular"
        }
        return .custom(name, size: size * scale, relativeTo: style)
    }

    /// IBM Plex Mono: odometer, part numbers, VIN.
    static func mono(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("IBMPlexMono-Medium", size: size * scale, relativeTo: style)
    }

    // MARK: Fonts in the bundle

    /// Registers the bundled .ttf files once at launch (no Info.plist entry needed).
    static func registerFonts() {
        var urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        urls += Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? []
        for url in Set(urls) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

// MARK: - Text styles in the page's typefaces

extension Font {
    static let lLargeTitle = Theme.display(34, .bold, relativeTo: .largeTitle)
    static let lTitle = Theme.display(26, .bold, relativeTo: .title)
    static let lTitle2 = Theme.display(22, .semibold, relativeTo: .title2)
    static let lTitle3 = Theme.display(19, .semibold, relativeTo: .title3)
    static let lHeadline = Theme.sans(15, .semibold, relativeTo: .headline)
    static let lBody = Theme.sans(14.5, relativeTo: .body)
    static let lCallout = Theme.sans(14, relativeTo: .callout)
    static let lSubheadline = Theme.sans(13.5, relativeTo: .subheadline)
    static let lFootnote = Theme.sans(12.5, relativeTo: .footnote)
    static let lCaption = Theme.sans(12.5, relativeTo: .caption)
    static let lCaption2 = Theme.sans(11.5, relativeTo: .caption2)
}

// MARK: - Colour helpers

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }

    /// A colour that follows light and dark mode.
    init(light: UInt32, dark: UInt32) {
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
        #else
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
        #endif
    }
}

// MARK: - Buttons

/// The page's `.btn`: white, a thin border, 8 pt corners, semibold label.
struct WebButtonStyle: ButtonStyle {
    var primary = false
    var small = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.sans(small ? 12.5 : 13.5, .semibold))
            .lineLimit(1)
            .padding(.horizontal, small ? 10 : 13)
            .padding(.vertical, small ? 5 : 7)
            .foregroundStyle(primary ? Color.white : Theme.ink)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(primary ? Theme.accent : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(primary ? Theme.accent : Theme.line, lineWidth: 1)
            )
            .brightness(configuration.isPressed ? (primary ? -0.08 : -0.04) : 0)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

extension ButtonStyle where Self == WebButtonStyle {
    static var web: WebButtonStyle { WebButtonStyle() }
    static var webPrimary: WebButtonStyle { WebButtonStyle(primary: true) }
    static var webSmall: WebButtonStyle { WebButtonStyle(small: true) }
    static var webSmallPrimary: WebButtonStyle { WebButtonStyle(primary: true, small: true) }
}

// MARK: - Page header and small bits

/// Eyebrow, big uppercase title and lead paragraph at the top of each page.
struct PageHeader<Trailing: View>: View {
    let page: Page
    @ViewBuilder var trailing: Trailing

    var body: some View {
        let copy = page.copy
        HStack(alignment: .bottom, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: copy.eyebrow)
                #if os(macOS)
                Text(page.title.uppercased())
                    .font(Theme.display(34, .bold, relativeTo: .largeTitle))
                    .tracking(0.7)
                    .foregroundStyle(Theme.ink)
                #endif
                if !copy.lead.isEmpty {
                    Text(copy.lead)
                        .font(Theme.sans(15, relativeTo: .body))
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(3)
                        .frame(maxWidth: 760, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(page: Page) { self.init(page: page) { EmptyView() } }
}

struct Eyebrow: View {
    let text: String
    var color: Color = Theme.accentInk
    var body: some View {
        Text(text.uppercased())
            .font(Theme.sans(11.5, .bold, relativeTo: .caption))
            .tracking(1.2)
            .foregroundStyle(color)
    }
}

/// Monospaced chip with a thin border, as on the hero photo and in tables.
struct MonoChip: View {
    let text: String
    var onDark = false
    var body: some View {
        Text(text)
            .font(Theme.mono(12))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(onDark ? Color.white : Theme.ink)
            .background(onDark ? Color.black.opacity(0.35) : Theme.sunk, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(onDark ? Color.white.opacity(0.55) : Theme.line))
    }
}

extension Page {
    /// Eyebrow and lead text, the same as the web page.
    var copy: (eyebrow: String, lead: String) {
        switch self {
        case .dashboard: ("Garage", "")
        case .planner: ("Maintenance", "Last service dates come from your invoices and from anything you log here. Intervals follow Toyota's heavy-duty schedule for the 1HD-FT and are yours to change. Mileage counts in miles, like the odometer.")
        case .workDone: ("Replaced-parts history", "Every part the invoices show was renewed, pinned where it sits on your own Land Cruiser. Tap a pin or a line to find its partner.")
        case .snags: ("Garage", "Things you notice between services: a rattle, a drip, a switch that sticks. Give each one a place on the truck and an urgency, and show the list to the garage at the next visit. Open snags lower the health score on the dashboard.")
        case .checks: ("Garage", "Three routines for an 80 Series that works for its living. Tick as you go; ticks are saved, so you can start in the driveway and finish at the fuel station. “Finish” records the date and clears the list for next time.")
        case .fuel: ("Running costs", "Note every fill-up with the odometer reading. Between two brim-full tanks the page works out real consumption, cost per kilometre and range.")
        case .costs: ("Running costs", "What LATOYA has cost to keep on the road since the first invoice on file. Every figure includes VAT and comes from the invoices and your work log.")
        case .catalog: ("Toyota EPC · HDJ80R-GNMEWW · catalog 791540", "All parts groups for your VIN. Each card frames where the part lives on your car. Open a group for the official diagram, known part numbers and its history; tick groups to add them to the wish list or your overland spare parts.")
        case .wishlist: ("Shopping", "Parts you picked from the catalog or the spares list. “Find & buy” shows the best researched offers with an estimated landed cost in the Netherlands, plus direct searches by part number and by Land Cruiser 80 / J80 / HDJ80 name.")
        case .partners: ("Garages & suppliers", "The people who keep LATOYA running. Phone numbers and e-mail addresses can be copied. Visits and spend come from the invoices and your work log.")
        case .overland: ("Noordwijk → Cape Town", "Two lists for the trip: spare parts from the parts catalog or the suggestions below, and the gear to live out of the truck. Tick items off as they go in.")
        case .power: ("1HD-FT · 4.2 TD 24V", "What an upgrade turbo, and an intercooler on top of it, does to power, torque and fuel use. Peak figures come from your research note; the curves between them are drawn to match those peaks.")
        case .tires: ("Wheels & gearing", "What another tire size does to LATOYA: road speed, revs on the motorway, pulling force at the wheels, crawl speed off-road and the speedometer. Everything is compared with the tires on the truck now.")
        case .specs: ("Trip & tech", "The numbers you look up at the parts counter or under the truck, a unit converter for a British-market Land Cruiser living in a metric country, and your own glovebox notes.")
        case .facts: ("Discover", "Seventy-five years of history behind the truck in your driveway: where the name came from, what made the 80 Series different, and what LATOYA's own badges and codes tell you.")
        case .data: ("Settings", "Sync with iCloud, and back up or restore everything as one file.")
        }
    }
}

/// Rounded search box in the page's style.
struct SearchField: View {
    @Binding var text: String
    var prompt: String
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(Theme.sans(14))
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }
}
