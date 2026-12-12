# Releasing Muskometer

Guide for maintainers shipping builds to [GitHub Releases](https://github.com/jlgolson/muskometer/releases).

## Primary path: signed + notarized DMG (+ Sparkle)

**This is what we ship on GitHub Releases.** Use `scripts/release.sh` on a Mac with Developer ID + notary credentials (Keychain profile `muskometer-notary`). Publish `docs/appcast.xml` so Sparkle can find updates.

The pipeline:

1. **Archive** a Release build with your **Developer ID Application** certificate
2. **Export** as `developer-id`
3. Package **`dist/Muskometer-<version>.dmg`** (drag-to-Applications layout) and a **`.zip`** fallback
4. **Notarize** with `xcrun notarytool` and staple the ticket (recommended)
5. **Generate** `dist/appcast.xml` with Sparkle’s `generate_appcast` (EdDSA key in login keychain)
6. **Upload** DMG/zip to a GitHub Release tagged `v<version>`, then publish the appcast to `docs/appcast.xml` (GitHub Pages → `https://muskometer.org/appcast.xml`)

### Preflight (no build)

Checks Team ID resolution (env, `Config/Release.xcconfig`, or auto-detect from Developer ID cert), cert presence, notarization credentials, and `generate_appcast` availability without archiving:

```bash
./scripts/release.sh --preflight
# Auto-detects Team ID from the Developer ID cert and a working notarytool
# profile (e.g. muskometer-notary). Or set NOTARY_PROFILE / APPLE_TEAM_ID explicitly.
```

Exit `0` means signing is ready. Missing notary creds still exits `0` with a warning (package will sign but Gatekeeper may warn until you notarize). Missing Team ID or Developer ID cert exits non-zero.

### Full signed release

```bash
./scripts/release.sh
```

Then publish with **user-facing** notes (first-time visitors on the Releases page — no Developer ID / notarization / Gatekeeper / SMAppService / recut / notary IDs). `release.sh` writes `dist/release-notes.md` via `scripts/release-notes.sh` from `CHANGELOG.md` plus install steps:

```bash
gh release create v0.1.8 \
  dist/Muskometer-0.1.8.dmg \
  dist/Muskometer-0.1.8.zip \
  --title "Muskometer 0.1.8" \
  --notes-file dist/release-notes.md

# Or edit an existing release in place:
# gh release edit v0.1.8 --notes-file dist/release-notes.md

# Publish Sparkle feed (GitHub Pages)
cp dist/appcast.xml docs/appcast.xml
git add docs/appcast.xml && git commit -m "Publish Sparkle appcast for 0.1.8" && git push
```

Keep `CHANGELOG.md` version sections visitor-readable; CI and `release-notes.sh` paste them into the GitHub body. If CI already created a release for the same tag, replace assets carefully and refresh the body with `release-notes.sh` so checksums stay accurate.

### Sparkle keys (one-time)

EdDSA keys live in the login keychain (`generate_keys` from the Sparkle release tools). The public key is embedded as `SUPublicEDKey` in `Muskometer/Resources/Info.plist`. The private key must never be committed. `generate_appcast` reads it from the keychain (or `SPARKLE_PRIVATE_KEY_FILE`).

### One-time Apple setup

#### 1. Enroll in the Apple Developer Program

You need a paid [Apple Developer Program](https://developer.apple.com/programs/) membership ($99/year) to distribute outside the Mac App Store.

#### 2. Create a Developer ID Application certificate

1. Open [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/certificates/list)
2. **+** → **Developer ID Application** → follow the CSR steps in Keychain Access
3. Download the `.cer` and double-click to install it in your **login** keychain

Verify:

```bash
security find-identity -v -p codesigning | grep "Developer ID Application"
```

#### 3. Note your Team ID

At [Membership details](https://developer.apple.com/account#MembershipDetailsCard), copy your **Team ID** (10 characters, e.g. `AB12CD34EF`).

#### 4. Set up notarization credentials (pick one)

Apple requires **notarization** for Gatekeeper on modern macOS. Choose the method you prefer:

##### Option A — Keychain profile (recommended for local releases)

Uses an [App Store Connect API key](https://developer.apple.com/documentation/appstoreconnectapi/creating_api_keys_for_app_store_connect_api):

1. [App Store Connect → Users and Access → Integrations → App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api) → **+** to create a key (Admin or Developer role)
2. Download the `.p8` file (only available once)
3. Store the key and create a notarytool profile:

```bash
xcrun notarytool store-credentials "muskometer-notary" \
  --key-id "YOUR_KEY_ID" \
  --issuer "YOUR_ISSUER_ID" \
  --key "/path/to/AuthKey_XXXXXXXX.p8"
```

Set before releasing:

```bash
export NOTARY_PROFILE=muskometer-notary
```

##### Option B — API key env vars (good for CI)

```bash
export APPLE_API_KEY_ID=XXXXXXXXXX
export APPLE_API_KEY_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
export APPLE_API_KEY_PATH=/path/to/AuthKey_XXXXXXXX.p8
```

##### Option C — Apple ID + app-specific password (legacy)

1. [appleid.apple.com](https://appleid.apple.com) → Sign-In and Security → **App-Specific Passwords**
2. Generate a password for `notarytool`

```bash
export APPLE_ID=you@example.com
export APPLE_APP_SPECIFIC_PASSWORD=xxxx-xxxx-xxxx-xxxx
export APPLE_TEAM_ID=AB12CD34EF
```

### Environment variables

| Variable | Required | Description |
|----------|----------|-------------|
| `APPLE_TEAM_ID` | Yes (signed release) | 10-character Team ID |
| `CODESIGN_IDENTITY` | No | Default: `Developer ID Application` |
| `NOTARY_PROFILE` | No | Keychain profile name from `notarytool store-credentials` |
| `APPLE_API_KEY_ID` | No | API key ID (with issuer + path) |
| `APPLE_API_KEY_ISSUER_ID` | No | API key issuer UUID |
| `APPLE_API_KEY_PATH` | No | Path to `AuthKey_*.p8` |
| `APPLE_ID` | No | Apple ID for legacy notarization |
| `APPLE_APP_SPECIFIC_PASSWORD` | No | App-specific password |
| `NOTARIZE=0` | No | Skip notarization even if creds exist |

CLI flags for `scripts/release.sh`: `--preflight` (alias `-n` / `--dry-run`) checks credentials without building; `--help` prints usage.
Optional local config file (gitignored):

```bash
cp Config/Release.xcconfig.example Config/Release.xcconfig
# Edit DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

`release.sh` reads `DEVELOPMENT_TEAM` from `Config/Release.xcconfig` if `APPLE_TEAM_ID` is unset.

### Version bump (when needed)

Update in Xcode or in `Muskometer.xcodeproj` / `Info.plist`:

- `MARKETING_VERSION` → `CFBundleShortVersionString` (e.g. `0.1.7`)
- `CURRENT_PROJECT_VERSION` → `CFBundleVersion` (e.g. `28`)

Commit the version bump before tagging.

---

## CI tag workflow (still unsigned)

Publishing the signed release with its tag lets CI detect the existing release and preserve its assets and checksums. Pushing a standalone `v*` tag runs [`.github/workflows/release.yml`](../.github/workflows/release.yml) with `package-dmg.sh` (unsigned). **Canonical user-facing assets** are the notarized files from local `release.sh` — upload/replace the GitHub Release DMG/zip after CI if needed, then refresh SHA-256 notes in the release body.

To automate notarized CI later, store Apple secrets in the repo and switch the workflow to `release.sh`.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `No identity found` | Install Developer ID Application cert; unlock keychain |
| `APPLE_TEAM_ID is not set` | Export env var, use `Config/Release.xcconfig`, or install a Developer ID cert (auto-detect) |
| Export fails provisioning | Ensure bundle ID `org.muskometer.app` is registered in your developer account |
| Gatekeeper blocks app | Confirm the DMG was notarized + stapled; re-run `release.sh` and re-upload |
| `spctl` fails before notarize | Expected — stapling fixes it |

## Security notes

- Never commit `Config/Release.xcconfig`, `.p8` keys, or `.p12` files
- `dist/` and `build/` are gitignored
- Rotate API keys if exposed