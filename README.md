# DeepSi

Capture the world in depth. DeepSi visualizes your device's depth sensors (LiDAR, TrueDepth, or dual rear cameras) live in 28 looks (12 themes, 8 heat looks, 8 dual tones) plus your own colors, and captures depth photos and depth videos with audio (up to 30 fps — the hardware maximum for streamed depth via AVCaptureDepthDataOutput on LiDAR/TrueDepth) to the DeepSi album in your Photos library.

> DeepSi's capture pipeline requires depth hardware — LiDAR or TrueDepth (or dual rear cameras at reduced quality). Simulator builds compile fully, but live capture is device-only.

## Shortcuts / App Intents (1.2.0+)

| Intent | What it does | Hardware |
| --- | --- | --- |
| **Make Video from Frames** | Composes image files into an mp4 (1–120 fps, optional audio) via DeepSi's video pipeline; returns the file. Frames encode in exact input order at the source's pixel dimensions, bitrate scaled to resolution (~0.2 bits/pixel/frame). | Any |
| **Get Latest Captures** | Exports recent DeepSi album captures (photos/videos) as files. | Any (needs Photos access) |
| **Get / Set Setting** | Read or change the depth Color Theme; a live session recolors instantly. | Any |
| Live depth capture | Not exposed — requires an active camera + depth-sensor session. | Device-only |

App Shortcut: "Get my latest DeepSi capture".

## Development

- Open `Deepsi.xcodeproj`. New files must be added to the project (no filesystem-synchronized groups).
- Unit tests: `./run_tests.sh unit` or `xcodebuild test -project Deepsi.xcodeproj -scheme Deepsi -only-testing:DeepsiTests -parallel-testing-enabled NO -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'`
- QA suites (Soren): `node ../../_shared/soren/soren.mjs run Deepsi [unit|ui|ui-ipad|l10n|coverage]`. UI tests launch in the hermetic screenshot mode (no camera/Photos/TCC) plus the DEBUG-only UI-test mode (`-DeepsiUITestMode 1`, see `Deepsi/Utilities/UITestMode.swift`: in-memory photo library, silent microphone, volatile settings, captured openURL, tappable mock gallery / `-DeepsiUITestGallery empty`) and read fixtures from `docs/screenshot-fixtures`; `./scripts/check-l10n.sh` lints the string catalogs and usage strings; `./scripts/coverage-check.sh` is the app-logic coverage ratchet.
- Test seams: `PhotoLibraryClient` (PhotoManager), `CaptureAssetSource` (DeepsiCaptureLibrary), `DepthMapViewController.handleColorizedFrame` (recording state machine without a camera).
- Intents route through `VideoComposing` / `CaptureLibrary` (`Deepsi/AppIntents/DeepsiIntentServices.swift`); tests inject mocks via `DeepsiIntentServices`.
- App Store screenshots: `./Tools/capture_screenshots.sh` captures simulator scenes via the gated screenshot mode (`-DeepsiScreenshotMode 1 -DeepsiScreenshotScene <live-blue|live-heat|live-duo|live-night|looks|packs|mixer|album|…>`, see `Deepsi/Utilities/ScreenshotMode.swift`) — real depth captures from `docs/screenshot-fixtures` are re-colorized per theme through the live CIColorMap path, no camera or Photos access. Every run captures the en-US base set plus a complete set per Big-8 locale (`screenshots/<device>/<locale>/`), with the simulator's system language switched per locale. Framing with translated captions runs through `Tools/frame_store_shots.mjs`; see [docs/looks-and-packs.md](docs/looks-and-packs.md).
- Looks and packs: `Deepsi/Looks/` (colors and rules, no UI in `ColorRamp`/`DepthLook`), purchases in `Deepsi/Utilities/ProStore.swift`. What is free, what is sold and how to set it up: [docs/looks-and-packs.md](docs/looks-and-packs.md).
- Simulated scans: `swift run -c release --package-path Tools/LidarSim LidarSim <out>` draws the depth maps in `Deepsi/Scans` and `docs/screenshot-fixtures/simulated`.

See [CHANGELOG.md](CHANGELOG.md).
