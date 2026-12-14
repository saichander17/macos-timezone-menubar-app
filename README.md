# macOS Time Zone Menu Bar App

A tiny macOS menu bar app for converting times across 3 time zones.

- Shows the current time in 3 time zones (Singapore, India and Paris by default).
- Edit the time or date in any zone and the others update instantly.
- Resets to the current time 10 minutes after your last edit, or right away with **Reset** (⌘R).
- Change any zone by clicking its name and searching by city, country, code or offset (`France`, `Tokyo`, `IST`, `GMT+1`).
- Remembers the zones you picked last.
- The menu bar shows the live time of the first zone, e.g. `SGT 14:32`.

## Privacy and security

- **No network access.** The app makes no network calls, and it is built with the macOS App Sandbox with no extra permissions, so macOS itself blocks all network access (incoming and outgoing).
- **No file access.** The sandbox also blocks access to your files, other apps' data, camera, microphone, contacts and location. The app can only write to its own container, where it stores your chosen time zones.
- **Hardened runtime** is enabled, so other processes can't inject code into it.
- **No data collection, analytics or telemetry.**

Time zone conversion uses the time zone data that ships with macOS. Country names are generated from the system's `/usr/share/zoneinfo/zone.tab` at build time and compiled in.

## Requirements

- macOS 13 (Ventura) or later
- Xcode Command Line Tools (`xcode-select --install`)

## Build and install

No release binaries are provided; build from source so you can see exactly what you run.

```bash
git clone https://github.com/saichander17/macos-timezone-menubar-app.git
cd macos-timezone-menubar-app
./build.sh
```

This creates `build/TimeZoneWidget.app`, signed locally (ad-hoc) with the sandbox entitlements in `TimeZoneWidget.entitlements`.

To install it for your user only:

```bash
mkdir -p ~/Applications && cp -R build/TimeZoneWidget.app ~/Applications/ && open ~/Applications/TimeZoneWidget.app
```

To start it at login, open **System Settings → General → Login Items** and add `TimeZoneWidget` from your home folder's Applications folder.

To verify the sandbox is on:

```bash
codesign -d --entitlements - build/TimeZoneWidget.app
```

## Customizing

All the code is in [`Sources/main.swift`](Sources/main.swift).

- Number of zones: `static let zoneCount = 3`
- Auto-reset delay: `static let resetAfter: TimeInterval = 10 * 60`
- Menu bar abbreviations: `knownAbbreviations`

Rebuild with `./build.sh` after changes.

## License

[MIT](LICENSE). Provided "as is", without warranty of any kind. Use at your own risk.
