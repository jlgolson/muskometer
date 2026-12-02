# Security Policy

Muskometer is a read-only menu bar utility. It does not handle payments, accounts, or personal financial data.

## What the app does

- Fetches **public** stock quotes from Yahoo Finance (`query1.finance.yahoo.com`)
- Fetches **public** SEC EDGAR Form 4 filings for Elon Musk's reported ownership holdings
- Fetches **public** SEC companyfacts (issuer shares outstanding) for the optional market-cap parity card
- Stores preferences locally in **UserDefaults** (ownership counts, issuer outstanding, refresh interval, display mode, parity card toggle, launch-at-login)

## What the app does *not* do

- No analytics or tracking SDKs
- No API keys or secrets in the binary
- No inbound network listeners
- No access to Keychain, Contacts, Photos, or arbitrary files

## Sandbox

**When the app is codesigned with entitlements** (Xcode Debug/Release runs, and optional Developer ID / notarized builds via `scripts/release.sh`), it runs with **App Sandbox** enabled. Entitlements are limited to:

- `com.apple.security.app-sandbox`
- `com.apple.security.network.client` (outbound HTTPS only)
- `com.apple.security.temporary-exception.mach-lookup.global-name` for Sparkle’s installer XPC (`*-spks` / `*-spki`)

Defined in `Muskometer/Muskometer.entitlements`.

### Public GitHub Releases

Shipped DMGs from `scripts/release.sh` are **Developer ID–signed and notarized** and embed the sandbox entitlements above.

`scripts/package-dmg.sh` remains an **unsigned** contributor fallback (`CODE_SIGNING_ALLOWED=NO`, no embedded entitlements / not sandboxed). Do not describe that path as the public Gatekeeper-clean install. See [docs/RELEASE.md](docs/RELEASE.md).

## Reporting a vulnerability

If you find a security issue, please **do not** open a public issue with exploit details.

Instead:

1. Open a [GitHub Security Advisory](https://github.com/jlgolson/muskometer/security/advisories/new), or
2. Email [info@muskometer.org](mailto:info@muskometer.org)

We'll acknowledge receipt and work on a fix. This is a solo side project — please allow reasonable time for response.

## Supported versions

| Version | Supported | Notes |
|---------|-----------|-------|
| 0.1.x   | ✅        | Current public release line (0.1.8) |
| < 0.1   | ❌        | Pre-release / not distributed |

---

© [Jordan Golson](https://jordangolson.com) · [info@muskometer.org](mailto:info@muskometer.org)