# Data inventory

Planned, from `docs/blueprint.md`; verify against the build in Phase 5. Nothing is sent to the developer or any vendor. No analytics, no accounts.

| Data collected | Purpose | Collection point | Recipient / storage | Retention | Deletion mechanism |
| --- | --- | --- | --- | --- | --- |
| Secret phrase, derived keys | Encrypt and decrypt | Generated or entered in Group setup | Keychain, this device only | Until group removed | Remove group, panic wipe, duress PIN |
| Group names, room words | Organize | User entry | Encrypted store on device | Until removed | Same |
| Message text, frames, times | History, replay detection | Compose, decode | Encrypted store on device; frames leave only when the user transmits | Default 7 days, user-set | Retention purge, panic wipe |
| Drafts | Never lose input | Compose | Encrypted store on device | Until sent or cleared | Clear, panic wipe |
| Relay frames (opaque) | Forward for nearby phones | Nearby, opt-in | Encrypted store on device; forwarded to nearby phones | 24 hours | Expiry, panic wipe |
| App PIN and duress PIN hashes | Lock | Settings | Keychain, this device only | Until changed | Settings, panic wipe |
| Microphone audio | Decode tones | Listen screen, permission at first use | Memory only, not stored | Discarded after decode | Automatic |
| Camera frames | Scan QR | Scan screen, permission at first use | Memory only, not stored | Discarded | Automatic |
| Random Nearby display name | Multipeer requires a name | Nearby, opt-in | Advertised to nearby devices | Rotated per session | Automatic |
