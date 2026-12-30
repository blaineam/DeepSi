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
# AVCaptureSession is bypassed entirely. The scenes color simulated LiDAR
# scans (Tools/LidarSim: 240x320, drawn to match real DeepSi recordings;
# nobody was scanned) through the SAME CIColorMap path the sensor stream
# uses. No Photos access — TCC stays clean.
#
# Scenes (both devices), in listing order:
#   01-live-heat   someone waving, Ironbow
#   02-live-duo    a dog, Miami dual tone
#   03-looks       the looks picker over the live view
#   04-live-night  a campsite in the dark, Arctic
#   05-mixer       mixing a dual tone
#   06-album       the gallery, by day
#
# Output: screenshots/<device-key>/NN-name.png at native simulator
# resolution. Tools/frame_store_shots.mjs frames and captions them.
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

# Every listing locale gets its OWN complete set: <rawKey>/<locale>/ uploads
# as that locale's whole set (the uploader deletes first), so all three
# scenes are captured per locale. Default is the full Big-8 — a run without
# it used to wipe the locale dirs and leave English-only raws behind.
CAP_LOCALES="${CAP_LOCALES:-big8}"

# System language per locale (not just -AppleLanguages): the iPad status
# bar prints the weekday/date in the SYSTEM language, and system chrome
# must match the app. Needs a reboot to take.
set_system_locale() {
    local udid="$1" loc="$2" lang region
    case "$loc" in
        en-US)   lang="en";      region="en_US" ;;
        zh-Hans) lang="zh-Hans"; region="zh_CN" ;;
        pt-BR)   lang="pt-BR";   region="pt_BR" ;;
        it)      lang="it";      region="it_IT" ;;
        ja)      lang="ja";      region="ja_JP" ;;
        ko)      lang="ko";      region="ko_KR" ;;
        *)       lang="${loc%%-*}"; region="${loc//-/_}" ;;
    esac
    xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array "$lang"
    xcrun simctl spawn "$udid" defaults write -g AppleLocale -string "$region"
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl boot "$udid"
    xcrun simctl bootstatus "$udid" >/dev/null 2>&1 || true
    sleep 3
    cap_clean_statusbar "$udid" "$BUNDLE_ID"
    # Brand look: dark appearance → the depth gradient runs black → theme.
    xcrun simctl ui "$udid" appearance dark
}

# Keep a frame only once two consecutive captures are byte-identical (no
# sheet/Dynamic-Island animation mid-flight), and refuse blank/splash frames.
stable_shot() {
    local udid="$1" out="$2" settle="$3" tmpd prev="" cur i
    tmpd="$(mktemp -d)"
    sleep "$settle"
    for i in $(seq 1 12); do
        xcrun simctl io "$udid" screenshot "$tmpd/$i.png" >/dev/null 2>&1 \
            || { echo "  ✗ simctl screenshot failed" >&2; rm -rf "$tmpd"; return 1; }
        cur="$(md5 -q "$tmpd/$i.png")"
        if [ -n "$prev" ] && [ "$cur" = "$prev" ]; then
            python3 - "$tmpd/$i.png" <<'PY' || { prev=""; sleep 3; continue; }  # still the launch screen: a slow first launch, so wait for the app
import sys
from PIL import Image, ImageStat
im = Image.open(sys.argv[1]).convert("L")
w, h = im.size
body = im.crop((0, int(h * 0.08), w, h))
sys.exit(0 if ImageStat.Stat(body).stddev[0] > 6 else 1)
PY
            mkdir -p "$(dirname "$out")"
            mv -f "$tmpd/$i.png" "$out"
            rm -rf "$tmpd"
            cap_verify_statusbar "$out" || { echo "  ✗ $(basename "$out") status-bar leak" >&2; return 1; }
            echo "  → ${out#$OUT_DIR/}"
            return 0
        fi
        prev="$cur"
        sleep 2
    done
    rm -rf "$tmpd"
    echo "  ✗ $(basename "$out"): never settled (two identical frames that are not blank)" >&2
    return 1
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
    # Always shut the dedicated device down, even when a capture aborts.
    trap 'xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true' EXIT
    cap_boot "$UDID"
    cap_clean_statusbar "$UDID"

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
        # Right after a reboot SpringBoard can refuse the open (FBS code 4)
        # for a few seconds — retry instead of aborting the run.
        local n
        for n in 1 2 3 4 5 6; do
            if xcrun simctl launch "$UDID" "$BUNDLE_ID" \
                -DeepsiScreenshotMode 1 \
                -DeepsiScreenshotScene "$1" \
                -DeepsiScreenshotFixtures "$FIXTURES" ${extra[@]+"${extra[@]}"} >/dev/null 2>&1; then
                return 0
            fi
            echo "  launch refused ($n/6) — retrying" >&2
            sleep 5
        done
        echo "  ✗ could not launch $BUNDLE_ID" >&2
        return 1
    }

    # en-US base set at <rawKey>/, then each locale's complete set at
    # <rawKey>/<locale>/.
    for LOCALE in en-US $(cap_locales); do
        if [ "$LOCALE" = "en-US" ]; then DEST="$DEVICE_OUT"; else DEST="$DEVICE_OUT/$LOCALE"; fi
        echo "  — locale $LOCALE"
        set_system_locale "$UDID" "$LOCALE"
        export CAP_EXTRA_LAUNCH_ARGS="$(cap_locale_args "$LOCALE")"
        # Post-boot warm-up: SpringBoard replays one-shot banners right after
        # boot — let them play out over a throwaway launch.
        launch_scene live-blue; sleep 12
        # Order and file names match docs/appstore-screenshots/captions.json.
        launch_scene live-heat;  stable_shot "$UDID" "$DEST/01-live-heat.png" "$SETTLE"
        launch_scene live-duo;   stable_shot "$UDID" "$DEST/02-live-duo.png" "$SETTLE"
        # Sheets animate in, so they settle longer.
        launch_scene looks;      stable_shot "$UDID" "$DEST/03-looks.png" 8
        launch_scene live-night; stable_shot "$UDID" "$DEST/04-live-night.png" "$SETTLE"
        launch_scene mixer;      stable_shot "$UDID" "$DEST/05-mixer.png" 9
        launch_scene album;      stable_shot "$UDID" "$DEST/06-album.png" 8
        # App Review's pictures of the purchases (English is enough). Not store screenshots: kept out of the set.
        if [ "$LOCALE" = "en-US" ]; then
            launch_scene packs;  stable_shot "$UDID" "$OUT_DIR/review/$OUTPUT_KEY-store.png" 8
            launch_scene ultimate; stable_shot "$UDID" "$OUT_DIR/review/$OUTPUT_KEY-ultimate.png" 8
        fi
        unset CAP_EXTRA_LAUNCH_ARGS
    done

    # Leave the device in English for the next run.
    xcrun simctl spawn "$UDID" defaults write -g AppleLanguages -array en
    xcrun simctl spawn "$UDID" defaults write -g AppleLocale -string en_US
    cap_teardown "$UDID" "$BUNDLE_ID"
    # Dedicated capture device: park it again so it doesn't sit booted.
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    trap - EXIT
done

echo ""
echo "==> Done. Raw screenshots in: $OUT_DIR"
ls -la "$OUT_DIR"/*/ 2>/dev/null || true
