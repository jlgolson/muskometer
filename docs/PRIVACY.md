# Privacy

Muskometer is designed to be a **local, read-only** menu bar utility. It does not run analytics, ads, or account systems.

## What stays on your Mac

Local preferences and records are stored in **UserDefaults** under the app bundle ID (`org.muskometer.app`). Builds with authorized access to the **App Group** (`group.org.muskometer.app`) share one local catalog with Desktop widgets. It contains per-person holdings, chart samples and the selected person’s latest snapshot. Release builds without that access use the public holdings feed with bundled defaults as a fallback. Each widget can track its own person.

Local data includes the following items.

- One cached copy of the public holdings file and per-person share counts and overrides
- For standalone widgets, the latest successful quote totals, ticker breakdown, matching holdings and timestamp per person in the widget's own local preferences. This fallback includes no chart history.
- Issuer shares outstanding for market-cap parity (company totals, separate from ownership)
- Menu bar display mode, trend icon preference, and market-cap parity card toggle
- Share format and optional global copy shortcut (off by default)
- Automatic update-check preference for Sparkle
- Auto-refresh interval
- Launch-at-login setting
- Last holdings sync and attempt timestamps
- Daily-record extremes (best/worst session paper gains and related day keys)
- Intraday sparkline samples (combined paper-gain series for the latest session, seeded from Yahoo day-chart history and extended during RTH)
- Gain-threshold notification IDs and per-threshold state

Global copying requires Accessibility permission. When enabled, Muskometer checks keyboard events for ⇧⌘C in other apps. It does not record or transmit keystrokes. Sparkle handles app updates.

## What leaves your Mac

The app makes **outbound HTTPS** requests only:

| Destination | Purpose |
|-------------|---------|
| Yahoo Finance (`query1.finance.yahoo.com`) | Quotes and chart history for the tickers tracked by the app or widget |
| GitHub (`raw.githubusercontent.com`) | One public holdings file for all people. Only the scheduled publisher contacts the SEC. |
| Sparkle appcast (`muskometer.org`) | Manual checks and optional automatic checks for updates |
| GitHub Releases / release assets (`github.com`, `release-assets.githubusercontent.com`) | Downloads of signed releases through Sparkle |

The About section works offline. Opening a filing or estimate link sends your browser to the SEC or Bloomberg.

These services receive standard request metadata (IP address, TLS handshake, etc.) as any HTTPS client would. Muskometer does **not** send your name, email, Apple ID, or other personal identifiers.

## What we do not collect

- No analytics or crash-reporting SDKs
- No API keys or secrets in the binary
- No access to Keychain, Contacts, Photos, or arbitrary files
- No inbound network listeners

## App Sandbox

When codesigned with entitlements (Xcode builds and signed releases), Muskometer runs with **App Sandbox** enabled; entitlements are limited to sandboxing, outbound network client access, the App Group used by Desktop widgets, and Sparkle installer XPC lookup. The unsigned `package-dmg.sh` fallback does **not** embed those entitlements. See [SECURITY.md](../SECURITY.md) for the full policy.

## Children

Muskometer is not directed at children and does not knowingly collect personal information from anyone.

## Changes

If this policy changes materially, it will be updated in this repository. The current public release is **0.3.1**.

## Contact

Privacy questions: [info@muskometer.org](mailto:info@muskometer.org)

---

© [Jordan Golson](https://jordangolson.com) · [info@muskometer.org](mailto:info@muskometer.org) · MIT License
