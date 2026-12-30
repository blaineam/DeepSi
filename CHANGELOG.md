# Changelog

## 1.4.1 (unreleased)

### Added
- **Ultimate Lifetime** is sold in DeepSi: a card at the end of the store leads to its own screen with what it includes, the price, Restore Purchase, offer codes, Terms of Use and Privacy Policy. One payment opens everything in DeepSi and the paid features of every Miller Suite and Player Won app. The card shows only while the App Store lists the product.

### Fixed
- A Miller Suite purchase made in TestFlight or by App Review now unlocks. The app accepted only App Store purchases there, so a test purchase looked like it did nothing.

## 1.4.0 (2026-12-29)

### Added
- Miller Suite members get Pro and all three packs.
- **Looks.** A Looks button on the live view opens a picker that shows every color on a depth scan. Any locked look can be tried on the live view before buying.
- **Three look packs**, each its own one-time purchase: Heat Vision (eight thermal-scope looks), Dual Tone (eight blends plus a mixer for any two colors) and Custom Tints (any color). DeepSi Pro stays video, the nine extra themes and the Shortcuts actions. Earlier installs keep Pro.
- New store screen that shows the four purchases side by side, each painted on a depth scan.
- Gallery grouped by day, with a photo and video filter, video lengths on the tiles, a full-screen viewer you can swipe through, and proper screens for "nothing yet" and "no Photos access". Limited Photos access works.
- Simulated LiDAR scans (`Tools/LidarSim`) drawn at the sensor's own 240x320 and matched to real recordings, used in the picker, the store screen and the App Store screenshots.
- App Store screenshot set with captions in 9 languages (`docs/looks-and-packs.md`).

### Fixed
- Looks opens at the look in use on iPhone too, and the mixer's picture keeps its round corners and room for the scan switcher on iPad.
- On iPad the Looks list now scrolls when swiped, and the color mixer keeps both rows of colors above Save and the gallery opens on a taller sheet.
- The full-screen viewer opens on the capture you tapped, so swiping down closes it from the first try.
- Tapping near the edge of a gallery tile no longer opens its neighbor.
- Losing the connection can no longer lock Pro for someone who already had it: no answer from the App Store isn't taken as a no.
- Holding the shutter now records the same way on iPad and iPhone. Letting go of the hold could also count as the tap that stops a recording. A press is now either a hold (0.3 seconds or longer) or a tap, never both, and all layouts share one shutter. Which one it was is read from the finger's own touch times, so a quick tap still takes a photo while the app is busy.

### Fixed (tests)
- The screenshot rig keeps its scene theme when the Pro check posts a theme change at launch, so scene 02 renders orange again (the UI test caught it showing blue). No change for people using the app.
### Added
- DeepSi Pro can be opened any time from About, not only from a locked theme or the video shutter.
- DeepSi Pro shows itself, rarely: someone who has taken five captures on three different days and has bought nothing sees it once, when the gallery is closed. Three times in all, weeks apart, never next to a review request, never to anyone who paid.

## 1.3.3 — 2026-12-09

### Security
- Make Video shortcut: audio file extension is allow-listed, frame dimensions are bounded, and temporary video/audio files are deleted after export.
- Make Video shortcut limits (second audit): at most 1800 frames, every frame (not only the first) at most 8192 px per side and 8192x4096 px in area (the earlier 16384 px cap still allowed a 1 GiB pixel buffer), audio at most 128 MiB, frame rate re-checked in the intent, and an estimated-output-size cap. Violations fail with a clear error instead of crashing the app.
- Make Video shortcut no longer leaves the temporary audio file behind when a limit check or the encoder fails (the earlier cleanup only ran on success); a failed encode also cancels the writer and deletes the partial mp4.
- Get Latest Captures shortcut now requires the device to be unlocked, so Siri/Shortcuts on the Lock Screen cannot export your private DeepSi photos and videos. Exported videos are memory-mapped instead of copied.
- Recording a depth video now deletes the temporary mp4 and microphone audio once saved to Photos (or if saving fails).

### Fixed (tests)
- The Make Video audio test asserted the temp audio file still existed after the intent returned, which the earlier cleanup made false; it now checks the file during composition and that it is removed afterwards.

