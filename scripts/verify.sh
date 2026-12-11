#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "=== 1. Swift typecheck (xcodebuild) ==="
# Raw `swiftc -typecheck` cannot resolve SwiftPM deps (Sparkle). Use xcodebuild so
# package resolution and the app target compile together.
TYPECHECK_DERIVED="$ROOT/build/verify-typecheck-$$"
mkdir -p "$ROOT/build"
xcodebuild build \
  -scheme Muskometer \
  -configuration Debug \
  -derivedDataPath "$TYPECHECK_DERIVED" \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  -quiet
echo "PASS: typecheck"

echo ""
echo "=== 2. Unit tests (xcodebuild test) ==="
TEST_DERIVED="$ROOT/build/verify-derived-$$"
TEST_RESULTS="$ROOT/build/verify-results-$$.xcresult"
mkdir -p "$ROOT/build"
# Hosted UI tests own their windows and fixtures; do not start the normal app's
# menu bar, update coordinator, or login reconciliation in the test process.
xcodebuild test \
  -scheme Muskometer \
  -configuration Debug \
  -derivedDataPath "$TEST_DERIVED" \
  -resultBundlePath "$TEST_RESULTS" \
  -destination 'platform=macOS' \
  -parallel-testing-enabled NO \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) DEBUG MUSKOMETER_TEST_HOST' \
  -quiet || {
    verify_test_status=$?
    xcrun xcresulttool get test-results summary --path "$TEST_RESULTS" || true
    exit "$verify_test_status"
  }
echo "PASS: unit tests"

echo ""
echo "=== 3. Release build ==="
xcodebuild build \
  -scheme Muskometer \
  -configuration Release \
  -quiet
echo "PASS: release build"

echo ""
echo "=== 4. Entitlements on built app ==="
# Checks the Debug test product (Xcode-signed with entitlements). package-dmg.sh
# is a separate unsigned path (CODE_SIGNING_ALLOWED=NO) and does not embed
# sandbox entitlements — see SECURITY.md / docs/RELEASE.md.
APP=$(find "$TEST_DERIVED/Build/Products/Debug" -name "Muskometer.app" 2>/dev/null | head -1)
if [[ -z "$APP" ]]; then
  APP=$(find ~/Library/Developer/Xcode/DerivedData/Muskometer-*/Build/Products/Debug -name "Muskometer.app" 2>/dev/null | head -1)
fi
if [[ -z "$APP" ]]; then
  echo "FAIL: built app not found for entitlements check"
  exit 1
fi
ENTITLEMENTS=$(codesign -d --entitlements :- "$APP" 2>/dev/null || true)
if ! echo "$ENTITLEMENTS" | grep -q "app-sandbox"; then
  echo "FAIL: missing com.apple.security.app-sandbox entitlement"
  exit 1
fi
if ! echo "$ENTITLEMENTS" | grep -q "network.client"; then
  echo "FAIL: missing com.apple.security.network.client entitlement"
  exit 1
fi
if ! echo "$ENTITLEMENTS" | grep -q "group.org.muskometer.app"; then
  echo "FAIL: missing App Group group.org.muskometer.app entitlement"
  exit 1
fi
WIDGET=$(find "$APP/Contents/PlugIns" -name "MuskometerWidget.appex" 2>/dev/null | head -1)
if [[ -z "$WIDGET" ]]; then
  echo "FAIL: MuskometerWidget.appex not embedded in $APP"
  exit 1
fi
echo "PASS: app-sandbox + network.client + App Group + embedded widget on $APP"

echo ""
echo "=== 5. Live Yahoo API + paper gain math ==="
# Optional in CI: set MUSKOMETER_SKIP_LIVE_YAHOO=1 to avoid flaky external network calls.
# Local verify runs this step by default (fail on error).
if [[ "${MUSKOMETER_SKIP_LIVE_YAHOO:-0}" == "1" ]]; then
  echo "SKIP: live Yahoo API (MUSKOMETER_SKIP_LIVE_YAHOO=1)"
else
  python3 <<'PY'
import json, urllib.request, sys
from datetime import datetime
from zoneinfo import ZoneInfo

# Default share counts from bundled holdings (same Yahoo quote path for both).
SHARES = {"TSLA": 1_123_324_786, "SPCX": 5_116_475_230}
ET = ZoneInfo("America/New_York")

def current_session(now):
    # RTH-only product: regular session only; pre/post treated as closed.
    if now.weekday() >= 5:
        return "closed"
    minutes = now.hour * 60 + now.minute
    if 9 * 60 + 30 <= minutes < 16 * 60:
        return "regular"
    return "closed"

def current_price(meta, session):
    # Always regularMarketPrice (RTH-only); extended-hours fields are never selected.
    return meta.get("regularMarketPrice")

session = current_session(datetime.now(tz=ET))
total = 0.0
for sym, shares in SHARES.items():
    req = urllib.request.Request(
        f"https://query1.finance.yahoo.com/v8/finance/chart/{sym}?interval=1d&range=1d&includePrePost=true",
        headers={"User-Agent": "Mozilla/5.0"},
    )
    with urllib.request.urlopen(req, timeout=20) as r:
        meta = json.load(r)["chart"]["result"][0]["meta"]
    price = current_price(meta, session)
    prev = meta.get("chartPreviousClose") or meta.get("previousClose")
    if price is None or prev is None:
        print(f"FAIL: missing quote fields for {sym}")
        sys.exit(1)
    gain = shares * (price - prev)
    total += gain
    print(f"{sym}: ${gain/1e9:.1f}B paper gain ({session})")

print(f"Combined: ${total/1e9:.1f}B")
PY
  echo "PASS: live API"
fi

echo ""
echo "=== 6. Marketing HTML must not advertise removed surfaces ==="
# Spec §5 / Task 8: site + screenshot HTML mocks must not mention Post to X or
# comparison captions after the 0.1.5 popover refresh.
MARKETING_HTML=(
  "$ROOT/docs/index.html"
  "$ROOT/docs/screenshots"/render-*.html
)
MARKETING_FAIL=0
for f in "${MARKETING_HTML[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "FAIL: expected marketing file missing: $f"
    MARKETING_FAIL=1
    continue
  fi
  if grep -Eiq 'Post to X|comparison caption' "$f"; then
    echo "FAIL: forbidden marketing string in $f"
    grep -Ein 'Post to X|comparison caption' "$f" || true
    MARKETING_FAIL=1
  fi
done
if [[ "$MARKETING_FAIL" -ne 0 ]]; then
  exit 1
fi
echo "PASS: no Post to X / comparison caption in docs marketing HTML"

echo ""
echo "=== All automated checks passed ==="
