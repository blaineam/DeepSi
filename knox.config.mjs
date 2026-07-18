// Knox 🦊 audit config for DeepSi — an iOS depth-camera app. Resolved by
// `knox audit Deepsi`. This file lives WITH the repo so the audit surface
// travels with the code.
//
// LAYOUT NOTE: the git repo is NESTED (Apps/Deepsi/Deepsi) and Knox's
// co-located lookup only scans one level, so a re-export shim sits at
// Apps/Deepsi/knox.config.mjs. `root` is therefore pinned to THIS file's
// directory rather than left to default to the resolved config's dirname.
//
// WHAT DEEPSI IS, honestly: a single-process iOS app that runs an
// AVCaptureSession with AVCaptureDepthDataOutput, colorizes the depth map
// through Core Image (12 themes), writes depth stills and depth video + audio
// into a "DeepSi" Photos album, and exposes four App Intents. There is NO
// network code anywhere in the target (verified: zero URLSession / NWConnection
// call sites), no account, no credential, no third-party SDK, and no server.
// The privacy manifest declares NSPrivacyTracking=false and an EMPTY
// NSPrivacyCollectedDataTypes — the app collects nothing off-device.
//
// So this is a SMALL attack surface, and this threat model is short on purpose.
// The interesting question is not "is the crypto right" (there is none) but
// "can data leave the device or the app's own sandbox by a path the user did
// not intend" — and the answer hinges almost entirely on the App Intents layer.

import { fileURLToPath } from 'node:url';

export default {
  project: 'Deepsi',
  root: fileURLToPath(new URL('.', import.meta.url)),

  scope: [
    // The App Intents boundary — the ONLY place a caller outside the app can ask
    // DeepSi to do something. GetLatestCapturesIntent hands the user's most
    // recent DeepSi album items back to Shortcuts as IntentFiles; whether that
    // is gated, bounded, and scoped to the app's own album is the single
    // highest-value question in this repo.
    'Deepsi/AppIntents',
    // Photos-library writes: album resolution, asset creation, authorization.
    'Deepsi/Utilities/PhotoManager.swift',
    // Microphone capture + where the recording lands on disk.
    'Deepsi/Utilities/AudioRecorder.swift',
    // Video muxing: temp-file placement, lifetime, and cleanup.
    'Deepsi/Utilities/VideoWriter.swift',
    // Filename construction from user/caller-influenced values (traversal).
    'Deepsi/Utilities/FileNamer.swift',
    // The capture session + permission prompts.
    'Deepsi/ContentView.swift',
    'Deepsi/DepthView.swift',
    // A debug/QA affordance gated on a launch argument — verify it cannot be
    // reached in a shipping build, and that it cannot be used to bypass the
    // camera/Photos permission prompts.
    'Deepsi/Utilities/ScreenshotMode.swift',
    // The declared data-collection posture the code must actually match.
    'Deepsi/PrivacyInfo.xcprivacy',
  ],

  focusAreas: [
    'platform',        // AVFoundation/Photos authorization, entitlements, Info.plist
    'privacy',         // camera/mic/photo access vs. the declared privacy manifest
    'business-logic',  // intent gating: what a caller can make the app do
    'input-validation',// IntentFile inputs (frames, audio) fed to the video pipeline
    'data-at-rest',    // temp files, Documents/, file protection, cleanup
  ],

  threatModel: `
    What DeepSi holds: nothing but the user's own depth captures. There is no
    account, no key material, no server, and no network egress in the target.

    Attacker capabilities worth modelling:
      - A MALICIOUS OR CARELESS SHORTCUT. Anyone (or any automation) can invoke
        DeepSi's App Intents. GetLatestCapturesIntent returns the raw bytes of
        recent DeepSi album captures as IntentFiles; MakeDepthVideoIntent accepts
        an arbitrary array of IntentFile frames plus an audio IntentFile and
        muxes them. The concerns are (a) can a Shortcut pull captures the user
        did not intend to share, without any confirmation, (b) is the result set
        bounded to DeepSi's own album rather than the wider Photos library, and
        (c) can crafted or hostile frame/audio inputs drive the video pipeline
        into unbounded memory, a crash, or a write outside the sandbox.
      - PATH TRAVERSAL / COLLISION through caller-supplied names. FileNamer
        builds output filenames; an intent-supplied filename that survives into
        a path is a write-primitive.
      - ANOTHER APP OR A PERSON WITH THE UNLOCKED DEVICE reading residue. Depth
        stills, muxed mp4s and the AVAudioRecorder .m4a all transit the app's
        Documents/tmp directories. Anything left behind unprotected after a
        capture is depth imagery of the user's surroundings sitting at rest.
      - DEVICE THEFT AT REST (locked). The relevant control is NSFileProtection
        on those intermediates, since the app itself stores no secrets.

    Trust boundaries:
      - The App Intents / Shortcuts boundary — the only remote-ish caller.
      - The Photos library authorization boundary (the app requests access; the
        user grants it once and the app then acts on their behalf forever).
      - The camera + microphone authorization boundary.

    Crown jewels:
      - The user's captures — depth maps and video/audio of their home and
        surroundings — and the guarantee, made explicitly in the privacy
        manifest, that none of it leaves the device.
  `,

  acceptedRisks: [
    { id: 'accepted.device-only-capture', note: 'Live depth capture requires LiDAR/TrueDepth hardware and is device-only; simulator builds compile but never open a real depth session. "Capture path untested on simulator" is a known testing limitation, not a vulnerability.' },
    { id: 'accepted.photos-write-by-design', note: 'DeepSi writes captures into a "DeepSi" album in the user\'s Photos library after the user grants Photos access. That is the app\'s entire purpose — do not flag the write itself. DO flag reads or writes that reach OUTSIDE the DeepSi album, or that happen without the user initiating a capture.' },
    { id: 'accepted.no-network-no-crypto', note: 'There is deliberately no networking, no account, no credential and no cryptography in this target. Do not invent transport/key-management findings. If you find a network call or a stored secret, that is a REAL finding — it contradicts the shipped privacy manifest.' },
    { id: 'accepted.screenshot-mode-launch-arg', note: 'ScreenshotMode is gated behind the -DeepsiScreenshotMode launch argument and drives the App Store screenshot rig off fixture files. Launch arguments are not attacker-controlled on a non-jailbroken device. Flag it only if it can be reached WITHOUT the launch argument, or if it bypasses a camera/Photos permission prompt rather than avoiding the need for one.' },
  ],

  contextDocs: [
    'README.md',   // documents each intent's contract and the hardware constraints
    'CHANGELOG.md',
  ],
};
