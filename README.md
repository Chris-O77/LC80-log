# LATOYA

A native maintenance log for LATOYA, a 1997 Toyota Land Cruiser HDJ80R VX (JD-118-V). One SwiftUI app runs on Mac, iPhone and iPad. Your data is stored on each device and synced through your private iCloud (SwiftData + CloudKit), so it works offline and catches up when there's a connection.

## Pages

The sidebar follows the web page's menu. On the Mac every page is also in the **Go** menu.

| Group | Page | What it does |
|---|---|---|
| Garage | Dashboard | Photo header, odometer in miles and km, health score, items coming up, open snags, spending per year, build data |
| | Service planner | 17 schedule items with last done, next due by mileage or date, a forecast and intervals you can change |
| | Work done | Every job on photos of the truck (front, rear, engine bay) with numbered pins you can move, visits per year, Hemcar advice, links to the catalog groups |
| | Snag list | Rattles, drips and warning lights with a place on the truck and an urgency |
| | Checklists | Weekly walk-round, before a long trip, after off-road; ticks are saved and “Finish” records the date |
| Running | Fuel log | Fill-ups with consumption between full tanks, in L/100 km and mpg, plus cost per km |
| | Costs | Totals, per month and per mile, charts per year and per shop, sortable visit table, CSV export |
| Parts | Parts catalog | 156 Toyota groups with their place on the truck, known part numbers, Partsouq by VIN, custom parts; add to the wish list or spares |
| | Wish list | Status, quantity, quality and priority; researched offers with landed cost in NL, search terms and shop links; CSV export |
| | Partners | Garages and suppliers with route links, call/email/copy, visits and spend from the invoices |
| Trip & tech | Overland | Spare parts and gear with packed ticks, suggested spares, fluids to carry |
| | Power | Standard, turbo and turbo + intercooler: torque and power curves, side-by-side table, range and diesel per trip, readiness checks |
| | Tires | Compare up to three sizes to scale: speed vs rpm, pulling force, crawl speed, speedometer error, fitment; drivetrain you can edit |
| | Specs & tools | 1HD-FT data, unit converter, fluids, part numbers on file, glovebox notes |
| Discover | Land Cruiser facts | Fact of the day, ten generations, fact cards by category and a six-question quiz |
| | Data & sync | iCloud status, record counts, import/export of the web page's backup file |

Not in the app: reading an invoice with Claude and “Research now” on the wish list. Run those on the web page; a backup import brings the results over.

### Mac shortcuts

| Keys | Action |
|---|---|
| ⌘K | Search everything (pages, work, catalog groups and part numbers, lists, partners, facts) |
| ⌘N | Log work |
| ⌥⌘F | Fuel fill-up |
| ⌥⌘S | Report a snag |
| ⌥⌘O | Update odometer |
| ⌘1 … ⌘9 | Dashboard, Service planner, Work done, Snag list, Fuel log, Parts catalog, Wish list, Overland, Power |

The toolbar shows the odometer (click to update it), search and an **Add** menu for the same quick actions.

## iCloud sync

Sync is on and needs the paid Apple Developer Program. To build with a free Apple ID instead, set `Sync.iCloudEnabled = false` in `LATOYA/LATOYAApp.swift` and empty the two `.entitlements` files in `LATOYA/` (the iCloud versions are kept in `Support/iCloud/`).

## First-time setup on your Mac

You need Xcode 16 or later and the paid Apple Developer Program (for iCloud sync).

1. **Open the project.** In Xcode: *Clone Git Repository…* → `https://github.com/Chris-O77/lc80-log`. Then open `LATOYA.xcodeproj`.
2. **Signing.** Click the blue **LATOYA** project → target **LATOYA** → **Signing & Capabilities**. Under *Team*, pick your developer team. If Xcode says the bundle identifier is taken, change `com.chriso77.latoya` to something of your own. Then change the container in the next step to match: `iCloud.<your bundle id>`.
3. **iCloud.** In the same tab, the **iCloud** section should show *CloudKit* ticked with container `iCloud.com.chriso77.latoya`. If the container is red, press the **↻** refresh button, or **+** to create it. Also check that **Background Modes → Remote notifications** is listed. If a capability is missing, add it with **+ Capability**.
4. **Run on the Mac.** At the top, set the run destination to **My Mac** and press **⌘R**.
5. **Run on the iPhone.** Connect the phone with a cable, select it as the run destination and press **⌘R**. The first time, on the phone open *Settings → General → VPN & Device Management*, trust your developer certificate, and turn on *Developer Mode* if asked.
6. **Your data is built in.** The app includes LATOYA's records as of 3 Dec 2026 (odometer 227,564 mi, work entries, wish list, own parts, overland kit, garages, price research). The Mac loads them on its first launch and iCloud copies them to the iPhone. If you need them on a device straight away, use **Data & sync → Load LATOYA's data**. For newer changes made on the web page, press **Backup** there and use **Import a backup…**.

Use the same Apple ID on every device. iCloud sync does not work in the iOS Simulator unless you sign in to iCloud there too.

## Project layout

```
LATOYA.xcodeproj           Xcode project (Xcode 16 synchronised folder: new files in LATOYA/ are picked up automatically)
LATOYA/
  LATOYAApp.swift          App entry, SwiftData container with CloudKit
  Model/
    Models.swift           SwiftData models (CloudKit-safe: defaults on every field, no relationships)
    Reference.swift        Bundled read-only data: build data, garage invoices, schedule, parts catalogue
    Garage.swift           Due-date logic, health score, odometer, spending, fuel consumption
    Backup.swift           Import/export of the web page's backup JSON
    Library.swift          content.json types, photo pins, power curves and tyre maths
  Views/                   One file per screen plus shared pieces (Common.swift)
  Resources/reference.json Generated from the web page's data (schedule, invoices)
  Resources/content.json   Catalog groups, photo pins, power, tires, facts, quiz, checklists, specs
  Resources/seed.json      LATOYA's own records, loaded on first launch
  Assets.xcassets          App icon, accent colour, photos of the truck
```

## Notes

- The odometer reads **miles**; km is shown alongside (× 1.609344).
- The bundled invoices live in `reference.json`, not in iCloud, so they can never be duplicated by syncing.
- CloudKit schema: while you run from Xcode the app uses the iCloud *development* environment. Before a TestFlight or App Store build, deploy the schema to production in the CloudKit Console.

## Look and feel

The apps use the same design as the LATOYA Garage web page: on the Mac you get the dark sidebar with the yellow plate, the top bar with search, the odometer and **+ Add**, and the same dashboard. Colours, fonts and the shapes of cards, pills and buttons live in `LATOYA/Views/Theme.swift`. The typefaces (Archivo Narrow, IBM Plex Sans and IBM Plex Mono, all under the SIL Open Font License) ship in `LATOYA/Resources/Fonts` and are registered when the app starts.
