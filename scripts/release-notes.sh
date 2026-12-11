#!/usr/bin/env bash
# Write user-facing GitHub Release notes to stdout.
#
# Audience: first-time visitors on the Releases page — not maintainers.
# Do not mention Developer ID, notarization, Gatekeeper, unsigned builds,
# recut, SMAppService, notary profiles, or submission IDs.
#
# Usage:
#   ./scripts/release-notes.sh <version> [dmg-path] [zip-path]
#
# Reads the matching ## [version] section from CHANGELOG.md when present.
# Optional artifact paths append a short SHA-256 checksum block.

set -euo pipefail

VERSION="${1:?version required (e.g. 0.1.8)}"
DMG_PATH="${2:-}"
ZIP_PATH="${3:-}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHANGELOG="${ROOT}/CHANGELOG.md"

cat <<EOF
Muskometer is a macOS menu bar app for daily paper gains. Elon Musk (TSLA + SPCX) is the default; click the popover tagline to switch to Zuckerberg, Bezos, Page, Brin, Dell, Ballmer, Ellison, or Huang.

## Install

1. Download **Muskometer-${VERSION}.dmg**
2. Open the DMG
3. Drag **Muskometer** to **Applications**

EOF

if [[ -f "$CHANGELOG" ]]; then
  SECTION="$(awk -v ver="$VERSION" '
    $0 ~ "^## \\[" ver "\\]" { found=1; next }
    found && /^## \[/ { exit }
    found { print }
  ' "$CHANGELOG" | sed -e '1{/^$/d;}' -e '${/^$/d;}')"
  if [[ -n "$SECTION" ]]; then
    echo "## What’s new"
    echo ""
    printf '%s\n' "$SECTION"
    echo ""
  fi
fi

CHECKSUM_FILES=()
# Require a non-empty regular file (skip devices like /dev/null).
[[ -n "$DMG_PATH" && -f "$DMG_PATH" && -s "$DMG_PATH" ]] && CHECKSUM_FILES+=("$DMG_PATH")
[[ -n "$ZIP_PATH" && -f "$ZIP_PATH" && -s "$ZIP_PATH" ]] && CHECKSUM_FILES+=("$ZIP_PATH")

if [[ ${#CHECKSUM_FILES[@]} -gt 0 ]]; then
  echo "**Checksums (SHA-256)**"
  echo '```'
  shasum -a 256 "${CHECKSUM_FILES[@]}" | while read -r hash path; do
    echo "${hash}  $(basename "$path")"
  done
  echo '```'
fi
