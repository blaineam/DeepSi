#!/usr/bin/env bash
#
# DeepSi localization completeness lint (offline: python3 + plutil only).
#
# Fails (exit 1) when any string catalog key is missing a TRANSLATED value
# for one of the shipped languages, when a translation drops or adds format
# specifiers relative to the source string, or when a privacy usage string
# the app needs (camera, microphone, photo library) is missing from the
# build settings or from InfoPlist.xcstrings. A missing usage description is
# both an App Review rejection and a TCC crash at first use.
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

python3 - <<'PYEOF'
import json, re, subprocess, sys

LANGS = ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans"]
CATALOGS = ["Deepsi/Localizable.xcstrings", "Deepsi/InfoPlist.xcstrings", "Deepsi/AppShortcuts.xcstrings"]
USAGE_KEYS = ["NSCameraUsageDescription", "NSMicrophoneUsageDescription", "NSPhotoLibraryUsageDescription"]
SPEC = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f|u|lu|llu)|\$\{[A-Za-z]+\}")

problems = []

def specs(text):
    # Positional and plain specifiers are equivalent; compare the multiset of kinds.
    return sorted(re.sub(r"\d+\$", "", s) for s in SPEC.findall(text or ""))

def unit_values(loc):
    """All (label, stringUnit) pairs of a localization incl. plural/device variations."""
    if "stringUnit" in loc:
        yield "", loc["stringUnit"]
    for kind, cases in (loc.get("variations") or {}).items():
        for case, sub in cases.items():
            for label, unit in unit_values(sub):
                yield f"{kind}.{case}{label}", unit

for path in CATALOGS:
    try:
        catalog = json.load(open(path))
    except Exception as e:
        problems.append(f"{path}: unreadable ({e})")
        continue
    source = catalog.get("sourceLanguage", "en")
    for key, entry in catalog.get("strings", {}).items():
        if entry.get("shouldTranslate") is False or entry.get("extractionState") == "stale":
            continue
        locs = entry.get("localizations", {})
        src_loc = locs.get(source)
        src_text = key
        if src_loc and "stringUnit" in src_loc:
            src_text = src_loc["stringUnit"].get("value", key)
        for lang in LANGS:
            loc = locs.get(lang)
            if loc is None:
                problems.append(f"{path}: {key!r} has no {lang} translation")
                continue
            units = list(unit_values(loc))
            if not units:
                problems.append(f"{path}: {key!r} [{lang}] has no string value")
            for label, unit in units:
                if unit.get("state") != "translated":
                    problems.append(f"{path}: {key!r} [{lang}{label}] state={unit.get('state')!r}")
                if not unit.get("value", "").strip():
                    problems.append(f"{path}: {key!r} [{lang}{label}] is empty")
                if not label and specs(unit.get("value")) != specs(src_text):
                    problems.append(f"{path}: {key!r} [{lang}] format specifiers {specs(unit.get('value'))} != source {specs(src_text)}")

# Usage strings: present in InfoPlist.xcstrings AND in the app's build settings.
infoplist = json.load(open("Deepsi/InfoPlist.xcstrings")).get("strings", {})
pbx = open("Deepsi.xcodeproj/project.pbxproj").read()
plist = subprocess.run(["plutil", "-convert", "json", "-o", "-", "Deepsi/Info.plist"],
                       capture_output=True, text=True)
plist_keys = json.loads(plist.stdout).keys() if plist.returncode == 0 else []
for key in USAGE_KEYS:
    if key not in infoplist:
        problems.append(f"InfoPlist.xcstrings: missing {key}")
    if f"INFOPLIST_KEY_{key} = " not in pbx and key not in plist_keys:
        problems.append(f"{key} is not set in Info.plist or INFOPLIST_KEY_ build settings")

if problems:
    print(f"l10n check FAILED ({len(problems)} problem(s)):")
    for p in problems:
        print("  - " + p)
    sys.exit(1)

total = sum(len(json.load(open(p)).get("strings", {})) for p in CATALOGS)
print(f"l10n check OK: {total} keys x {len(LANGS)} languages translated; usage strings present ({', '.join(USAGE_KEYS)})")
PYEOF
