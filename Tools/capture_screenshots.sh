#!/usr/bin/env bash
#
# DeepSi App Store screenshots (iPhone + iPad) — simulator capture.
#
# DeepSi's live capture is device-only (LiDAR/TrueDepth), so these scenes use
# the app's gated ScreenshotMode flow (Deepsi/Utilities/ScreenshotMode.swift):
#
#   -DeepsiScreenshotMode 1 -DeepsiScreenshotScene <scene>
#   -DeepsiScreenshotFixtures <docs/screenshot-fixtures>
#
# AVCaptureSession is bypassed entirely; the REAL depth captures in
# docs/screenshot-fixtures (the user's own depth silhouette, provided
# knowingly) are decolorized back to a disparity proxy and re-colorized per
# scene theme through the SAME gradient + CIColorMap path the sensor stream
# uses. The gallery scene shows a mocked "DeepSi album" built from the same
# fixtures (no Photos access — TCC stays clean).
#
# Scenes (both devices):
#   01-live-blue   the wave capture, blue theme, capture UI visible
#   02-live-alt    the same capture in the orange theme (swipe-to-retheme)
#   03-gallery     the DeepSi album sheet (video + stills, mixed themes)
#
# Output: screenshots/<device-key>/NN-name.png at native simulator
# resolution. Framing + ASC upload happen in the shared
# update-screenshots.sh pipeline (.local-screenshots.conf +
# docs/appstore-screenshots/*.monkr drive it).
#
# Usage: ./Tools/capture_screenshots.sh

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/../../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blainemiller.Deepsi"
# iPadOS prints the FOREGROUND app's own name in the status bar — name it so
# the OCR leak guard only rejects OTHER apps' names (DeepSi iPad legs were
# false-positiving on their own name).
export CAP_APP_NAME="DeepSi"
SCHEME="Deepsi"
PROJECT="Deepsi.xcodeproj"
FIXTURES="$PROJECT_ROOT/docs/screenshot-fixtures"
SETTLE=5

[ -d "$FIXTURES" ] || { echo "fixtures missing: $FIXTURES" >&2; exit 1; }

DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9"
    "iPad Pro 13-inch (M5):ipad-13"
)

OUT_DIR="$PROJECT_ROOT/screenshots"

# Dedicated capture simulators ("DeepSi Shots <type>"): the shared default
# devices accumulate OTHER apps' queued permission dialogs, which SpringBoard
# happily replays over whatever app is frontmost — straight into a capture.
# A device only DeepSi runs on can't collect foreign dialogs.
resolve_shot_udid() {
    local dtype_name="$1" label="DeepSi Shots $1" udid dtype runtime
    udid=$(xcrun simctl list devices -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
for devs in data['devices'].values():
    for d in devs:
        if d['name'] == '$label' and d.get('isAvailable', True):
            print(d['udid']); sys.exit(0)
" || true)
    if [ -z "$udid" ]; then
        runtime="$(cap_pick_runtime)"
        dtype=$(xcrun simctl list devicetypes -j | python3 -c "
import json, sys
data = json.load(sys.stdin)
for dt in data['devicetypes']:
    if dt['name'] == '$dtype_name':
        print(dt['identifier']); sys.exit(0)
sys.exit('device type \"$dtype_name\" not found')
")
        udid=$(xcrun simctl create "$label" "$dtype" "$runtime")
    fi
    echo "$udid"
}

for entry in "${DEVICES[@]}"; do
    DEVICE_NAME="${entry%%:*}"
    OUTPUT_KEY="${entry##*:}"
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    rm -rf "$DEVICE_OUT"   # clear only this device's captures, not siblings

    echo ""
    echo "==> $DEVICE_NAME"
    UDID="$(resolve_shot_udid "$DEVICE_NAME")"
    echo "  UDID: $UDID (DeepSi Shots)"
    cap_boot "$UDID"
    cap_clean_statusbar "$UDID"
    # Brand look: dark appearance → the depth gradient runs black → theme.
    xcrun simctl ui "$UDID" appearance dark

    echo "  Building…"
    # Derived data in /tmp (never inside the repo working tree).
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" \
        "/tmp/deepsi-screenshots-dd-$OUTPUT_KEY"

    # Belt and braces: the app reads the fixtures via the launch-arg host
    # path, with a fallback copy inside its own container Documents.
    CONTAINER="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)"
    mkdir -p "$CONTAINER/Documents/screenshot-fixtures"
    cp "$FIXTURES"/frame-*.png "$CONTAINER/Documents/screenshot-fixtures/"

    launch_scene() {
        xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
        sleep 0.4
        # shellcheck disable=SC2206
        local extra=(${CAP_EXTRA_LAUNCH_ARGS:-})
        xcrun simctl launch "$UDID" "$BUNDLE_ID" \
            -DeepsiScreenshotMode 1 \
            -DeepsiScreenshotScene "$1" \
            -DeepsiScreenshotFixtures "$FIXTURES" ${extra[@]+"${extra[@]}"} >/dev/null
    }
    shot() { cap_screenshot "$UDID" "$DEVICE_OUT/$1.png" "${2:-$SETTLE}"; }

    # Fresh-boot warm-up: SpringBoard replays one-shot banners ("Ready for
    # Apple Intelligence", …) right after boot — let them appear and
    # auto-dismiss over a throwaway launch instead of a capture.
    echo "  Warm-up (post-boot banners)…"
    launch_scene live-blue
    sleep 15

    # 1. Live depth view, the wave, default blue theme, capture UI visible
    launch_scene live-blue; shot 01-live-blue

    # 2. Same capture, orange theme (the swipe-to-retheme story)
    launch_scene live-alt;  shot 02-live-alt

    # 3. The DeepSi album (sheet animation → longer settle)
    launch_scene gallery;   shot 03-gallery 8


    # Localized hero captures (CAP_LOCALES=big8) → <rawKey>/<locale>/
    if [ -n "$(cap_locales)" ]; then
        for LOCALE in $(cap_locales); do
            echo "  — locale $LOCALE"
            mkdir -p "$DEVICE_OUT/$LOCALE"
            export CAP_EXTRA_LAUNCH_ARGS="$(cap_locale_args "$LOCALE")"
            launch_scene live-blue; cap_screenshot "$UDID" "$DEVICE_OUT/$LOCALE/01-live-blue.png" "$SETTLE"
            launch_scene live-alt;  cap_screenshot "$UDID" "$DEVICE_OUT/$LOCALE/02-live-alt.png" "$SETTLE"
            launch_scene gallery;   cap_screenshot "$UDID" "$DEVICE_OUT/$LOCALE/03-gallery.png" 8
            unset CAP_EXTRA_LAUNCH_ARGS
        done
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
    # Dedicated capture device: park it again so it doesn't sit booted.
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
done

echo ""
echo "==> Done. Raw screenshots in: $OUT_DIR"
ls -la "$OUT_DIR"/*/ 2>/dev/null || true
