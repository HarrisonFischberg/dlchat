# Apple setup for app.rarecreatures.dlchat (owner steps)

DLChat moved from the personal bundle ID `com.harrisonfischberg.dlchat` to the Rare Creatures LLC
identity `app.rarecreatures.dlchat` (2026-11-12). Do these after the developer account is converted
to an Organization for Rare Creatures LLC. The team ID stays KTV2G3Z883 through the conversion;
check it in Membership afterwards and tell Claude if it changed (it is in the Xcode project and
`Config/ExportOptions-TestFlight.plist`).

## 1. Register the new identifiers (developer.apple.com > Certificates, Identifiers & Profiles)

1. Identifiers > "+" > App IDs > App > Description `DLChat`, Bundle ID (Explicit)
   `app.rarecreatures.dlchat`. No capabilities are needed today (the entitlements file is not
   attached to the target); steps 2 and 3 only reserve the iCloud container for later. Register.
   (Xcode's automatic signing can also register the App ID on the first archive.)
2. Identifiers > "+" > iCloud Containers > Description `DLChat`, Identifier
   `iCloud.app.rarecreatures.dlchat`. Register.
3. Identifiers > `app.rarecreatures.dlchat` > iCloud > Configure > tick
   `iCloud.app.rarecreatures.dlchat` > Continue > Save.

## 2. New App Store Connect record

App names are unique in the store, and "DLChat" is held by the old record (app 6831788539).

1. App Store Connect > Apps > old DLChat > App Information: rename it (for example "DLChat Old").
2. Apps > "+" > New App: iOS, name `DLChat`, language English (U.S.), bundle ID
   `app.rarecreatures.dlchat`, SKU `dlchat`, Full Access.
3. Old record: App Information > Remove App (it was never on the App Store). Old TestFlight builds go
   with it. Its bundle ID and the old iCloud container stay in the account forever (Apple never
   deletes them) but are not shown to anyone.
4. TestFlight on the new record: recreate the external group and re-invite anyone wanted. Testers
   install DLChat fresh; nothing carries over from the old app.

## 3. First upload

`./release.sh --live` from the 1.1 line as usual. Automatic signing makes the new profiles.

## 4. Only if the iCloud mailbox is ever turned on

`CloudCarrier.isConfigured` is false and nothing uses iCloud today. If that changes: CloudKit Console
> `iCloud.app.rarecreatures.dlchat` > Schema: record type `DLFrame` with `mailbox` (String,
Queryable), `event` (Bytes), `expires` (Date/Time), Queryable index on `createdTimestamp`; Deploy
Schema Changes to Production.
