# Activity log

## 2026-11-02 — scaffold

- Created project skeleton under the `new-app` skill.
- Next: Phase 0 intake and tool-environment verification.

## 2026-11-02 — Phase 2 and 3 (Opus, lean)

- No references: REA, Replica recon and entrepreneur NOT APPLICABLE; Phase 2B skipped.
- Measured word lists and message lengths with `tools/wordlist_analysis.py`; read FCC and Apple text.
- Wrote `docs/blueprint.md`, `prd.md`, data inventory; blockers 5-8 added.
- Owner approved blueprint and PRD with all recommended decisions. No app code written. Next: Phase 3B design directions (Sonnet).

## 2026-11-02 — Phase 3B (Sonnet)

- Created DLChat.xcodeproj (synchronized groups, iOS 17, no dependencies). Build and `SmokeTests` pass on iPhone 18 Pro simulator.
- Built concepts A Night Watch, B Logbook, C Console under DLChat/Concepts; 12 screenshots in docs/design/screenshots.
- Fixed after first capture: decode result hidden behind the tab bar in A and C; uneven phrase rows in B.
- Impeccable shape/critique/audit not run (lean). Waiting on owner pick.

## 2026-11-02 — Phase 3C (Sonnet)

- Owner picked C Console. Deleted A and B. DESIGN.md written; Tokens and Components in DLChat/Design.
- Critique run once (24/40); P1/P2 fixed: Receive entry field, big mode buttons, no lock icon, plainer labels, field edges, hold-to-wipe, large-text stacking, keyboard collapse.
- Not verified: VoiceOver, hold-to-wipe, suggestion strip, Reduce Motion. See docs/design/system.md.
- Next: Phase 4 task T001 and onward (needs Ralph setup, /goal check).

## 2026-11-02 — T001 (Phase 4, Ralph loop plus supervised finish)

- Loop run 1, iteration 1: created `Packages/DLCore` and linked it into the app, `xcodebuild test` passed, but `swift test` was refused (headless approval), so no commit. Stall stop fired. Cost: 53 s.
- Loop run 2, iteration 1 (after allowing `cd` and rewording the prompt): every Bash call refused, including `git`; no commit. Stall stop fired again. Cost: 34 s. Third approved iteration NOT spent.
- Finished by hand in the main session: `swift test --package-path Packages/DLCore` 1 test passed; `xcodebuild test` (DLChat scheme, iPhone 18 Pro) TEST SUCCEEDED; grep for URLSession, NWConnection, CFStream finds nothing. Reviewed the pbxproj diff (adds local package reference only).
- Not done: a launch screenshot for T001 (the app is the existing Console screens, not empty).
- Open problem: the headless loop cannot run Bash even with `--allowedTools`. Cause not found. See below.
- Cause of the loop stalls found: the owner's user-level rtk hook rewrites commands so allowed patterns never match. Fix: `--setting-sources project` (probed with git status and swift test). Loop script updated.
- T002 acceptance split: the owner read-aloud pass is launch blocker 9, not a task criterion.
