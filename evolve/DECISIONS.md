# Decisions (append only)

## 2026-11-07, cycle 001 start
- Scope: "Five now, online mode next". Cycle 001 builds five flagged improvements drawn from Signal, Session and SimpleX and writes a full online-mode design; online mode is built afterwards as its own dedicated job (it adds a network data flow, which an Evolve iteration may not).
- Online carrier: "iCloud and Public Nostr Relays. Default to Public Relays." Public Nostr relays are the default carrier; an iCloud (CloudKit) mailbox is the second option. Nostr needs a signing library (new dependency) - the owner's choice of Nostr is taken as the yes for that design; the library itself is named in the design for a final OK.

## 2026-11-07, cycle 001 close
- Owner: "Approve all five". approve: got-it-reply, backup-check, read-once, lock-now, undo-delete.
- Each flag removed in its own commit; behavior is now the default; merged into feat/dlchat-foundation (the owner's integration branch). Not pushed.
- Online mode (ONLINE_MODE.md) still waits on the owner's four decisions.
