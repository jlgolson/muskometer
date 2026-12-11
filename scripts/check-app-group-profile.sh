#!/usr/bin/env bash
# Verify a built Muskometer.app embeds App Groups on its provisioning profiles
# (codesign entitlements alone are not enough — see docs/DEVELOPING.md).
set -euo pipefail

APP="${1:-}"
if [[ -z "$APP" || ! -d "$APP" ]]; then
  echo "usage: $0 /path/to/Muskometer.app" >&2
  exit 2
fi

WIDGET="$APP/Contents/PlugIns/MuskometerWidget.appex"
GROUP="group.org.muskometer.app"
fail=0

check_binary_entitlements() {
  local path="$1" label="$2"
  local ents
  ents="$(codesign -d --entitlements :- "$path" 2>/dev/null || true)"
  if ! echo "$ents" | grep -q "$GROUP"; then
    echo "FAIL: $label codesign entitlements missing $GROUP"
    fail=1
  else
    echo "OK: $label codesign lists $GROUP"
  fi
}

check_profile() {
  local profile="$1" label="$2"
  if [[ ! -f "$profile" ]]; then
    echo "WARN: $label has no embedded.provisionprofile (unsigned / ad-hoc?)"
    return 0
  fi
  local name ents app_id
  name="$(security cms -D -i "$profile" 2>/dev/null | plutil -extract Name raw -o - - 2>/dev/null || echo "?")"
  ents="$(security cms -D -i "$profile" 2>/dev/null | plutil -extract Entitlements xml1 -o - - 2>/dev/null || true)"
  app_id="$(echo "$ents" | plutil -extract com.apple.application-identifier raw -o - - 2>/dev/null || echo "?")"
  echo "Profile ($label): $name"
  echo "  application-identifier: $app_id"
  if [[ "$app_id" == *.*\** || "$app_id" == *"*" ]]; then
    echo "FAIL: $label profile is wildcard ($app_id) — App Groups need an explicit App ID"
    fail=1
  fi
  if ! echo "$ents" | grep -q "application-groups"; then
    echo "FAIL: $label profile Entitlements lack com.apple.security.application-groups"
    fail=1
  elif ! echo "$ents" | grep -q "$GROUP"; then
    echo "FAIL: $label profile App Groups do not include $GROUP"
    fail=1
  else
    echo "OK: $label profile authorizes $GROUP"
  fi
}

check_binary_entitlements "$APP" "app"
check_profile "$APP/Contents/embedded.provisionprofile" "app"

if [[ -d "$WIDGET" ]]; then
  check_binary_entitlements "$WIDGET" "widget"
  check_profile "$WIDGET/Contents/embedded.provisionprofile" "widget"
else
  echo "FAIL: MuskometerWidget.appex not embedded"
  fail=1
fi

CONTAINER="${HOME}/Library/Group Containers/${GROUP}"
if [[ -f "$CONTAINER/widget-catalog.json" ]]; then
  bytes="$(wc -c < "$CONTAINER/widget-catalog.json" | tr -d ' ')"
  echo "OK: group container catalog present (${bytes} bytes)"
elif [[ -d "$CONTAINER" ]]; then
  echo "WARN: group container exists but widget-catalog.json missing — launch the signed app once after a good profile"
else
  echo "WARN: group container not created yet"
fi

exit "$fail"