### Added
- Optional one-time **DeepSi Pro** (`com.blainemiller.Deepsi.pro`): the nine extra color themes, video recording, and the Shortcuts video and theme actions. The live depth view, depth photos, the gallery and the Red, Green and Blue themes stay free. Everyone who installed before build 20 keeps Pro for free (`ProAccess.firstPaidBuild`); the paywall explains that Pro is completely optional. Strings are translated into the 8 non-English languages.

### Fixed
- Saving a capture no longer waits forever when Photos access is denied or the DeepSi album can't be created; the save now reports the failure.
- A front-camera frame with no depth variation (e.g. a covered camera) no longer renders as invalid (NaN) depth.
- A second video composed within the same second as the previous one (a quick re-recording or two Make Video shortcut runs) no longer fails with "Cannot Save".

### Internal (tests)
- Unit suite grew from 126 to 229 tests: the recording/photo state machine, the depth colorize pipeline over synthetic depth data, color theme cycling and persistence, PhotoManager and the capture library through injected fakes, the VideoWriter audio mux and the real video composer.
- UI tests rewritten with real assertions in the hermetic screenshot mode, now also run on iPad; new offline localization lint.
- UI suite grew from 19 to 34 tests per device (iPhone + iPad) via a DEBUG-only UI-test mode: photo capture and video record/stop/save through the real VideoWriter into an in-memory library, the full theme cycle and theme isolation between launches, every About row's destination, the gallery's empty state, and the asset detail screen (photo, video player, share sheet). Screenshot-mode UI runs no longer write theme swipes into the install's settings or prompt for the microphone.

## [1.3.2] — 2026-09-24

### Changed
- **Home Screen name is now "DeepSi"** (capital S, matching the App Store name); it previously read "Deepsi".
- **App Store screenshots localized for real in all nine listing languages** (iPhone 6.5" and iPad 13"). Every locale now has its own complete set captured with the simulator's system language set to that locale, so the gallery sheet and the iPad status bar render in that language.
- **Store description rewritten to be accurate**: it lists the three depth sources DeepSi supports (rear LiDAR, the front TrueDepth camera, and dual rear cameras at lower quality that need some light), the 12 color themes, tap for a photo and hold for a video. The old copy described a "rear TrueDepth camera" and a one-time purchase; DeepSi is free.

### Internal (screenshot tooling)
- `Tools/capture_screenshots.sh` now captures every Big-8 locale by default (a run without `CAP_LOCALES` used to wipe the locale folders and leave English-only raws), sets the simulator's system language per locale and reboots, keeps a frame only after two byte-identical captures, rejects blank/splash frames, retries a launch SpringBoard refuses right after a reboot, and always shuts its simulator down.

## [1.3.1] — 2026-09-01

Maintenance release: refreshed, fully localized App Store screenshots across all eight additional languages, and small under-the-hood refinements.

## 1.3.3 — 2026-12-09 — 1.2.0 (build 8)

### Internal (screenshot tooling)
- **First App Store screenshot pipeline** for DeepSi. Live capture is
  device-only, so the app gained a gated screenshot mode
  (`-DeepsiScreenshotMode 1 -DeepsiScreenshotScene
  <live-blue|live-alt|gallery>`, `Deepsi/Utilities/ScreenshotMode.swift`):
  AVCaptureSession is bypassed and REAL depth captures
  (`docs/screenshot-fixtures`, the user's own depth silhouette, provided
  knowingly) are decolorized back to a disparity proxy (max-RGB, monotone in
  the original disparity) and re-colorized per scene theme through the SAME
  systemBackground→theme CIColorMap path the sensor stream uses — that step
  now lives in `DepthColorizer`, shared verbatim with
  `AVDepthData.depthMapTransformedImage`. The gallery scene shows a mocked
  "DeepSi album" built from the same fixtures (no PHPhotoLibrary call — TCC
  stays clean). Pipeline: `Tools/capture_screenshots.sh` (dedicated
  "DeepSi Shots" simulators so other apps' queued permission dialogs can't
  bleed into captures; dark appearance; iPhone 6.9" + iPad 13") →
  `.local-screenshots.conf` + `docs/appstore-screenshots/Deepsi-*.monkr` →
  shared `update-screenshots.sh` framing/upload. Scenes: 01 live blue (the
  wave), 02 same capture in orange, 03 the gallery. Uploaded to the 1.2.0
  ASC draft. 11 new hermetic tests (suite 126; app-logic coverage 45.20%).
