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
import { execFileSync } from 'node:child_process';

// DEDICATED UI SIMULATORS. The default "iPhone 17 Pro Max" / "iPad Pro 13-inch
// (M5)" devices are shared by every app's suites, and several agents (and Hopps)
// run UI suites at once; on 2026-10-05 another run's UI tests rotating and
// relaunching on the same device failed Luma's and Embr's UI suites. The UI
// suites here run on simulators only Deepsi uses, created on first use on the
// newest iOS runtime and shut down afterwards (`shutdownSimulator`).
function dedicatedSimulator(name, deviceType) {
  try {
    const list = (...a) => JSON.parse(execFileSync('xcrun', ['simctl', 'list', ...a, '--json'], { encoding: 'utf8' }));
    for (const devs of Object.values(list('devices').devices)) {
      const hit = devs.find((d) => d.name === name && d.isAvailable);
      if (hit) return `platform=iOS Simulator,id=${hit.udid}`;
    }
    const runtime = list('runtimes').runtimes
      .filter((r) => r.platform === 'iOS' && r.isAvailable)
      .sort((x, y) => x.version.localeCompare(y.version, undefined, { numeric: true }))
      .pop();
    if (runtime) {
      const udid = execFileSync('xcrun', ['simctl', 'create', name, deviceType, runtime.identifier], { encoding: 'utf8' }).trim();
      return `platform=iOS Simulator,id=${udid}`;
    }
  } catch { /* no simctl on this host — fall through */ }
  return null;
}

