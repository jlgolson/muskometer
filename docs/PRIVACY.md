# Privacy

Muskometer is designed to be a **local, read-only** menu bar utility. It does not run analytics, ads, or account systems.

## What stays on your Mac

Preferences are stored in **UserDefaults** under the app bundle ID (`org.muskometer.app`). A mirrored catalog of each tracked person’s holdings, today’s paper P/L, and sparkline samples is also written to the **App Group** (`group.org.muskometer.app`) so Desktop widgets can show those numbers without leaving your Mac (each widget instance chooses its own person in Edit Widget):

- TSLA and SPCX share counts (including SEC-synced ownership defaults)
- Issuer shares outstanding for market-cap parity (company totals, separate from ownership)
- Menu bar display mode, trend icon preference, and market-cap parity card toggle
- Share format (copy image card vs text summary)
- Automatic update-check preference (Sparkle; GitHub notify remains a non-Sparkle fallback in tests)
- Auto-refresh interval
- Launch-at-login setting
- Last SEC holdings sync timestamp
- Daily-record extremes (best/worst session paper gains and related day keys)
- Intraday sparkline samples (combined paper-gain series for the latest session, seeded from Yahoo day-chart history and extended during RTH)
- Gain-threshold notification IDs and per-threshold state

No database, no cloud sync, no third-party SDKs.

## What leaves your Mac

The app makes **outbound HTTPS** requests only:

| Destination | Purpose |
|-------------|---------|
| Yahoo Finance (`query1.finance.yahoo.com`) | Live TSLA and SPCX quotes |
| SEC EDGAR (`data.sec.gov`, `www.sec.gov`) | Public Form 4 filings (ownership) and companyfacts (issuer outstanding) |
| Sparkle appcast (`muskometer.org`) | Optional in-app update checks when enabled (after the feed is published on Pages) |
| GitHub Releases / release assets (`github.com`, `release-assets.githubusercontent.com`) | Optional Sparkle download enclosures; legacy GitHub Releases API notify path when Sparkle is not active |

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

If this policy changes materially, it will be updated in this repository. The current public release is **0.2.1**.

## Contact

Privacy questions: [info@muskometer.org](mailto:info@muskometer.org)

---

© [Jordan Golson](https://jordangolson.com) · [info@muskometer.org](mailto:info@muskometer.org) · MIT License