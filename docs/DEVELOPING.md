# Developing Muskometer

Thanks for poking around the code. This is a small SwiftUI menu bar app — easy to build and test locally.

## Prerequisites

- macOS 26.0+
- **Xcode 26+** (macOS 26 SDK)
- Command Line Tools (`xcode-select --install` if needed)

## Liquid Glass

Muskometer targets **macOS 26**. Popover/Settings **content cards** use `MuskometerGlass`: `Color(nsColor: .controlBackgroundColor).opacity(0.80)` (v0.1.5 used 0.55; raised for contrast) — not ultra-clear Liquid Glass on every card, not fully opaque share-card fills. Rebuild with the macOS 26 SDK for system bars/controls.

App icons ship as full-bleed PNGs (system applies the squircle + specular edge treatment). For a full layered Liquid Glass icon (Default / Dark / Clear / Tinted), author an Icon Composer `.icon` from [Apple Design Resources](https://developer.apple.com/design/resources/) and add it to the Xcode target — step-by-step in `design/README.md`. PNG `AppIcon.appiconset` remains the shipping path until a `.icon` is committed.

## Clone & open

```bash
git clone https://github.com/jlgolson/muskometer.git
cd muskometer
open Muskometer.xcodeproj
```

In Xcode:

1. Scheme: **Muskometer**
2. Destination: **My Mac**
3. Run: **⌘R**

The app appears in your menu bar immediately. No Dock icon — that's intentional (`NSApplication.shared.setActivationPolicy(.accessory)`).

## Verify script

Run the full check suite **locally** before opening or merging a PR (not on GitHub Actions — hosted macOS runners are too expensive for full `xcodebuild`):

```bash
scripts/verify.sh
```

If `xcode-select -p` points to the standalone Command Line Tools, select the full Xcode installation for just this run.

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer scripts/verify.sh
```

This runs:

1. **Debug build / typecheck** — `xcodebuild` (needed for Sparkle SPM)
2. **Unit tests** — `xcodebuild test` on macOS
3. **Release build** — sanity compile
4. **Entitlements check** — verifies sandbox and outbound network access on the Release app and embedded widget, plus the Debug App Group declarations
5. **Live Yahoo API** — public endpoint + bundled-count paper-gain math (local default)
6. **Marketing HTML** — rejects removed product surfaces

### Skipping live Yahoo

Live Yahoo is on by default so you catch integration regressions. To skip:

```bash
MUSKOMETER_SKIP_LIVE_YAHOO=1 scripts/verify.sh
```

## Tests

Run tests from Xcode (**⌘U**) or Terminal:

```bash
xcodebuild test \
  -scheme Muskometer \
  -configuration Debug \
  -destination 'platform=macOS' \
  -parallel-testing-enabled NO
```

Tests live in `MuskometerTests/`:

- `MuskometerTests.swift`: shared baseline formatters, quote/parity math, sample storage, and helpers.
- `OwnershipSyncTests.swift` covers dated Form 4 reconstruction, SEC transport fixtures, exact numeric parsing and companyfacts deduplication. XML anchors load from `Fixtures/Ownership/` relative to the test source. The in-memory fixtures skip the delay between requests. A dedicated test checks the default 120 ms pacing against two local responses.
- `NotificationServicesTests.swift`: controlled delivery suspension, crossing/rearm/retry, bounded polling workers, and durable day-close acknowledgment.
- `InterfaceAndCalendarTests.swift`: real hosted popover constraints, mock login-service status, holidays, and early closes.
- `RefreshLifecycleTests.swift`: controlled services/clock/sleeper for refresh ordering, closing recovery, stale timestamps, bounded requests, and stop/deallocation.

The verify script runs one inert XCTest host with a separate bundle identifier and the Release sandbox entitlements. It cleans its temporary build directories on exit and retains the result bundle if XCTest fails. Direct Xcode tests use the normal app identifier, so quit any running Muskometer instance first when testing that way. The review-fixes execution uses its shared launch guard to serialize all tests/probes and disable parallel test hosts. Notification and login tests use boundary mocks; they do not send real alerts or change login items. `refresh()` returning completes its admitted quote work, but does not guarantee gain-alert or day-close delivery completion. An incomplete quote batch can start pending day-close delivery without returning a summary handle for `refresh()` to await. Callers and tests asserting delivery effects must await the actual controlled delivery boundary.

The split preserved the 248 baseline test identifiers and bodies before behavior fixes. Only reviewed bug assertions changed subsequently. The [validation record](marshal/plans/2026-09-10-review-fixes/reviews/task-6-validation/README.md) maps all twelve findings to regressions and records the final test count, baseline audit, exact source hashes, and public/hosted evidence. Public checks are point-in-time results. Standalone hosted captures validate layout and controls; without the asset catalog they do not establish color fidelity.

## Project layout

```
muskometer/
├── Muskometer/
│   ├── App/              # MuskometerApp, AppDelegate, notifications
│   ├── ViewModels/       # GainsViewModel (@Observable)
│   ├── Views/            # Menu bar label, popover, settings
│   ├── Models/           # StockQuote, GainsSnapshot, holdings
│   ├── Services/         # Yahoo Finance, shared holdings feed, EDGAR publisher logic, market hours
│   ├── Utilities/        # Formatters, AppSettings, holdings/outstanding, parity, WidgetBridge
│   └── Resources/        # Assets, Info.plist, entitlements
├── MuskometerWidget/     # WidgetKit extension (small / medium / large)
├── MuskometerTests/
├── scripts/
│   ├── verify.sh         # Local typecheck / tests / Release / entitlements
│   ├── package-dmg.sh    # Unsigned DMG + zip (contributor fallback)
│   └── release.sh        # Signed + notarized DMG/zip + Sparkle appcast (public ship path)
├── Config/               # Optional local signing overrides (gitignored)
└── docs/                 # GitHub Pages site + documentation
```

See [ARCHITECTURE.md](ARCHITECTURE.md) for how the pieces connect.

## Code signing

`DEVELOPMENT_TEAM` is empty in `Muskometer.xcodeproj` so the repo builds **unsigned** for anyone out of the box. That is intentional — do not commit your Team ID to `project.pbxproj`.

### Local Debug signing (optional)

1. Open the project in Xcode.
2. Select the **Muskometer** target → **Signing & Capabilities**.
3. Set your **Team** (paid team `Y3CW6K792Q` for Mikado / release parity; Personal Team is fine for unsigned-less local runs).
4. Bundle ID: `org.muskometer.app` (change if it conflicts with your account).
5. Repeat Team selection on the **MuskometerWidget** target (`org.muskometer.app.widget`).

### App Groups (required for Desktop widgets) — one-time portal / Xcode

Desktop widgets share a per-person catalog through App Group `group.org.muskometer.app`. A **wildcard** “Mac Team Provisioning Profile: \*” can codesign the App Group entitlement into the binary while the **profile omits** `com.apple.security.application-groups`. Then the group container may appear empty (no `widget-catalog.json` / Preferences) and widgets cannot read the menulet’s dense sparkline samples.

**Do this once per Apple team** (Account Holder or Admin):

#### Option A — Xcode (usually enough)

1. Xcode → **Muskometer** target → **Signing & Capabilities** → **+ Capability** → **App Groups**.
2. Check **`group.org.muskometer.app`** (create it if missing).
3. Repeat on **MuskometerWidget** (same group checked).
4. Ensure **Team** is the paid team (`Y3CW6K792Q`), not a Personal Team, on **both** targets.
5. Build once with automatic signing so Xcode registers **explicit** App IDs and regenerates Mac Development profiles:
   ```bash
   export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
   xcodebuild -scheme Muskometer -configuration Debug -destination 'platform=macOS' \
     DEVELOPMENT_TEAM=Y3CW6K792Q \
     -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
     build
   ```
6. Confirm the embedded profile is **not** wildcard and includes App Groups:
   ```bash
   ./scripts/check-app-group-profile.sh path/to/Muskometer.app
   ```

#### Option B — developer.apple.com

1. [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list) → **Identifiers** → **+** → register App Group `group.org.muskometer.app` (if missing).
2. Register / edit **explicit** App IDs (not `*`):
   - `org.muskometer.app`
   - `org.muskometer.app.widget`
3. For **each** App ID: enable **App Groups** → **Configure** → assign `group.org.muskometer.app` → Save.
4. Profiles that used the old App ID are invalid — delete stale Mac Development profiles for these IDs (or let Xcode regenerate with **Automatically manage signing** + `-allowProvisioningUpdates`).
5. Rebuild and re-run `./scripts/check-app-group-profile.sh`.

After a good profile: launch the app, then
`~/Library/Group Containers/group.org.muskometer.app/widget-catalog.json` should appear with dense `sparklineSamples`.

### Recommended: local xcconfig (no pbxproj edits)

```bash
cp Config/Release.xcconfig.example Config/Release.xcconfig
# Edit DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

`Config/Release.xcconfig` is gitignored. `scripts/release.sh` reads it when `APPLE_TEAM_ID` is unset.

### Distribution (maintainers)

Public releases use **`./scripts/release.sh`** (Developer ID + notarization + Sparkle appcast). `./scripts/package-dmg.sh` remains an unsigned fallback for contributors without Apple signing credentials — see **[RELEASE.md](RELEASE.md)**.

```bash
./scripts/release.sh --preflight   # then ./scripts/release.sh
```

**Release vs Debug entitlements:** Developer ID archives fail when App Groups are in the entitlements but the team has no **Developer ID** provisioning profile that authorizes `group.org.muskometer.app` on the explicit App IDs. Until those profiles exist, **Release** uses `Muskometer.Release.entitlements` / `MuskometerWidget.Release.entitlements` (sandbox + network, no App Groups). Widgets still load via Edit Widget + Yahoo; menu-bar → widget catalog sync needs Debug entitlements (with App Groups) plus the portal/Xcode steps above. After Developer ID profiles are installed, point both Release `CODE_SIGN_ENTITLEMENTS` build settings back at the App Group plists (or set `PROVISIONING_PROFILE_SPECIFIER` and keep App Groups).

## Entitlements

`Muskometer/Muskometer.entitlements` and `MuskometerWidget/MuskometerWidget.entitlements`:

- `com.apple.security.app-sandbox` — enabled
- `com.apple.security.application-groups` — `group.org.muskometer.app` (menu bar ↔ WidgetKit catalog; **must** be on the provisioning profile, not only in the entitlements plist)
- `com.apple.security.network.client` — outbound HTTPS (Yahoo, GitHub, Sparkle feed/enclosures)
- `com.apple.security.temporary-exception.mach-lookup.global-name` — Sparkle installer XPC (`*-spks` / `*-spki`) on the app target only

No Keychain access entitlement. WidgetKit reads a single atomic `widget-catalog.json` in the App Group container. A successful publication retires older suite copies. Release builds without group access skip publication.

## Useful commands

```bash
# Debug build only
xcodebuild -scheme Muskometer -configuration Debug build

# Release build
xcodebuild -scheme Muskometer -configuration Release build

# Typecheck without Xcode GUI
SDK=$(xcrun --show-sdk-path)
swiftc -typecheck -target arm64-apple-macos26.0 -sdk "$SDK" \
  -module-name Muskometer -parse-as-library \
  $(find Muskometer -name "*.swift" | sort)
```

## Contributing

See [CONTRIBUTING.md](../CONTRIBUTING.md). Short version: fork, branch, run `scripts/verify.sh`, open a PR.

---

© [Jordan Golson](https://jordangolson.com) · [info@muskometer.org](mailto:info@muskometer.org)
