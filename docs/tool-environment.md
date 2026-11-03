# Tool environment

Verified: 2026-11-02. Mode: lean. Platform profile: iPhone, native SwiftUI (Xcode 27.2, iOS 27.0 simulator "iPhone 18 Pro" booted).

| Tool | Available | Version | How verified |
| --- | --- | --- | --- |
| Replica | YES (plugin `replica-skill@replica-skill`; `replica-*` skills in session list) | plugin 1.0.0 | `installed_plugins.json`; not exercised yet (no references, so recon/entrepreneur skipped) |
| REA (MCP tools answer, not just skill installed) | YES, MCP `rea` connected | n/a | tools listed in session; NOT USED, no reference targets |
| Claude Code `/goal` | UNVERIFIED | | Check before Phase 4 relies on it |
| Ralph fresh-context shell loop | NOT YET | | Only `ralph-loop` plugin (same-context) installed; quickstart repo must be cloned in Phase 4 |
| Impeccable (`/impeccable` listed in session) | YES | 4.6.0 per tools.md (npm, checked 2026-10-17) | `/impeccable` is in the session skill list; installed at `~/projects/.claude`, so no per-project install was run |

Impeccable hooks (from `~/projects/.claude/settings.local.json`, kept): `SessionStart`, `PostToolUse` on `Edit|Write`, `Stop`. No restart was needed.

## Section F — design, accessibility, quality layer

| Skill | Available | Version / source | How verified |
| --- | --- | --- | --- |
| ui-ux-pro-max (design decisions) | YES | vendored in `~/.claude/skills` | listed in session skills; Python 3.9.6 present |
| fixing-accessibility (edit-time a11y) | YES | vendored in `~/.claude/skills` | listed in session skills |
| web-quality-audit + siblings (evidence) | N/A for this app | | Native iOS app, no rendered web pages. Native evidence comes from `ios-accessibility`, `swiftui-performance-audit`, and Simulator checks |

## Other environment

- GitHub CLI authenticated as HarrisonFischberg. No repo created yet; needs explicit approval.
- Node v24.22.0, Python 3.9.6.
- Branch: `feat/dlchat-foundation` (`propose_branch` unavailable, used `git switch -c`).

Missing tool or credential = BLOCKED, never PASS.
