# Asset and code licenses

| Asset / package | Type | Source | License | Permitted uses | Attribution required | Where used |
| --- | --- | --- | --- | --- | --- | --- |
| BIP39 English word list (`tools/sources/bip39.txt`, 2048 words; SHA-256 `2f5eed53…dbda` matches the published list) | Data (input to the generator) | github.com/bitcoin/bips, BIP-0039 | MIT (stated in BIP-0039: "This BIP falls under the MIT License") | Copy, modify, redistribute | Keep the MIT notice with the list | Source for `words.txt` (T002) |
| EFF short wordlist 1 (`tools/sources/eff_short_words.txt`, 1296 words, dice numbers dropped) | Data (input to the generator) | eff.org/dice | Creative Commons Attribution 3.0 US, as recorded in blueprint section 5 and launch blocker 8; licence text not re-fetched in this run | Reuse and adaptation with credit | Yes: credit "EFF short wordlist, CC BY 3.0 US" in Settings > Licenses (T019) | Source for `words.txt` (T002) |
| `words.txt` (1024 words, derived from the two lists above by `tools/make_wordlist.py`) | Data, shipped in DLCore | This repo | Derived work: carries the MIT and CC BY obligations above | n/a | Yes, as above | Wire format; hash pinned in `WordListTests` |
| swift-secp256k1 (P256K) 0.24.0 | https://github.com/21-DOT-DEV/swift-secp256k1 | MIT | Schnorr signatures for Nostr events (online chat) | Pinned exact version |
| Meshtastic phone API (protocol only, no code) | https://github.com/meshtastic/protobufs (GPL-3.0) | Not incorporated: DLChat's own encoder (DLCore/Meshtastic.swift) written from the public protocol description; uses only field numbers, port number and Bluetooth UUIDs | Optional Meshtastic radio carrier | Needs the owner's legal review before release; see docs/launch-blockers.md |
| Tor.framework v409.14.1 (iCepa), prebuilt static tor.xcframework | https://github.com/iCepa/Tor.framework | MIT (wrapper); bundles tor 0.4.9.14 (BSD 3-clause), OpenSSL (Apache 2.0), libevent (BSD 3-clause), liblzma (public domain / 0BSD) | Optional "Hide my internet address (Tor)" for relay traffic | Fetched by scripts/fetch-tor.sh, SHA-256 823d98fc...1b625 from iCepa's podspec; not committed |

"Publicly downloadable" is not a license.
