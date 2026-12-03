# LATOYA

A native maintenance log for LATOYA, a 1997 Toyota Land Cruiser HDJ80R VX (JD-118-V). One SwiftUI app runs on Mac, iPhone and iPad. Your data is stored on each device and synced through your private iCloud (SwiftData + CloudKit), so it works offline and catches up when there's a connection.

## What's in round 1

| Screen | What it does |
|---|---|
| Dashboard | Photo header, odometer in miles and km, health score, items coming up, open snags, spending per year, build data |
| Service planner | 17 schedule items with last done, next due by mileage or date, a forecast from your average daily mileage, and per-item intervals you can change |
| Work log | The 8 garage invoices since 2024 (built in, read-only) plus your own entries. Tick which schedule items a job renews. |
| Fuel log | Fill-ups with consumption between full tanks, in L/100 km and mpg, plus cost per km |
| Snag list | Rattles, drips and warning lights, each with a place on the truck and an urgency. Swipe to mark fixed, or turn one into a work entry. |
| Data & sync | iCloud status, record counts, and import/export of the web page's backup file |

Round 2 will add the parts catalogue, wish list, overland kit, garages, checklists, specs and Land Cruiser facts. The importer already brings that data over, so nothing is lost in the meantime.

## iCloud sync: currently off

Sync needs the paid Apple Developer Program (€99/year); a free Apple ID ("Personal Team") can't sign an app with iCloud. Until then the app saves on each device separately. To turn sync on after joining:

1. Copy `Support/iCloud/LATOYA.entitlements` and `Support/iCloud/LATOYA-macOS.entitlements` over the two files with the same names in `LATOYA/`.
2. In `LATOYA/LATOYAApp.swift`, set `iCloudEnabled = true`.
3. In Signing & Capabilities, pick the paid team and check the iCloud container (step 3 below).

Data you entered before stays and is uploaded on the first run with sync on. Import a backup on one device only.

## First-time setup on your Mac

You need Xcode 16 or later. A free Apple ID works while sync is off; iCloud sync needs the paid Apple Developer Program.

1. **Open the project.** In Xcode: *Clone Git Repository…* → `https://github.com/Chris-O77/lc80-log`. Then open `LATOYA.xcodeproj`.
2. **Signing.** Click the blue **LATOYA** project → target **LATOYA** → **Signing & Capabilities**. Under *Team*, pick your developer team. If Xcode says the bundle identifier is taken, change `com.chriso77.latoya` to something of your own. Then change the container in the next step to match: `iCloud.<your bundle id>`.
3. **iCloud.** In the same tab, the **iCloud** section should show *CloudKit* ticked with container `iCloud.com.chriso77.latoya`. If the container is red, press the **↻** refresh button, or **+** to create it. Also check that **Background Modes → Remote notifications** is listed. If a capability is missing, add it with **+ Capability**.
4. **Run on the Mac.** At the top, set the run destination to **My Mac** and press **⌘R**.
5. **Run on the iPhone.** Connect the phone with a cable, select it as the run destination and press **⌘R**. The first time, on the phone open *Settings → General → VPN & Device Management*, trust your developer certificate, and turn on *Developer Mode* if asked.
6. **Bring your data over, once.** On the LATOYA Garage web page, press **Backup** to download `LATOYA backup <date>.json`. In the Mac app, go to **Data & sync** → **Import a backup…** and choose that file. Do this on **one** device only; iCloud copies it to the others within a minute or so.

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
  Views/                   One file per screen plus shared pieces (Common.swift)
  Resources/reference.json Generated from the web page's data
  Assets.xcassets          App icon, accent colour, photos of the truck
```

## Notes

- The odometer reads **miles**; km is shown alongside (× 1.609344).
- The bundled invoices live in `reference.json`, not in iCloud, so they can never be duplicated by syncing.
- CloudKit schema: while you run from Xcode the app uses the iCloud *development* environment. Before a TestFlight or App Store build, deploy the schema to production in the CloudKit Console.
