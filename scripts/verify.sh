#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "=== 1. Swift typecheck (xcodebuild) ==="
# Raw `swiftc -typecheck` cannot resolve SwiftPM deps (Sparkle). Use xcodebuild so
# package resolution and the app target compile together.
mkdir -p "$ROOT/build"
# Isolate each run and discard only the intermediates we just created.
WORK_DIR=$(mktemp -d "$ROOT/build/verify.XXXXXXXX")
trap 'rm -rf "$WORK_DIR"' EXIT
TYPECHECK_DERIVED="$WORK_DIR/typecheck"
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
TEST_DERIVED="$WORK_DIR/tests"
TEST_RESULTS="$WORK_DIR.xcresult"
# Hosted UI tests own their windows and fixtures; do not start the normal app's
# menu bar, update coordinator, or login reconciliation in the test process.
# Give XCTest a separate sandbox and process identity so that a running
# menu bar app and its preferences are never reused by the test host.
cat > "$WORK_DIR/TestHost.xcconfig" <<'EOF'
VERIFY_ID_Muskometer = org.muskometer.verify
VERIFY_ID_MuskometerWidget = org.muskometer.verify.widget
VERIFY_ID_MuskometerTests = org.muskometer.verify.tests
PRODUCT_BUNDLE_IDENTIFIER = $(VERIFY_ID_$(TARGET_NAME))
// An isolated test host must not join the live application group.
VERIFY_ENTITLEMENTS_Muskometer = Muskometer/Muskometer.Release.entitlements
VERIFY_ENTITLEMENTS_MuskometerWidget = MuskometerWidget/MuskometerWidget.Release.entitlements
CODE_SIGN_ENTITLEMENTS = $(VERIFY_ENTITLEMENTS_$(TARGET_NAME))
EOF
xcodebuild test \
  -xcconfig "$WORK_DIR/TestHost.xcconfig" \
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
    echo "Test results retained at $TEST_RESULTS"
    exit "$verify_test_status"
  }
xcrun xcresulttool get test-results summary --path "$TEST_RESULTS" | tee "$WORK_DIR/summary.json"
python3 - "$WORK_DIR/summary.json" "$TEST_RESULTS" <<'PY'
import json, sys

with open(sys.argv[1]) as f:
    summary = json.load(f)
if summary.get("passedTests", 0) <= 0 or summary.get("failedTests") != 0:
    sys.exit(f"FAIL: expected passing tests and no failures. Test results retained at {sys.argv[2]}")
PY
rm -rf "$TEST_RESULTS"
echo "PASS: unit tests"

echo ""
echo "=== 3. Release build ==="
xcodebuild build \
  -scheme Muskometer \
  -configuration Release \
  -derivedDataPath "$TYPECHECK_DERIVED" \
  -quiet
echo "PASS: release build"

echo ""
echo "=== 4. Entitlements on built app ==="
# Check the actual Release artifacts. An isolated host cannot attest to their signatures.
APP="$TYPECHECK_DERIVED/Build/Products/Release/Muskometer.app"
WIDGET="$APP/Contents/PlugIns/MuskometerWidget.appex"
for product in "$APP" "$WIDGET"; do
  codesign -d --entitlements - --xml "$product" > "$WORK_DIR/entitlements.plist"
  for key in com.apple.security.app-sandbox com.apple.security.network.client; do
    if [[ "$(/usr/libexec/PlistBuddy -c "Print :$key" "$WORK_DIR/entitlements.plist")" != true ]]; then
      echo "FAIL: missing $key on $product"
      exit 1
    fi
  done
done
# Debug App Groups require a team profile. Follow each target's Debug declaration.
plutil -convert json -o "$WORK_DIR/project.json" Muskometer.xcodeproj/project.pbxproj
python3 - "$WORK_DIR/project.json" <<'PY'
import json, plistlib, sys

with open(sys.argv[1]) as f:
    objects = json.load(f)["objects"]
targets = {obj["name"]: obj for obj in objects.values() if obj["isa"] == "PBXNativeTarget"}
for name in ("Muskometer", "MuskometerWidget"):
    configs = objects[targets[name]["buildConfigurationList"]]["buildConfigurations"]
    debug = next(objects[key] for key in configs if objects[key]["name"] == "Debug")
    with open(debug["buildSettings"]["CODE_SIGN_ENTITLEMENTS"], "rb") as f:
        groups = plistlib.load(f).get("com.apple.security.application-groups")
    if not isinstance(groups, list) or "group.org.muskometer.app" not in groups:
        sys.exit(f"FAIL: missing App Group declaration on {name}")
PY
echo "PASS: Release app and embedded widget sandbox + network, Debug App Group declarations"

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
SHARES = {"TSLA": 699_580_882, "SPCX": 5_116_475_230}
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
    options = 350_000_000 if sym == "SPCX" else 0
    gain = (shares - options) * (price - prev) + options * (max(price - 8.3998, 0) - max(prev - 8.3998, 0))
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
