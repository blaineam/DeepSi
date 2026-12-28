#!/usr/bin/env bash
#
# Deepsi app-logic coverage gate (ratchet).
#
# Runs the hermetic unit suite (DeepsiTests — no UI tests) with code coverage
# enabled, computes APP-LOGIC line coverage, and FAILS (exit 1) if it drops
# below MIN_COVERAGE. Raise MIN_COVERAGE as coverage grows; never lower it.
#
# APP-LOGIC coverage = covered/executable lines over the app target,
# deduplicated per source file, MINUS the explicit exclusions below.
# Exclusions are explicit by design — never silent:
#   - test bundles (DeepsiTests.xctest, DeepsiUITests.xctest)
#   - SwiftUI view bodies (ContentView.swift, DepthView.swift,
#     DeepsiApp.swift): their coverage comes incidentally from the test HOST
#     app launching and rendering, which is nondeterministic run-to-run —
#     unusable under a ratchet, and view bodies aren't unit-testable logic
#   - the DEBUG-only UI-test harness (Deepsi/Utilities/UITestMode.swift):
#     test infrastructure that never ships, mostly SwiftUI probe views; the
#     UI suites exercise it end to end (its parsing and fakes also have unit
#     tests in UITestModeTests, they just aren't gated here)
#   - the other screens that are only SwiftUI views (LooksView.swift,
#     LookMixer.swift, ProSheet.swift, GalleryView.swift, CaptureBrowser.swift):
#     the UI suites drive them, and their rules live in files that are gated
#   - shared Suite code that is tested where it lives, in _shared:
#     Packages/MillerSuite and its copy Utilities/SuiteOffer.swift
#   - generated code (*/DerivedSources/*, *GeneratedAssetSymbols*)
#   - previews: no standalone preview files exist; #Preview blocks inside
#     retained logic files still count against coverage (acceptable noise)
#
# Skips cleanly (exit 0) when no iOS simulator runtime is available, so an
# archive-only Xcode Cloud workflow stays green.
#
# UNSIGNED is deliberate here and, unlike Embr/Mi Speaks, safe: DeepSi touches
# no keychain, no App Group and no other entitlement-gated surface, so there is
# nothing an unsigned test host can silently no-op. (Embr's and Mi Speaks's
# copies of this script DO sign — running those unsigned makes entitlement-
# backed tests fail for reasons unrelated to the code.)
#
# Env:
#   MIN_COVERAGE   gate threshold, integer percent (default: ratchet below)

set -euo pipefail

# On the owner's Mac the simulator gate runs in the silent Tart guest, never on the host:
# gate-in-guest (~/.local/bin) syncs this repo to the guest and re-runs this very script there.
# GATE_LOCAL=1 forces a local run; CI / machines without the helper run locally as before.
if [[ -z "${GATE_IN_GUEST:-}" && -z "${GATE_LOCAL:-}" && -x "$HOME/.local/bin/gate-in-guest" ]]; then
  exec "$HOME/.local/bin/gate-in-guest" "$0" "$@"
fi

# ── The ratchet. Only raise, never lower. ──
# Measured 34.75% app-logic on 2026-06-11 (after the VideoWriter end-to-end
# tests landed: 2% → 38% on that file). Measured 81.81% on 2026-10-05 after
# the capture state machine / depth pipeline / PhotoManager / audio mux /
# capture library tests landed (from 45.20%). MIN = floor of the measurement.
MIN_COVERAGE="${MIN_COVERAGE:-81}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="/tmp/deepsi-coverage-dd"
XCRESULT="/tmp/deepsi-coverage-$$.xcresult"

echo "=== Deepsi app-logic coverage gate (min ${MIN_COVERAGE}%) ==="

# ── Simulator selection ──────────────────────────────────────────────────────
# Resolve a CONCRETE device UDID instead of passing a bare `name=`. Machines
# routinely carry several iOS runtimes exposing identically-named devices (this
# one has 26.5 plus two distinct 27.0 builds, all with an "iPhone 17 Pro"), and
# an unpinned name makes the destination ambiguous: xcodebuild either hangs
# before the first test or dies with
#   "Mach error -308 - (ipc/mig) server died - Failed to install or launch the
#    test runner".
# A UDID is unambiguous by construction. Selection prefers the newest iOS
# runtime, then the device names below, with a stable UDID tiebreak so repeat
# runs land on the same simulator.
SIM_SELECT_PY='
import json, re, sys
PREFERRED = ["iPhone 17 Pro Max", "iPhone 17 Pro", "iPhone 17", "iPhone 17e"]
try:
    devices = json.load(sys.stdin).get("devices", {})
