# Security Audit

- **Last audit:** 2026-12-09 (AI-assisted, Claude, iterative loop)
- **Audited commit:** 186b1e8 (pass 1 base); pass 2 re-read of changed file found nothing new
- **Result:** clean with accepted risks after 2 passes (static review only; no builds run)
- **Method:** see AUDIT-PROMPT.md template (checklist + fix-until-clean loop)

## Findings fixed
| # | Severity | Area | Summary | Fix commit |
|---|----------|------|---------|------------|
| 1 | Low | Untrusted input | Make Video intent used the caller-supplied audio filename extension verbatim in a temp path; now allow-listed | see git log |
| 2 | Low | DoS | Make Video intent accepted unbounded frame dimensions; now rejects >16384 px | see git log |
| 3 | Low | Data exposure | Intent temp audio/video were never deleted; now removed after export | see git log |
| 4 | Low | DoS | Frame cap only checked the first frame and allowed 16384x16384 px (1 GiB pixel buffer); frame count, fps (in the intent) and audio size were unbounded. Now: 1800 frames, 8192 px/side, 8192x4096 px area per frame, all frames checked, 128 MiB audio, output-size estimate cap | second audit (see git log) |
| 5 | Low | Data exposure | Earlier temp cleanup (#3) only ran on success: audio leaked on any limit/encoder error and partial mp4 stayed after a failed encode; in-app recordings left raw mp4 + mic audio in tmp forever. All paths now clean up | second audit |
| 6 | Low | Data exposure | Get Latest Captures exported private photos/videos from a locked device; now `authenticationPolicy = .requiresAuthentication` | second audit |
| 7 | Info | Test bug | Earlier fix #3 broke `testMakeDepthVideo_withAudio_passesAudioURL` (asserted the deleted file exists); fixed. Earlier fixes shipped no regression tests; added | second audit |

## Accepted risks (do not re-raise)
- No networking, accounts, credentials or entitlements exist by design; the only dependency is MillerKit 1.1.0 (owner's own package).
- ScreenshotMode launch arguments are read in Release builds; they only select bundled fixtures and need local launch control.
- (Retired) Intent frame count was previously accepted uncapped; second audit judged it a real DoS and capped it (finding #4).

## Owner action required
- None. Repo has no GitHub Actions workflows, no SECURITY.md and no Dependabot (private repo; optional).

## History
| Date | Commit | Passes | Result |
|------|--------|--------|--------|
| 2026-12-09 | 186b1e8 | 2 | clean with accepted risks |
| 2026-12-09 | second independent audit (branch sec-audit-2026-12) | see git log | 3 further Low findings + 1 test bug fixed; ScreenshotMode in Release re-reviewed and kept accepted (launch args need local launch control; no URL scheme/intent can set them) |
