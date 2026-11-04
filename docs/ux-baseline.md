# Expected Behaviors Baseline

Item text: `~/.claude/skills/new-app/references/ux-baseline.md`.
One row per item. N/A needs a reason; silence is not N/A. Missing rows
without a reason block Gate A.

Audit run in T020 (2026-11-03) from a code grep of `DLChat/` and prior screenshots. Platform: iPhone only, iOS 17+, portrait only, dark only (`DESIGN.md` line 94), no network, no accounts.

| Item | Status (present / missing / N/A) | Reason | Evidence (file:line or screenshot) |
| --- | --- | --- | --- |
| Drag-to-reorder for orderable lists | missing | Groups have a `sortIndex` but no way to reorder them in the UI; the list is short (a few groups) | `Vault/GroupBook.swift:11` (field only); no `onMove` in `DLChat/` |
| Long-press context menu on items | missing | Messages offer a "Copy text" button instead; no `contextMenu` on messages or groups | `Screens/ReceiveView.swift:135`; no `contextMenu` in `DLChat/` |
| Swipe actions on rows | missing | History rows have no swipe delete; deletion is by retention purge or wipe only | `Screens/HistoryView.swift`; no `swipeActions` in `DLChat/` |
| Pull-to-refresh | N/A | No remote data; the app has no network | `HygieneTests` network scan |
| Pinch / double-tap zoom | N/A | No photos, maps or canvases; QR codes are shown large and fixed, and the camera scanner is full screen | `Screens/QRView.swift`, `t013-qr.png` |
| Text fields: keyboard dismiss, Return, keyboard type, autofill | present | `scrollDismissesKeyboard`, `submitLabel`, `asciiCapable` for words, `numberPad` for PINs, autofill off (`textContentType(.none)`) and autocorrect off by design | `ReceiveView.swift:36-38,78`; `SafetyView.swift:64,71`; `GroupSetupView.swift:50,72-94`; `HistoryView.swift:37-38,63` |
| Undo instead of confirm for destructive actions | missing | Wipe is hold-to-confirm (irreversible, so a confirm gesture is correct), but the PIN removal and retention change have no undo toast. Remove PIN has no confirmation either | `Components.swift:104-130` (hold); `SafetyView.swift:41` |
| Autosave drafts | present | Draft survives kill and relaunch, stored in the sealed store | T008 acceptance; `Vault/ComposeModel.swift`; activity T008 |
| Shake / Cmd-Z undo and redo | missing | Entry has its own Undo button for the last word, no system shake undo or redo | `ReceiveView.swift:59`; `PracticeView.swift:180` |
| Designed loading, empty, error and offline states | present (partly) | Offline is the normal state (no network). Empty states exist for Receive and Export; errors are shown for bad checksum, wrong key and repair. No skeletons, because nothing loads from remote; sealed-store reads are local and quick. Denied microphone and camera screens exist in code only, not seen in screenshots | `t009-receive-empty.png`; `SettingsView.swift` (empty export); activity T016 "Not verified" |
| Optimistic UI with rollback | N/A | No remote actions to fail; local writes happen before the UI moves on | No network code |
| Haptics on meaningful events only | present | Used for wipe warning, wrong PIN, tone sent, QR scanned, group created, phrase QR hold; none on taps or typing | `Components.swift:124`; `LockView.swift:68,71`; `TonesView.swift:103`; `QRView.swift:75,118`; `GroupSetupView.swift:161`; `RootView.swift:160` |
| Buttons show pressed, disabled and in-progress states; no double-submit | present (partly) | Pressed state (spring scale) and disabled states exist; there is no in-progress state because actions are instant. Double-submit guard on send not separately tested | `Components.swift:21`; `ReceiveView.swift:59` |
| Search on collections over ~15 items | present | History is searchable | `HistoryView.swift:59` |
| Sort and filter, choice remembered | missing | History is newest first only; rooms filter by room but the choice is not stored. Settings has no sort setting (noted in T019) | `GroupBook.swift:127`; `HistoryView.swift` |
| Back swipe works; deep links; state restoration | present (partly) | Sheets and navigation use system back and dismiss; no URL scheme or `onOpenURL`, so no deep links; drafts and groups restore after relaunch, but the open screen does not (it opens on the main screen; the lock screen then asks for the PIN) | Grep: no `onOpenURL`, no `SceneStorage` in `DLChat/` |
| Keyboard shortcuts and menu-bar commands | N/A | iPhone only, portrait only (`TARGETED_DEVICE_FAMILY = 1`) | `project.pbxproj` build settings |
| Share sheet, copy, export | present | ShareLink for text export; Copy text uses a local-only expiring pasteboard; QR for messages and phrase | `SettingsView.swift:46`; `Shared/Hygiene.swift:10`; `ReceiveView.swift:135` |
| Dark mode | present (dark only) | Dark appearance is forced on purpose for night use; light theme is a recorded later decision, so system light mode is not followed | `DESIGN.md` line 94; `.preferredColorScheme(.dark)` on every screen |
| Dynamic Type | present | System text styles; checked at accessibility-extra-extra-large on Compose, Receive, Tones, Listen, Nearby, Practice, Settings. Top bar crowding at AXXL is a known issue | `t019-settings-axxl.png`, `t018-practice-axxl.png`, `t016-tones-axxl.png`; launch blocker 15 |
| Reduce Motion | present (partly) | The hold-to-wipe ring respects it; other animations are short springs of 0.2 s | `Components.swift:106,117`; `QRView.swift:81` |
| High contrast | missing | No `colorSchemeContrast` handling; relies on the fixed palette ratios in the design doc | Grep: no `colorSchemeContrast` in `DLChat/` |
| VoiceOver labels | present (partly) | Icon controls, tiles, progress and keypad are labelled; the duress flag has an accessibility action. No device VoiceOver pass done | Source lines in `compliance-checklist.md` row 13; `RootView.swift:179` |
| 44pt minimum targets | present | `DLSize.control` frames on bars; main buttons 72pt high | `SafetyView.swift:22`; `SettingsView.swift:22,116`; `DESIGN.md` line 156 |
| Every gesture has a non-gesture alternative | present (partly) | Hold-to-wipe has a VoiceOver alternative (T011). The hidden duress press has only a VoiceOver action (blocker 10); Hold to show phrase QR has a label but no tap alternative | `Components.swift:129`; `RootView.swift:179`; `QRView.swift:77`; launch blocker 10 |
| Safe areas, landscape, iPad, locale | present (partly) | Portrait iPhone only by design, so landscape and iPad are N/A. Safe areas respected in screenshots. English only in v1 (PRD non-goals), so locale and units do not apply to text; times use the system format | `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone`; `prd.md` non-goals |
| Notifications opt-in in context | N/A | The app sends no notifications and requests no notification permission | Grep: no `UNUserNotificationCenter` in `DLChat/` |
| Settings: export, account deletion, privacy controls | present | Export as text, hold-to-wipe, retention, privacy and terms documents. No account deletion because no accounts exist (stated in Settings) | `SettingsView.swift`; `t019-settings.png` |
| Animations 150-300 ms, interruptible, spring | present | 0.2 s springs and ease-outs | `Components.swift:21`; `QRView.swift:81` |
| Onboarding skippable, under 3 screens | present | No onboarding; first run shows the practice drill option and the single radio-rules notice, which can be declined. First-run value comes before any sign-up (none exists) | `Shared/RadioNotice.swift`; T018 UI tests |
| Sensible defaults, remember last choices | present (partly) | Retention default 7 days and stored; nearby off by default. Whether the last-used group is reselected and the word count (10, 15, 20) for a new group are not remembered or not verified | `docs/data-inventory.md`; `GroupSetupView.swift` |

## Summary

31 rows. present: 11 (dark mode is counted as present with a deliberate dark-only choice). present (partly): 8. missing: 7. N/A: 5 (pull-to-refresh, zoom, optimistic UI, keyboard shortcuts, notifications). Missing items to decide before Gate A: reorder groups, context menu, swipe actions, undo for removals, shake undo, sort and filter memory, high contrast, deep links.
