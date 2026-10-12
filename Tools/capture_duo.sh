#!/usr/bin/env bash
#
# Captures DeepSi on the iPhone Duo: the COVER panel (1398x2034) and the INNER panel
# (2853x2007 landscape when unfolded) — App Store slot APP_IPHONE_DUO.
#
# Mirrors the iPhone leg of Tools/capture_screenshots.sh: same gated ScreenshotMode scenes
# (-DeepsiScreenshotMode 1 -DeepsiScreenshotScene <scene> -DeepsiScreenshotFixtures <dir>),
# dark appearance, fixtures also copied into the app container. Each scene is shot ONCE, on the
# panel DUO_PLAN in .local-screenshots.conf assigns it (opened = inner, folded = cover).
#
# PRECONDITION: two booted iPhone Duo simulators, one folded (cover live) and one unfolded
# (inner live). A fresh boot always comes up folded and the fold cannot be scripted, so unfold
# one in Xcode's device hub once; this script never boots, reboots or shuts a Duo sim down
# (that would drop the posture). See _shared/screenshots/capture-lib.sh (cap_duo_*).
#
# Unlike the iPhone rig there is NO system-language reboot step: localized sets use the
# -AppleLanguages/-AppleLocale launch arguments only (a reboot would drop the unfolded posture).
#
# Output: screenshots/iphone-duo-cover/ and screenshots/iphone-duo-inner/
#         (+ <locale>/ subdirs when CAP_LOCALES is set).
# Env:    CAP_SKIP_CLEAN=1   keep existing frames (e.g. to add one locale without wiping others)
# Usage:  ./Tools/capture_duo.sh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

# Walk up to the Apps root (the fixed depth breaks inside a git worktree).
_d="$PROJECT_ROOT"
while [ "$_d" != "/" ]; do
    [ -d "$_d/_shared/screenshots" ] && break
    _d="$(dirname "$_d")"
done
# shellcheck disable=SC1091
source "$_d/_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.blainemiller.Deepsi"
export CAP_APP_NAME="DeepSi"
export CAP_STATUSBAR_STRIP=0.032   # wide panels: keep the OCR leak band shallow
FIXTURES="$PROJECT_ROOT/docs/screenshot-fixtures"
OUT_DIR="$PROJECT_ROOT/screenshots"

[ -d "$FIXTURES" ] || { echo "fixtures missing: $FIXTURES" >&2; exit 1; }

# scene|file|settle — identical to the iPhone rig (gallery sheet animation -> longer settle)
SCENES=(
  "live-blue|01-live-blue.png|5"
  "live-alt|02-live-alt.png|5"
  "gallery|03-gallery.png|8"
)

# The plan (DUO_PLAN=(01:inner 02:cover ...)) lives in .local-screenshots.conf.
# shellcheck disable=SC1091
source "$PROJECT_ROOT/.local-screenshots.conf"
plan_posture() { local e; for e in "${DUO_PLAN[@]}"; do [ "${e%%:*}" = "$1" ] && { echo "${e##*:}"; return; }; done; }

cap_duo_prepare "Deepsi.xcodeproj" "Deepsi" "$BUNDLE_ID" \
    "$HOME/Library/Developer/Xcode/DerivedData/deepsi-shots-duo"

if [ -z "${CAP_SKIP_CLEAN:-}" ]; then
    # A full run clears each panel dir (incl. locale subdirs); set CAP_SKIP_CLEAN=1 to keep them.
    for POSTURE in cover inner; do rm -rf "${OUT_DIR:?}/iphone-duo-$POSTURE"; done
fi

for POSTURE in cover inner; do
    U="$(cap_duo_udid "$POSTURE")"
    mkdir -p "$OUT_DIR/iphone-duo-$POSTURE"
    # Brand look: dark appearance -> the depth gradient runs black -> theme.
    xcrun simctl ui "$U" appearance dark >/dev/null 2>&1 || true
    # Belt and braces: the app reads fixtures via the launch-arg host path, with a fallback
    # copy inside its own container Documents.
    CONTAINER="$(xcrun simctl get_app_container "$U" "$BUNDLE_ID" data)"
    mkdir -p "$CONTAINER/Documents/screenshot-fixtures"
    cp "$FIXTURES"/frame-*.png "$CONTAINER/Documents/screenshot-fixtures/"
done

launch_scene() {  # launch_scene <udid> <scene> [launch args…]
    local udid="$1" scene="$2"; shift 2
    cap_terminate_foreign "$udid" "$BUNDLE_ID"
    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
    sleep 0.6
    xcrun simctl launch "$udid" "$BUNDLE_ID" \
        -DeepsiScreenshotMode 1 \
        -DeepsiScreenshotScene "$scene" \
        -DeepsiScreenshotFixtures "$FIXTURES" "$@" >/dev/null
}

# Warm-up launch on each panel so SpringBoard's post-boot banners play out over a throwaway run.
for POSTURE in cover inner; do
    U="$(cap_duo_udid "$POSTURE")"
    launch_scene "$U" live-blue || true
    sleep 6
    xcrun simctl terminate "$U" "$BUNDLE_ID" >/dev/null 2>&1 || true
done

capture_locale() {  # capture_locale <locale or "" for the English base>
    local locale="$1" entry sc rest file settle nn posture udid dir
    local largs=()
    # shellcheck disable=SC2207
    [ -n "$locale" ] && largs=($(cap_locale_args "$locale"))
    echo "  — ${locale:-en-US}"
    for entry in "${SCENES[@]}"; do
        sc="${entry%%|*}"; rest="${entry#*|}"; file="${rest%%|*}"; settle="${rest#*|}"
        nn="${file%%-*}"; posture="$(plan_posture "$nn")"
        [ -n "$posture" ] || { echo "  ✗ $file is not in DUO_PLAN" >&2; return 1; }
        udid="$(cap_duo_udid "$posture")"
        dir="$OUT_DIR/iphone-duo-$posture"; [ -n "$locale" ] && dir="$dir/$locale"; mkdir -p "$dir"
        launch_scene "$udid" "$sc" ${largs[@]+"${largs[@]}"}
        cap_duo_shot "$posture" "$dir/$file" "$settle"
        echo "  iphone-duo-$posture/${locale:+$locale/}$file"
    done
}

capture_locale ""
# Localized sets (CAP_LOCALES=big8 or a space list): launch arguments only — a system-language
# change needs a reboot, which would drop the unfolded posture.
for LOCALE in $(cap_locales); do capture_locale "$LOCALE"; done

for POSTURE in cover inner; do
    U="$(cap_duo_udid "$POSTURE")"
    xcrun simctl ui "$U" appearance light >/dev/null 2>&1 || true
    xcrun simctl terminate "$U" "$BUNDLE_ID" >/dev/null 2>&1 || true
done
echo "✓ Duo captures: $OUT_DIR/iphone-duo-{cover,inner}"
