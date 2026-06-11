# Changelog

## Unreleased

### Internal
- **Integer build numbers**: `CURRENT_PROJECT_VERSION` migrated from dotted
  `1.0.5` to integer `6` (app target, Debug + Release). First segment 6 > 1,
  so build 6 sorts above every prior dotted build on the App Store Connect
  train. Build 6 re-attached to the 1.2.0 draft (replacing build 1.0.5).
- **Coverage ratchet**: `scripts/coverage-check.sh` runs the hermetic unit
  suite with code coverage and fails below `MIN_COVERAGE` (34% of app-logic
  lines — SwiftUI view bodies and generated code are explicitly excluded; see
  the script header). Wired into the local archive pipeline via
  `PREBUILD_CMD` in `.local-ci.conf`. Raise the ratchet as coverage grows;
  never lower it.
- **VideoWriter end-to-end tests**: 3 hermetic write tests (no-audio path,
  single frame, non-zero start-time rebase) — VideoWriter coverage rose from
  2% to 38%.

## 1.2.0 (build 6, formerly 1.0.5) — 2026-06-11

### Added
- **App Intents / Shortcuts support** (iOS 26 wave):
  - **Make Video from Frames** — composes image files into an mp4 (1–120 fps, optional audio track) using DeepSi's own video pipeline; returns the video file for chaining. Reports progress.
  - **Get Latest Captures** — exports your most recent DeepSi depth captures (photos and/or videos from the DeepSi album) as files.
  - **Get Setting / Set Setting** — read or change the depth Color Theme (all 12 themes); a live capture session recolors immediately.
  - **App Shortcut** — "Get my latest DeepSi capture" available in Spotlight/Siri.
- The selected color theme now persists across launches (previously reset to blue).

### Fixed
- `VideoWriter.saveVideo` crashed (force-unwrap) when called with an empty frame array; it now fails gracefully with an error.

### Notes
- Live depth capture (photo/video recording) requires LiDAR / TrueDepth / dual-camera hardware and an active camera session, so it is intentionally not exposed as a Shortcut (device-only).

## 1.1.2
- Security patch, PrivacyInfo.xcprivacy.
