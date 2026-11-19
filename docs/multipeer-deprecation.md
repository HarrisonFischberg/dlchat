# Multipeer Connectivity deprecation: DLChat is not affected

Checked 2026-11-18 against origin/main.

**DLChat does not use Multipeer Connectivity.** The "Nearby phones" feature (the only user, `NearbyLink`) was removed in commit d0e2f10 (2026-11-08). A repo-wide search for MultipeerConnectivity, MCSession, MCNearbyServiceAdvertiser, MCNearbyServiceBrowser and MCPeerID finds no source, entitlement or Info.plist use. The only hits are history in `activity.md` and `docs/`, and a banned-API string in `DLChatTests/HygieneTests.swift`, which guards against it coming back. The one `import Network` (`DLChat/Online/RelayPool.swift`) is the online relay, not peer discovery. No Multipeer deprecation warnings are possible, so no build was needed (Xcode 27.2 is installed).

## What Apple says

- Forum thread https://developer.apple.com/forums/thread/836124: an Apple engineer says Multipeer Connectivity is officially deprecated in the Xcode 27 beta (deprecated, not just discouraged), and points to the Network framework. They also say MPC was never meant for background use and that other networking APIs do not work once the app is suspended.
- TN3213, "Moving from Multipeer Connectivity to Network framework": https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework. Only the title could be retrieved, so its body is not summarized here. The forum thread does not mention TN3213.

## If Nearby ever returns

Build it on Network.framework (NWListener, NWBrowser, NWConnection over Bonjour, `includePeerToPeer`), not Multipeer. Background relay would still not work.
