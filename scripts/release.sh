#!/usr/bin/env bash
# Build a signed, notarized Muskometer release (DMG + zip + Sparkle appcast).
#
# Required for signing:
#   APPLE_TEAM_ID          10-character Apple Developer Team ID
#                          (auto-detected from Developer ID cert when unset)
#
# Optional:
#   CODESIGN_IDENTITY      Default: "Developer ID Application"
#   NOTARY_PROFILE         Keychain profile for xcrun notarytool (recommended)
#   APPLE_API_KEY_ID       App Store Connect API key ID (alternative notarization)
#   APPLE_API_KEY_ISSUER_ID
#   APPLE_API_KEY_PATH     Path to AuthKey_*.p8 file
#   APPLE_ID               Apple ID email (legacy notarization)
#   APPLE_APP_SPECIFIC_PASSWORD
#   NOTARIZE=0             Force-skip notarization even if credentials are set
#   SKIP_NOTARIZE=1        Alias for NOTARIZE=0
#   SKIP_APPCAST=1         Skip Sparkle appcast generation
#   SPARKLE_GENERATE_APPCAST  Path to Sparkle generate_appcast (auto-detected)
#   SPARKLE_PRIVATE_KEY_FILE  Optional EdDSA private key file for generate_appcast
#   DOWNLOAD_BASE_URL      Base URL for Sparkle enclosure URLs
#                          Default: https://github.com/jlgolson/muskometer/releases/download/v<version>
#
# Usage:
#   ./scripts/release.sh              # archive, export, package, notarize, appcast
#   ./scripts/release.sh --preflight  # check Team ID + cert + notary creds only
#
# See docs/RELEASE.md and the Project note docs/notarization-sparkle.md.
# Never pass secrets on the command line; use env vars or Config/Release.xcconfig
# (gitignored). Do not commit .p8 / .p12 / private EdDSA keys into the repo.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="Muskometer"
SCHEME="Muskometer"
DIST_DIR="$ROOT/dist"
BUILD_DIR="$ROOT/build"
DERIVED_DATA="$BUILD_DIR/DerivedData"
ARCHIVE_PATH="$BUILD_DIR/${APP_NAME}.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
EXPORT_PLIST="$BUILD_DIR/ExportOptions.plist"
APPCAST_STAGING="$BUILD_DIR/sparkle-appcast"

PREFLIGHT=0
for arg in "$@"; do
  case "$arg" in
    --preflight|-n|--dry-run)
      PREFLIGHT=1
      ;;
    -h|--help)
      sed -n '2,32p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg (try --preflight or --help)" >&2
      exit 2
      ;;
  esac
done

# Prefer a full identity string (matches Keychain / codesign). Short name also works
# once we resolve it below.
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
APPLE_TEAM_ID="${APPLE_TEAM_ID:-${DEVELOPMENT_TEAM:-}}"

resolve_developer_id_identity() {
  local wanted="${1:-Developer ID Application}"
  # If caller already passed a full identity, keep it.
  if [[ "$wanted" == Developer\ ID\ Application:* ]]; then
    echo "$wanted"
    return 0
  fi
  security find-identity -v -p codesigning 2>/dev/null \
    | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' \
    | head -1
}

if [[ -z "$CODESIGN_IDENTITY" ]]; then
  CODESIGN_IDENTITY="$(resolve_developer_id_identity || true)"
fi
if [[ -z "$CODESIGN_IDENTITY" ]]; then
  CODESIGN_IDENTITY="Developer ID Application"
fi

# Load team ID / notary profile from local xcconfig if env not set.
if [[ -f Config/Release.xcconfig ]]; then
  if [[ -z "$APPLE_TEAM_ID" ]]; then
    APPLE_TEAM_ID="$(grep -E '^DEVELOPMENT_TEAM\s*=' Config/Release.xcconfig | head -1 | sed 's/.*=\s*//' | tr -d '[:space:]')" || true
  fi
  if [[ -z "${NOTARY_PROFILE:-}" ]]; then
    NOTARY_PROFILE="$(grep -E '^NOTARY_PROFILE\s*=' Config/Release.xcconfig | head -1 | sed 's/.*=\s*//' | tr -d '[:space:]')" || true
    [[ -n "${NOTARY_PROFILE:-}" ]] && export NOTARY_PROFILE
  fi
fi

