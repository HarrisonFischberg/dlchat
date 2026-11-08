# Data inventory

Checked against the built app in T026 (2026-11-04), by reading code. Nothing is sent to the developer or any vendor. No analytics, no accounts, no network APIs (`HygieneTests` scan). No vendors or SDKs.

"Sealed store" is one file, ChaCha-Poly sealed, excluded from backup, with its key in the Keychain (`Vault/Vault.swift`). "Wipe" means the hold-to-wipe button (Settings, Safety, lock screen, Tones, QR, Nearby, Teleprompter), the duress PIN, and removing a group where the row says so. Wipe deletes the files and drops the key; it cannot rule out forensic recovery of traces from phone storage.

| Data | Purpose | Collection point | Storage | Retention | Deletion mechanism |
| --- | --- | --- | --- | --- | --- |
| Secret phrase and master key, per group | Encrypt and decrypt | Generated or entered in Group setup | Keychain, `WhenUnlockedThisDeviceOnly` | Until the group is removed | Remove group (Group list), wipe |
| Store key | Seals the store file | First launch | Keychain, this device only | Until wipe | Wipe |
| Group list, names, room words, active group, order | Organize | User entry | Sealed store | Until removed | Remove group (names and messages), wipe |
| Received messages, frames, send times, pressure mark | History, replay detection | Decode screen | Sealed store | Retention setting (default 7 days; off keeps none) | Retention purge, delete one message (History), remove group, wipe |
| Drafts, per group | Never lose input | Compose | Sealed store | Until sent or cleared | Clear, remove group, wipe |
| Retention setting | Purge schedule | Settings, History | Sealed store | Until changed | Wipe |
| Relay frames (opaque) | Forward for nearby phones | Nearby, opt-in | Sealed store; forwarded to nearby phones | 24 hours, at most 4 hops | Expiry, wipe |
| App PIN and duress PIN (salted hashes) | Lock | Safety sheet | Keychain, this device only | Until changed | Remove PIN, wipe |
| Wrong-PIN record: tries, last-try time, wait length, uptime | Delay guessing | Lock screen | Keychain, this device only | Until a correct PIN or wipe | Correct PIN, wipe |
| Group invite link (`dlchat://join?name=…#phrase`): the phrase and group name | Invite someone to a group | Create screen: QR code (always shown) and, if the person chooses, "Send invite by message" through the iOS share sheet | Not stored by DLChat. If shared by message, the receiving app (Messages or other) keeps a copy, including in its iCloud sync and backups. Owner decision 2026-11-06, with an on-screen warning | Whatever the receiving app keeps | Delete the message in that app; DLChat cannot reach it |
| Picture invite (PNG): group phrase and name sealed with ChaChaPoly under a 4-, 5- or 6-word password (PBKDF2-SHA256, 600,000 rounds, random 8-byte salt; the count is not stored), carried as stars in a painted night scene derived from a one-way hash of the phrase | Invite someone without the phrase readable in transit | Create screen and group details, "Make a picture invite"; shared through the iOS share sheet. Imported on Join through the system photo picker (only the chosen picture reaches the app; no photo-library permission) | A temporary PNG (file protection on) while the invite screen is open, deleted when it closes. Wherever the person sends it keeps a copy: encrypted, useless without the password. The password is shown on screen and never stored or sent | Deleted when the invite screen closes; copies elsewhere are the person's to delete |
| Nearby on/off (`relayOn`) | Remember the choice | Settings, Nearby | UserDefaults, this app only, unencrypted | Until turned off | Turning off, wipe |
| Radio notice seen (`radioNoticeSeen`) | Show the notice once | First radio use | UserDefaults, this app only, unencrypted | Until wipe | Wipe |
| Copied text (message or word groups) | User copies to paste elsewhere | Copy buttons | System pasteboard, local-only, expires after 60 s | 60 s | Expiry; wipe clears it if it still holds text this app copied. The app keeps only a SHA-256 digest in memory to recognize it |
| Exported messages (plain text) | User shares history | Settings > Export, share sheet | Wherever the user sends it; not encrypted | Outside the app's control | Not erased by retention or wipe; Settings says so. Phrases are never included |
| Microphone audio | Decode tones | Listen screen, permission at first use | Memory only | Discarded after decode | Automatic |
| Camera frames | Scan QR | Scan screen, permission at first use | Memory only | Discarded | Automatic |
| Random Nearby display name | Multipeer requires a name | Nearby, opt-in | Advertised to nearby devices | Rotated per session | Automatic |
| Screenshots in the app switcher | None (hygiene) | Backgrounding | A cover hides the screen | None kept | Automatic |
| **Online chat (vendor: public Nostr relays, default wss://relay.damus.io, wss://nos.lol, wss://relay.primal.net; editable)** Sealed frame wrapped again under a group key, padded to a size bucket, in a kind-1059 event signed by a throwaway key, addressed to a daily-rotating group mailbox key; plus this phone's IP address and connection timing, which every relay sees | Send and receive messages over the internet | Chat tab, after the person says yes once ("Turn on online chat"); Settings > Online chat | On the relays, which DLChat does not control | Asked to delete after 14 days (NIP-40 expiration); relays may ignore it | Cannot be recalled once sent; wipe stops sending and forgets the relay settings |
| Sent messages (chat) | Show your side of the conversation | Chat tab send | Sealed store on this phone, same as received messages, excluded from backup | Same retention setting as received messages | Wipe, retention, group removal |
| Online settings (on/off, relay list, last sync time) | Remember the choice and where to read from | Chat tab question, Settings | UserDefaults (no message content) | Until changed | Wipe clears them |

Not stored: logs of phrases or messages, device identifiers, location, contacts. Not verified on a device: the console output during use (owner test).