export default {
  name: 'Deepsi',
  root: fileURLToPath(new URL('.', import.meta.url)),

  // GitHub's free Macs run the same suites (.github/pipeline.json); `soren pull` brings the results to the QA page.
  github: { repo: 'blaineam/DeepSi', workflow: 'pipeline.yml' },

  suites: {
    // Destinations are pinned to a concrete runtime (OS=27.0): this machine
    // carries several iOS runtimes exposing identically-named devices, and an
    // unpinned `OS=latest` name was ambiguous enough to hang xcodebuild before
    // the first test (see scripts/coverage-check.sh, which resolves a UDID).

    // ── The hermetic unit suite: capture/recording state machine (stubbed
    //    capture), depth colorize pipeline over synthetic AVDepthData, color
    //    themes, PhotoManager via a fake PhotoLibraryClient, VideoWriter incl.
    //    the audio mux, the real DeepsiVideoComposer, DeepsiCaptureLibrary via a
    //    fake asset source, App Intents, AudioRecorder, rating prompt.
    unit: {
      type: 'xcodebuild-test',
      project: 'Deepsi.xcodeproj',
      scheme: 'Deepsi',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=27.0',
      buildGroup: 'ios',
      extraArgs: ['-only-testing:DeepsiTests', '-parallel-testing-enabled', 'NO'],
      description: 'DeepsiTests hermetic unit suite (iPhone 17 Pro Max, iOS 27.0)',
    },

    // ── The UI suite: XCUITests launched in the hermetic screenshot mode
    //    (-DeepsiScreenshotMode 1: no AVCaptureSession, so no hardware alert;
    //    the depth view and the mock gallery render the real fixture captures
    //    in docs/screenshot-fixtures) with the DEBUG-only UI-test mode layered
    //    on top (-DeepsiUITestMode 1, Deepsi/Utilities/UITestMode.swift):
    //    saves go to an in-memory photo library (counted on a "CapturedCount"
    //    probe — no Photos prompt, nothing written to the simulator's
    //    library), the microphone is never opened, a recording is fed
    //    deterministic frames through the real VideoWriter, settings live in a
    //    volatile defaults suite, the rating prompt is off, animations are
    //    off, and About's openURL hand-offs are captured ("LastOpenedURL")
    //    instead of leaving the app.
    //
    //    Covers: control placement in portrait and both landscapes; photo
    //    capture and video record/stop/save (incl. across a rotation); theme
    //    cycling (full 12-theme wrap) and that swipes don't leak between
    //    launches; the About sheet's every section/row and each row's URL;
    //    the gallery grid, video badge, empty state (-DeepsiUITestGallery
    //    empty); the asset detail screen for a photo and for the fixture
    //    video, and its share sheet (opened and closed, never used); and the
    //    bare screenshot rig's scene themes (no UI-test mode).
    //    The screenshot capture tool (Tools/capture_screenshots.sh) is a
    //    separate entry point and deliberately NOT a suite.
    //
    //    Unsigned is fine here — DeepSi touches no keychain, no App Group, and no
    //    entitlement-gated surface, so there is nothing for an unsigned build to
    //    silently no-op. Parallel testing is off to match the repo's own runner.
    //    `-collect-test-diagnostics never`: xcodebuild otherwise runs `simctl
    //    diagnose` after the run, which hung for its full 600 s on a loaded
    //    host (2026-10-06) and turned a 4-minute suite into 14.
    ui: {
      type: 'xcodebuild-test',
      project: 'Deepsi.xcodeproj',
      scheme: 'Deepsi',
      destination: dedicatedSimulator('Deepsi UI iPhone 17 Pro Max', 'com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max')
        ?? 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=27.0',
      shutdownSimulator: true,
      buildGroup: 'ios',
      extraArgs: ['-only-testing:DeepsiUITests', '-parallel-testing-enabled', 'NO', '-collect-test-diagnostics', 'never'],
      tags: ['ui'],
      description: 'DeepsiUITests on the iPhone 17 Pro Max simulator (iOS 27.0)',
    },

    // ── iPadOS ships too, and its sheet presentation and rotation layouts
    //    differ from the phone's — same UI tests on an iPad.
    'ui-ipad': {
      type: 'xcodebuild-test',
      project: 'Deepsi.xcodeproj',
      scheme: 'Deepsi',
      destination: dedicatedSimulator('Deepsi UI iPad Pro 13-inch (M5)', 'com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB')
        ?? 'platform=iOS Simulator,name=iPad Pro 13-inch (M5),OS=27.0',
      shutdownSimulator: true,
      buildGroup: 'ios',
      extraArgs: ['-only-testing:DeepsiUITests', '-parallel-testing-enabled', 'NO', '-collect-test-diagnostics', 'never'],
      tags: ['ui'],
      description: 'DeepsiUITests on iPad Pro 13-inch (M5) (landscape/sheet layouts)',
    },

    // ── String-catalog completeness for the eight shipped translations, format
    //    specifier parity, and the camera/microphone/photo-library usage
    //    strings (a missing one is a review rejection and a TCC crash).
    l10n: {
      type: 'cmd',
      cmd: './scripts/check-l10n.sh',
      description: 'xcstrings completeness for the Big-8 + usage strings',
    },

    // ── The app-logic coverage ratchet, and also the archive-time gate
    //    (.local-ci.conf PREBUILD_CMD) — same script, one source of truth, so a
    //    drop is caught here rather than at archive time. It runs DeepsiTests a
    //    second time with coverage on; that duplicate run is the price of the
    //    ratchet and is why it is a separate suite rather than folded into `unit`.
    //
    //    The script resolves a concrete simulator UDID rather than passing a bare
    //    `name=`: this machine carries several iOS runtimes exposing
    //    identically-named devices, and the unpinned name it used to pass made the
    //    destination ambiguous — the run hung or died with
    //    "Mach error -308 (ipc/mig) server died" before a single test executed.
    //
    //    Unsigned, deliberately, and safe here for the same reason as `ui` above:
    //    DeepSi touches no keychain, App Group or other entitlement-gated surface.
    //    (Embr's and Mi Speaks's copies of the script DO sign — they have one.)
    coverage: {
      type: 'cmd',
      cmd: './scripts/coverage-check.sh',
      description: 'app-logic coverage ratchet (see MIN_COVERAGE in the script)',
    },
  },

  // DeepSi has no migration surface (no persisted schema, no upgrade path — captures
  // go straight to the Photos library), so `soren migrate Deepsi` has nothing to run.
  // Left unset intentionally rather than pointed at an unrelated suite.

  // Release gate: every suite green. Live depth capture itself is DEVICE-ONLY
  // (LiDAR/TrueDepth/dual camera — AVCaptureSession, DepthFormatPicker's
  // device format walk, the hardware alerts), so no suite exercises the real
  // sensor stream; that still needs a hardware pass before shipping.
  release: { requireGreen: ['unit', 'ui', 'ui-ipad', 'l10n', 'coverage'] },
};