# Reuse an existing notarytool Keychain profile when NOTARY_PROFILE is unset.
# Prefer Muskometer’s own profile name; keep legacy profile names as silent
# fallbacks so a one-off release can still notarize without recreating API keys.
detect_notary_profile() {
  local p
  for p in ${NOTARY_PROFILE_CANDIDATES:-muskometer-notary APDesk}; do
    if xcrun notarytool history --keychain-profile "$p" >/dev/null 2>&1; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

if [[ -z "${NOTARY_PROFILE:-}" ]]; then
  DETECTED_PROFILE="$(detect_notary_profile || true)"
  if [[ -n "${DETECTED_PROFILE:-}" ]]; then
    export NOTARY_PROFILE="$DETECTED_PROFILE"
    echo "NOTE: Using existing notarytool profile: $NOTARY_PROFILE"
  fi
fi

# Auto-detect Team ID from an installed Developer ID Application certificate.
# Subject may be slash-separated (/OU=…) or comma-separated (OU=…,).
detect_team_id_from_cert() {
  local subject
  subject="$(security find-certificate -c "Developer ID Application" -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null || true)"
  [[ -z "$subject" ]] && return 1
  if [[ "$subject" == *"/OU="* ]]; then
    printf '%s\n' "$subject" | tr '/' '\n' | sed -n 's/^OU=//p' | head -1
  else
    # e.g. subject=UID=…, CN=…, OU=Y3CW6K792Q, O=…
    printf '%s\n' "$subject" | sed -n 's/.*[[:space:],]OU=\([^,/=]*\).*/\1/p' | head -1
  fi
}

if [[ -z "$APPLE_TEAM_ID" || "$APPLE_TEAM_ID" == "YOUR_TEAM_ID_HERE" ]]; then
  DETECTED_TEAM="$(detect_team_id_from_cert || true)"
  if [[ -n "${DETECTED_TEAM:-}" ]]; then
    APPLE_TEAM_ID="$DETECTED_TEAM"
    echo "NOTE: Using Team ID from Developer ID certificate: $APPLE_TEAM_ID"
  fi
fi

if [[ -z "$APPLE_TEAM_ID" || "$APPLE_TEAM_ID" == "YOUR_TEAM_ID_HERE" ]]; then
  cat >&2 <<'EOF'
ERROR: APPLE_TEAM_ID is not set and could not be read from a Developer ID certificate.

Set your 10-character Team ID before running a release build:
  export APPLE_TEAM_ID=XXXXXXXXXX

Or copy Config/Release.xcconfig.example to Config/Release.xcconfig and fill in DEVELOPMENT_TEAM.

Find your Team ID: https://developer.apple.com/account → Membership details
EOF
  exit 1
fi

has_developer_id_cert() {
  security find-identity -v -p codesigning 2>/dev/null | grep -q "Developer ID Application"
}

notarization_status() {
  if [[ "${NOTARIZE:-1}" == "0" || "${SKIP_NOTARIZE:-0}" == "1" ]]; then
    echo "skipped (NOTARIZE=0)"
    return 1
  fi
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "ready (NOTARY_PROFILE=$NOTARY_PROFILE)"
    return 0
  fi
  if [[ -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_KEY_ISSUER_ID:-}" && -n "${APPLE_API_KEY_PATH:-}" ]]; then
    if [[ ! -f "$APPLE_API_KEY_PATH" ]]; then
      echo "missing (APPLE_API_KEY_PATH not found: $APPLE_API_KEY_PATH)"
      return 1
    fi
    echo "ready (API key env vars)"
    return 0
  fi
  if [[ -n "${APPLE_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
    echo "ready (Apple ID + app-specific password)"
    return 0
  fi
  echo "missing (set NOTARY_PROFILE or API key env vars)"
  return 1
}

find_sparkle_tool() {
  local name="$1"
  local override_var="$2"
  local override_path="${!override_var:-}"
  if [[ -n "$override_path" && -x "$override_path" ]]; then
    echo "$override_path"
    return 0
  fi
  if command -v "$name" >/dev/null 2>&1; then
    command -v "$name"
    return 0
  fi
  local candidate
  for candidate in \
    "$ROOT/tools/Sparkle/bin/$name" \
    /tmp/sparkle-tools/bin/"$name" \
    /opt/homebrew/Caskroom/sparkle/*/bin/"$name"
  do
    if [[ -x "$candidate" ]]; then
      echo "$candidate"
      return 0
    fi
  done
  return 1
}

find_generate_appcast() {
  find_sparkle_tool generate_appcast SPARKLE_GENERATE_APPCAST
}

find_generate_keys() {
  find_sparkle_tool generate_keys SPARKLE_GENERATE_KEYS
}

MODE_LABEL="build"
if [[ "$PREFLIGHT" == "1" ]]; then
  MODE_LABEL="preflight"
fi

echo "=== Muskometer release ${MODE_LABEL} ==="
echo "Team ID: $APPLE_TEAM_ID"
echo "Sign identity: $CODESIGN_IDENTITY"

if has_developer_id_cert; then
  echo "Developer ID cert: found"
else
  cat >&2 <<'EOF'
ERROR: No "Developer ID Application" certificate found in the login keychain.
Create one at https://developer.apple.com/account/resources/certificates/list
(Developer ID Application → download → double-click to install).
Verify with:
  security find-identity -v -p codesigning | grep "Developer ID Application"
EOF
  exit 1
fi

set +e
NOTARY_MSG="$(notarization_status)"
NOTARY_OK=$?
set -e
echo "Notarization: $NOTARY_MSG"

set +e
GENERATE_APPCAST_BIN="$(find_generate_appcast)"
APPCAST_TOOL_OK=$?
set -e
if [[ $APPCAST_TOOL_OK -eq 0 ]]; then
  echo "Sparkle generate_appcast: $GENERATE_APPCAST_BIN"
else
  echo "Sparkle generate_appcast: missing (release will still package; appcast step skipped)"
fi

if [[ "$PREFLIGHT" == "1" ]]; then
  echo ""
  if [[ $NOTARY_OK -ne 0 && "${NOTARIZE:-1}" != "0" && "${SKIP_NOTARIZE:-0}" != "1" ]]; then
    echo "Preflight OK for signing; notarization credentials not set (release will package but Gatekeeper may still warn until you notarize)."
    echo "Smallest next step: create an App Store Connect API key, then:"
    echo "  xcrun notarytool store-credentials \"muskometer-notary\" \\"
    echo "    --key-id \"KEY_ID\" --issuer \"ISSUER_UUID\" --key \"/path/to/AuthKey_….p8\""
    echo "  export NOTARY_PROFILE=muskometer-notary"
  else
    echo "Preflight OK — ready to run ./scripts/release.sh"
  fi
  exit 0
fi

echo ""

rm -rf "$DERIVED_DATA" "$ARCHIVE_PATH" "$EXPORT_DIR"
mkdir -p "$DIST_DIR"

# Manual + Developer ID Application avoids the Automatic/Developer-ID conflict
# ("automatically signed for development, but a conflicting code signing identity
# Developer ID Application has been manually specified").
XCODE_ARGS=(
  -scheme "$SCHEME"
  -configuration Release
  -derivedDataPath "$DERIVED_DATA"
  -destination "platform=macOS,arch=arm64,name=My Mac"
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID"
  CODE_SIGN_IDENTITY="$CODESIGN_IDENTITY"
  CODE_SIGN_STYLE=Manual
)

if [[ -f Config/Release.xcconfig ]]; then
  XCODE_ARGS+=(-xcconfig Config/Release.xcconfig)
fi

echo "=== 1. Archive (Release) ==="
xcodebuild archive \
  "${XCODE_ARGS[@]}" \
  -archivePath "$ARCHIVE_PATH" \
  | xcpretty 2>/dev/null || xcodebuild archive \
  "${XCODE_ARGS[@]}" \
  -archivePath "$ARCHIVE_PATH"

echo ""
echo "=== 2. Export Developer ID app ==="
cat >"$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>developer-id</string>
  <key>teamID</key>
  <string>${APPLE_TEAM_ID}</string>
  <key>signingStyle</key>
  <string>manual</string>
  <key>signingCertificate</key>
  <string>Developer ID Application</string>
</dict>
</plist>
PLIST

xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  | xcpretty 2>/dev/null || xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_PLIST"

APP="$EXPORT_DIR/${APP_NAME}.app"
if [[ ! -d "$APP" ]]; then
  echo "ERROR: exported app not found at $APP" >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo "unknown")"
BUILD_NUM="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist" 2>/dev/null || echo "unknown")"
DMG_NAME="${APP_NAME}-${VERSION}.dmg"
ZIP_NAME="${APP_NAME}-${VERSION}.zip"

echo ""
echo "=== 3. Verify code signature ==="
codesign --verify --deep --strict --verbose=2 "$APP"
spctl -a -t exec -vv "$APP" 2>&1 || echo "NOTE: spctl will pass after notarization and stapling."

echo ""
echo "=== 4. Create distribution artifacts ==="
DMG_STAGING="$BUILD_DIR/dmg-staging"
rm -rf "$DMG_STAGING"
mkdir -p "$DMG_STAGING"
ditto "$APP" "$DMG_STAGING/${APP_NAME}.app"
ln -sf /Applications "$DMG_STAGING/Applications"

DMG_PATH="$DIST_DIR/$DMG_NAME"
rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_STAGING" \
  -ov \
  -format UDZO \
  "$DMG_PATH" \
  >/dev/null

ZIP_PATH="$DIST_DIR/$ZIP_NAME"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP" "$ZIP_PATH"

echo "Created: $DMG_PATH"
echo "Created: $ZIP_PATH"

notarize_artifact() {
  local artifact="$1"
  echo ""
  echo "=== 5. Notarize $(basename "$artifact") ==="

  local submit_args=(submit "$artifact" --wait)

  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    submit_args+=(--keychain-profile "$NOTARY_PROFILE")
  elif [[ -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_KEY_ISSUER_ID:-}" && -n "${APPLE_API_KEY_PATH:-}" ]]; then
    submit_args+=(--key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_KEY_ISSUER_ID" --key "$APPLE_API_KEY_PATH")
  elif [[ -n "${APPLE_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
    submit_args+=(--apple-id "$APPLE_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD" --team-id "$APPLE_TEAM_ID")
  else
    echo "SKIP: no notarization credentials (set NOTARY_PROFILE or API key env vars)."
    return 0
  fi

  xcrun notarytool "${submit_args[@]}"
  xcrun stapler staple "$artifact"
  echo "Stapled notarization ticket to $(basename "$artifact")"
}

if [[ "${NOTARIZE:-1}" != "0" && "${SKIP_NOTARIZE:-0}" != "1" ]]; then
  if [[ -n "${NOTARY_PROFILE:-}" \
    || ( -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_KEY_ISSUER_ID:-}" && -n "${APPLE_API_KEY_PATH:-}" ) \
    || ( -n "${APPLE_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ) ]]; then
    notarize_artifact "$DMG_PATH"
    # Re-staple app and refresh zip so offline Gatekeeper checks work on the zip too.
    xcrun stapler staple "$APP"
    rm -f "$ZIP_PATH"
    ditto -c -k --keepParent "$APP" "$ZIP_PATH"
  else
    echo ""
    echo "=== 5. Notarization skipped ==="
    echo "No NOTARY_PROFILE or Apple API credentials in environment."
    echo "Users may need to right-click → Open on first launch until you notarize."
  fi
else
  echo ""
  echo "=== 5. Notarization skipped (NOTARIZE=0) ==="
fi

generate_sparkle_appcast() {
  echo ""
  echo "=== 6. Sparkle appcast ==="

  if [[ "${SKIP_APPCAST:-0}" == "1" ]]; then
    echo "SKIP: SKIP_APPCAST=1"
    return 0
  fi

  set +e
  local tool
  tool="$(find_generate_appcast)"
  local tool_ok=$?
  set -e
  if [[ $tool_ok -ne 0 ]]; then
    echo "SKIP: generate_appcast not found."
    echo "Download Sparkle 2.x release tools and set SPARKLE_GENERATE_APPCAST, or:"
    echo "  mkdir -p tools/Sparkle && curl -L <Sparkle-*.tar.xz> | tar -xJ -C tools/Sparkle --strip-components=0"
    return 0
  fi

  rm -rf "$APPCAST_STAGING"
  mkdir -p "$APPCAST_STAGING"
  # generate_appcast expects archives in a directory; use the notarized zip.
  cp "$ZIP_PATH" "$APPCAST_STAGING/$ZIP_NAME"

  local download_base="${DOWNLOAD_BASE_URL:-https://github.com/jlgolson/muskometer/releases/download/v${VERSION}}"
  local appcast_args=(
    --download-url-prefix "${download_base}/"
  )

  # Prefer an explicit key file. Keychain-only generate_appcast often omits
  # sparkle:edSignature in non-interactive sessions; export to a temp file instead.
  local key_file="${SPARKLE_PRIVATE_KEY_FILE:-}"
  local temp_key=""
  if [[ -n "$key_file" ]]; then
    if [[ ! -f "$key_file" ]]; then
      echo "ERROR: SPARKLE_PRIVATE_KEY_FILE not found: $key_file" >&2
      return 1
    fi
  else
    set +e
    local keys_tool
    keys_tool="$(find_generate_keys)"
    local keys_ok=$?
    set -e
    if [[ $keys_ok -eq 0 ]]; then
      temp_key="$(mktemp -t muskometer-sparkle-ed.XXXXXX)"
      if "$keys_tool" --account "${SPARKLE_KEYCHAIN_ACCOUNT:-ed25519}" -x "$temp_key" >/dev/null; then
        key_file="$temp_key"
        echo "Exported Sparkle EdDSA private key from keychain for appcast signing."
      else
        rm -f "$temp_key"
        temp_key=""
        echo "WARNING: could not export EdDSA key; generate_appcast will try keychain directly."
      fi
    fi
  fi

  if [[ -n "$key_file" ]]; then
    appcast_args+=(--ed-key-file "$key_file")
  else
    appcast_args+=(--account "${SPARKLE_KEYCHAIN_ACCOUNT:-ed25519}")
  fi

  # Write appcast into the staging dir (in-place), then copy to dist/.
  "$tool" "${appcast_args[@]}" "$APPCAST_STAGING"
  if [[ -n "$temp_key" ]]; then
    rm -f "$temp_key"
  fi

  if [[ ! -f "$APPCAST_STAGING/appcast.xml" ]]; then
    echo "ERROR: generate_appcast did not write appcast.xml" >&2
    return 1
  fi
  if ! grep -q 'sparkle:edSignature=' "$APPCAST_STAGING/appcast.xml"; then
    echo "ERROR: appcast is missing sparkle:edSignature (updates will fail verification)." >&2
    echo "Export the EdDSA key and retry: generate_keys -x ~/muskometer-sparkle.pem" >&2
    echo "Then: export SPARKLE_PRIVATE_KEY_FILE=~/muskometer-sparkle.pem" >&2
    return 1
  fi

  cp "$APPCAST_STAGING/appcast.xml" "$DIST_DIR/appcast.xml"
  echo "Created: $DIST_DIR/appcast.xml"
  echo "Publish feed: copy dist/appcast.xml → docs/appcast.xml and push to main"
  echo "  (GitHub Pages serves https://muskometer.org/appcast.xml)."
  echo "Also attach $ZIP_NAME (and $DMG_NAME) to the GitHub Release for tag v${VERSION}."
}

generate_sparkle_appcast

NOTES_PATH="$DIST_DIR/release-notes.md"
"$ROOT/scripts/release-notes.sh" "$VERSION" "$DMG_PATH" "$ZIP_PATH" > "$NOTES_PATH"

echo ""
echo "=== Release complete ==="
echo "Version: $VERSION ($BUILD_NUM)"
echo "Artifacts:"
echo "  $DMG_PATH"
echo "  $ZIP_PATH"
echo "  $NOTES_PATH"
if [[ -f "$DIST_DIR/appcast.xml" ]]; then
  echo "  $DIST_DIR/appcast.xml"
fi
echo ""
echo "Next steps — GitHub Release (user-facing notes from dist/release-notes.md):"
echo "  git tag v${VERSION} && git push origin v${VERSION}"
echo "  gh release create v${VERSION} \\"
echo "    dist/${DMG_NAME} \\"
echo "    dist/${ZIP_NAME} \\"
echo "    --title \"Muskometer ${VERSION}\" \\"
echo "    --notes-file dist/release-notes.md"
echo "  Or edit in place: gh release edit v${VERSION} --notes-file dist/release-notes.md"
echo "  Or open: https://github.com/jlgolson/muskometer/releases/new?tag=v${VERSION}"
echo ""
echo "Sparkle: after uploading the zip to the release, commit docs/appcast.xml from dist/appcast.xml."
echo "Note: CI on v* tags still runs package-dmg.sh by default; upload signed artifacts when replacing that flow."
