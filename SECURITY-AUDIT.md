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

## Accepted risks (do not re-raise)
- No networking, accounts, credentials or entitlements exist by design; the only dependency is MillerKit 1.1.0 (owner's own package).
- ScreenshotMode launch arguments are read in Release builds; they only select bundled fixtures and need local launch control.
- Frame-count of the Make Video intent is not capped (user's own Shortcuts input).

## Owner action required
- None. Repo has no GitHub Actions workflows, no SECURITY.md and no Dependabot (private repo; optional).

## History
| Date | Commit | Passes | Result |
|------|--------|--------|--------|
| 2026-12-09 | 186b1e8 | 2 | clean with accepted risks |