- **Photos prompt moved off launch**: `PhotoManager` is now created lazily
  in `DepthMapViewController` — its init fetches the DeepSi album, which
  fired the Photos permission prompt at app launch. It now appears at the
  first capture/save instead (the save flow already requests authorization
  and creates the album, so behavior there is unchanged).

### Fixed
- **Depth video frame rate** (QA: "60 fps" recordings measured ~22-24 fps):
  three compounding causes. (1) The capture session ran on the `.photo`
  preset and never selected an `activeDepthDataFormat`, leaving a
  photo-oriented default whose depth delivery tops out below 30 fps — the
  session now uses `.inputPriority` and `DepthFormatPicker` locks the device
  onto the (video, depth) format pair with the highest depth frame rate
  (30 fps on LiDAR hardware; tie-breaks toward larger depth maps, see the
  format inventory in `DepthCaptureFormat.swift`). (2) Every frame was
  colorized on the MAIN thread and created a fresh `CIContext` per frame
  (tens of ms each) while `alwaysDiscardsLateDepthData` (default true)
  silently dropped the backlog — per-frame work now runs entirely on the
  userInteractive capture queue, the `CIContext` is a shared static, and
  late-frame discarding is off since the pipeline keeps up. (3) Frames are
  stamped with their REAL delivery timestamps via `DepthFrameClock`
  (600-tick timescale, strictly increasing) and the writer is told the
  MEASURED fps instead of a hard-coded 60, so recordings always play at
  true speed and carry honest rate metadata. NOTE: 60 fps depth simply does
  not exist in `AVCaptureDepthDataOutput` — 60 Hz scene depth is
  ARKit-only (`ARFrame.sceneDepth`) and would require replacing the whole
  AVCapture stack; documented as future work, not attempted. Realistic
  expectation: sustained ~30 fps on LiDAR. README corrected from "60 fps"
  to "up to 30 fps". The offline ordered-append/bitrate writer fixes from
  build 7 are untouched.

### Internal (build 8)
- **DepthCaptureFormatTests** (15 hermetic tests, suite now 115): format
  selection over mocked device format lists (max depth fps wins, depth-map
  then video-frame resolution tie-breaks, no-depth-support and empty-list
  nil cases) and `DepthFrameClock` PTS math (real-delivery PTS sequence at
  timescale 600, irregular-gap preservation, duplicate/backward rejection,
  measured-fps rounding and fallbacks). App-logic coverage 34.75% → 39.31%.

### Fixed (build 7)
- **Make Video from Frames quality** (QA: output "way compressed"):
  `VideoWriter` previously passed no compression properties, so AVFoundation
  encoded H.264 at its low default bitrate. The writer now uses explicit
  high-quality settings: average bitrate scaled to resolution × fps at
  ~0.2 bits/pixel/frame (1 Mbps floor), H.264 High profile, BT.709 color
  properties, and output dimensions pinned to the SOURCE frame's true pixel
  size (the intent now multiplies `UIImage.size` by `scale` — no implicit
  downscale). Applies to both the Shortcut and the in-app depth
  recordings, which share this writer.
- **Make Video from Frames frame order** (QA: "order of frames is not
  preserved"): the writer's video input was configured with
  `expectsMediaDataInRealTime = true` for an offline composition, letting
  AVFoundation drop frames under encoder pressure, and failed
  `pixelBufferAdaptor.append`/undecodable frames were silently skipped — so
  the output sequence could diverge from the input `[IntentFile]` order.
  Frames are now appended strictly by array index through the non-real-time
  back-pressure pattern, every append is checked, and any failure aborts
  with an error instead of silently dropping a frame. Pixel buffers are
  rendered at the writer's dimensions so appends can't fail on size
  mismatch.

### Internal (build 7)
- **Order/quality regression tests** (hermetic, no camera/Photos): composed
  videos of digit-numbered synthetic frames are decoded back via
  `AVAssetImageGenerator` and asserted to match the input sequence exactly,
  including a shuffled-input case; writer settings are asserted
  (dimensions == source, bitrate ≥ 0.2 bits/pixel/frame, color properties
  present); a 1-second noise clip must meet a 40 KB file-size sanity floor
  and keep exact source dimensions. An intent-level test asserts the
  composer receives frames in the exact (shuffled) input order at the first
  frame's pixel size.

### Internal (build 6)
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