except Exception:
    sys.exit(0)
best = None
for runtime, devs in devices.items():
    m = re.search(r"SimRuntime\.iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devs:
        name = d.get("name", "")
        if not d.get("isAvailable") or not name.startswith("iPhone"):
            continue
        rank = PREFERRED.index(name) if name in PREFERRED else len(PREFERRED)
        key = (version, -rank, d["udid"])
        if best is None or key > best[0]:
            best = (key, d["udid"], "%s (iOS %d.%d)" % (name, version[0], version[1]))
if best:
    print("%s\t%s" % (best[1], best[2]))
'
SIM_LINE="$(xcrun simctl list devices available --json 2>/dev/null \
    | python3 -c "$SIM_SELECT_PY" 2>/dev/null || true)"
SIM_UDID="${SIM_LINE%%	*}"
SIM_LABEL="${SIM_LINE#*	}"
if [ -z "$SIM_UDID" ]; then
    echo "  no iOS simulator available → skipping coverage gate (exit 0)."
    exit 0
fi
echo "  simulator: $SIM_LABEL — $SIM_UDID"

rm -rf "$XCRESULT"
cd "$ROOT"
LOG="/tmp/deepsi-coverage-$$.log"
if ! xcodebuild test \
        -project Deepsi.xcodeproj \
        -scheme Deepsi \
        -only-testing:DeepsiTests \
        -destination "platform=iOS Simulator,id=$SIM_UDID" \
        -enableCodeCoverage YES \
        -parallel-testing-enabled NO \
        -derivedDataPath "$DD" \
        -resultBundlePath "$XCRESULT" \
        CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
        > "$LOG" 2>&1; then
    echo "  UNIT TESTS FAILED — log: $LOG"
    tail -30 "$LOG"
    exit 1
fi
echo "  unit suite passed."

xcrun xccov view --report --json "$XCRESULT" > "/tmp/deepsi-coverage-$$.json"

python3 - "$MIN_COVERAGE" "/tmp/deepsi-coverage-$$.json" << 'PYEOF'
import json, fnmatch, sys
min_cov = float(sys.argv[1])
d = json.load(open(sys.argv[2]))
EXCLUDE = [
    "*/DeepsiTests/*", "*/DeepsiUITests/*",
    # Sibling Tether package (TetherKit, with its own tests) only appears in the release layout
    "*/Tether/swift/*",
    "*/Deepsi/ContentView.swift",
    "*/Deepsi/DepthView.swift",
    "*/Deepsi/DeepsiApp.swift",
    "*/Deepsi/Utilities/UITestMode.swift",
    "*/Deepsi/Looks/LooksView.swift", "*/Deepsi/Looks/LookMixer.swift",
    "*/Deepsi/ProSheet.swift", "*/Deepsi/Gallery/GalleryView.swift", "*/Deepsi/Gallery/CaptureBrowser.swift",
    "*/Packages/MillerSuite/*", "*/Deepsi/Utilities/SuiteOffer.swift",
    "*/DerivedSources/*", "*GeneratedAssetSymbols*",
]
files = {}
for t in d["targets"]:
    if t["name"].endswith("Tests.xctest"):
        continue
    for f in t["files"]:
        p = f["path"]
        if any(fnmatch.fnmatch(p, pat) for pat in EXCLUDE):
            continue
        prev = files.get(p)
        if prev is None or f["coveredLines"] > prev["coveredLines"]:
            files[p] = f
cov = sum(f["coveredLines"] for f in files.values())
ex = sum(f["executableLines"] for f in files.values())
pct = 100.0 * cov / ex if ex else 0.0
print(f"  app-logic coverage: {pct:.2f}% ({cov}/{ex} lines, {len(files)} files)")
print(f"  raw total (no exclusions): {d['lineCoverage']*100:.2f}%")
if pct < min_cov:
    print(f"  FAIL: below MIN_COVERAGE={min_cov:.0f}%")
    worst = sorted(files.values(), key=lambda f: f["lineCoverage"])[:8]
    for f in worst:
        print(f"    {f['lineCoverage']*100:5.1f}%  {f['path'].rsplit('/',1)[-1]}")
    sys.exit(1)
print(f"  OK: >= MIN_COVERAGE={min_cov:.0f}%")
PYEOF

rm -rf "$XCRESULT" "/tmp/deepsi-coverage-$$.json" "$LOG"
echo "=== coverage gate passed ==="
