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

    // ── The app-logic coverage ratchet, and also the archive-time gate
    //    (.local-ci.conf PREBUILD_CMD) — same script, one source of truth, so a
    //    drop is caught here rather than at archive time. It runs DeepsiTests a
    //    second time with coverage on; that duplicate run is the price of the
    //    ratchet and is why it is a separate suite rather than folded into `unit`.
    //
    //    The script resolves a concrete simulator UDID rather than passing a bare
    //    `name=`: this machine carries three iOS runtimes (26.5 plus TWO distinct
    //    27.0 builds) exposing identically-named devices, and the unpinned name it
    //    used to pass made the destination ambiguous — the run hung or died with
    //    "Mach error -308 (ipc/mig) server died" before a single test executed.
    //
    //    Unsigned, deliberately, and safe here for the same reason as `ui` above:
    //    DeepSi touches no keychain, App Group or other entitlement-gated surface.
    //    (Embr's and Mi Speaks's copies of the script DO sign — they have one.)
    coverage: {
      type: 'cmd',
      cmd: './scripts/coverage-check.sh',
      description: 'app-logic coverage ratchet (min 34%)',
    },
  },

  // DeepSi has no migration surface (no persisted schema, no upgrade path — captures
  // go straight to the Photos library), so `soren migrate Deepsi` has nothing to run.
  // Left unset intentionally rather than pointed at an unrelated suite.

  // Release gate: both suites green. Note that live depth capture itself is
  // DEVICE-ONLY (LiDAR/TrueDepth), so neither suite exercises the real capture
  // pipeline — that still needs a hardware pass before shipping.
  release: { requireGreen: ['unit', 'ui', 'coverage'] },
};
