// soren.config.mjs — QA suites for DeepSi.
//
// Run locally:   node ../../_shared/soren/soren.mjs run Deepsi
//                node ../../_shared/soren/soren.mjs run Deepsi unit
//                node ../../_shared/soren/soren.mjs doctor Deepsi
//
// Soren (🦉, the QA counterpart to Rocket) lives in _shared/soren and is pluggable
// per project via this file. See _shared/soren/docs/config.md for every field.
//
// LAYOUT NOTE: the git repo is NESTED — Apps/Deepsi/Deepsi. Soren's discovery
// only scans one level (Apps/<Dir>/soren.config.mjs), so a one-line re-export
// shim lives at Apps/Deepsi/soren.config.mjs and points here. Because that shim
// makes the *resolved* config path the OUTER directory, `root` is pinned
// explicitly to this file's own directory rather than left to default.

import { fileURLToPath } from 'node:url';

export default {
  name: 'Deepsi',
  root: fileURLToPath(new URL('.', import.meta.url)),

  suites: {
    // ── The hermetic unit suite (126 tests: VideoWriter, PhotoManager, AudioRecorder,
    //    DepthCaptureFormat, FileNamer, ScreenshotMode, the App Intents layer).
    //
    //    NOT wired to scripts/coverage-check.sh even though that is the archive-time
    //    gate (.local-ci.conf PREBUILD_CMD). The script picks its simulator with
    //    `simctl list … | grep iPhone | head -1` and passes it to xcodebuild by NAME
    //    with no OS pin — and this machine has three iOS runtimes exposing the same
    //    device names (26.5, plus TWO distinct 27.0 builds), so the ambiguous
    //    destination hangs or dies with "Mach error -308". Pinning `OS=latest` here
    //    makes the destination unambiguous. Fixing the script's sim selection would
    //    let the ratchet be wired back in as a third suite.
    unit: {
      type: 'xcodebuild-test',
      project: 'Deepsi.xcodeproj',
      scheme: 'Deepsi',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=latest',
      extraArgs: ['-only-testing:DeepsiTests', '-parallel-testing-enabled', 'NO'],
      description: 'DeepsiTests hermetic unit suite (126 tests)',
    },

    // ── The UI suite. These are REAL XCUITest assertions (shutter/gallery/detail
    //    navigation, rotation, zoom, share sheet) — not a screenshot rig. The
    //    screenshot capture tool is a separate shell entry point
    //    (Tools/capture_screenshots.sh, driven by -DeepsiScreenshotMode) and is
    //    deliberately NOT a suite: it is a capture tool, not a test.
    //
    //    Unsigned is fine here — DeepSi touches no keychain, no App Group, and no
    //    entitlement-gated surface, so there is nothing for an unsigned build to
    //    silently no-op. Parallel testing is off to match the repo's own runner
    //    (the UI tests share one app instance and one Photos state).
    ui: {
      type: 'xcodebuild-test',
      project: 'Deepsi.xcodeproj',
      scheme: 'Deepsi',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=latest',
      extraArgs: ['-only-testing:DeepsiUITests', '-parallel-testing-enabled', 'NO'],
      description: 'DeepsiUITests on the iPhone 17 Pro Max simulator',
    },
  },

  // DeepSi has no migration surface (no persisted schema, no upgrade path — captures
  // go straight to the Photos library), so `soren migrate Deepsi` has nothing to run.
  // Left unset intentionally rather than pointed at an unrelated suite.

  // Release gate: both suites green. Note that live depth capture itself is
  // DEVICE-ONLY (LiDAR/TrueDepth), so neither suite exercises the real capture
  // pipeline — that still needs a hardware pass before shipping.
  release: { requireGreen: ['unit', 'ui'] },
};
