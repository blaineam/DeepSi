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
#   - generated code (*/DerivedSources/*, *GeneratedAssetSymbols*)
#   - previews: no standalone preview files exist; #Preview blocks inside
#     retained logic files still count against coverage (acceptable noise)
#
# Skips cleanly (exit 0) when no iOS simulator runtime is available, so an
# archive-only Xcode Cloud workflow stays green.
#
# Env:
#   MIN_COVERAGE   gate threshold, integer percent (default: ratchet below)

set -euo pipefail

# ── The ratchet. Only raise, never lower. ──
# Measured 34.75% app-logic on 2026-06-11 (after the VideoWriter end-to-end
# tests landed: 2% → 38% on that file). MIN = floor of the measurement.
MIN_COVERAGE="${MIN_COVERAGE:-34}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="/tmp/deepsi-coverage-dd"
XCRESULT="/tmp/deepsi-coverage-$$.xcresult"

echo "=== Deepsi app-logic coverage gate (min ${MIN_COVERAGE}%) ==="

SIM_NAME="$(xcrun simctl list devices available 2>/dev/null \
    | grep -E '^\s+iPhone' | head -1 | sed -E 's/^ +//; s/ \([0-9A-F-]+\).*//')"
if [ -z "$SIM_NAME" ]; then
    echo "  no iOS simulator available → skipping coverage gate (exit 0)."
    exit 0
fi
echo "  simulator: $SIM_NAME"

rm -rf "$XCRESULT"
cd "$ROOT"
LOG="/tmp/deepsi-coverage-$$.log"
if ! xcodebuild test \
        -project Deepsi.xcodeproj \
        -scheme Deepsi \
        -only-testing:DeepsiTests \
        -destination "platform=iOS Simulator,name=$SIM_NAME" \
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
    "*/Deepsi/ContentView.swift",
    "*/Deepsi/DepthView.swift",
    "*/Deepsi/DeepsiApp.swift",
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
