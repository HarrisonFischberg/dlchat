import SwiftUI

/// Nearby phones: off by default, with the cost of turning it on stated first. Wipe stays one shield tap away.
struct NearbyView: View {
    let nearby: NearbyModel
    let compose: ComposeModel
    let lock: AppLock
    let wipe: () -> Bool
    let done: () -> Void
    @State private var safety = false
    @State private var sent = false

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            VStack(spacing: DLSpace.md) {
                HStack {
                    Text("Nearby phones").font(.dl(.title2, .bold)).foregroundStyle(Color.dlText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    SafetyButton { safety = true }
                    Button("Close", action: done).font(.dl(.headline)).foregroundStyle(Color.dlText)
                        .lineLimit(1).fixedSize().frame(minHeight: DLSize.control)
                        .accessibilityIdentifier("nearby-close")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: DLSpace.md) {
                        Toggle(isOn: Binding(get: { nearby.isOn }, set: { nearby.setOn($0); sent = false })) {
                            Text("Use Nearby").font(.dl(.headline)).foregroundStyle(Color.dlText)
                        }
                        .frame(minHeight: DLSize.control).accessibilityIdentifier("nearby-toggle")
                        Text("Off by default. While on, your phone announces itself to other phones within about 30 metres, so anyone scanning can tell a DLChat phone is here. It works only with the app open, and stops when you leave it.")
                            .font(.dl(.body)).foregroundStyle(Color.dlSoft)
                        if nearby.isOn { status }
                        Text("Your phone also holds sealed messages from other groups for 24 hours and passes them on. It cannot read them. Wipe erases them.")
                            .font(.footnote).foregroundStyle(Color.dlSoft)
                    }
                }
                if nearby.isOn {
                    Button(sent ? "Sent again" : "Send my message to nearby phones") {
                        if let wire = compose.prepareNearby() { nearby.send(wire); sent = true }
                    }
                    .buttonStyle(.dlPrimary).disabled(compose.count == 0 || compose.group == nil)
                    .accessibilityIdentifier("nearby-send")
                }
            }
            .padding(DLSpace.md)
        }
        .sheet(isPresented: $safety) { SafetyView(lock: lock, wipe: { let ok = wipe(); if ok { done() }; return ok }) { safety = false } }
    }

    @ViewBuilder private var status: some View {
        VStack(alignment: .leading, spacing: DLSpace.xs) {
            Text(nearby.peers == 0 ? "Looking for phones" : nearby.peers == 1 ? "1 phone connected" : "\(nearby.peers) phones connected")
                .font(.dl(.title3, .bold)).foregroundStyle(nearby.peers == 0 ? Color.dlSoft : Color.dlGo)
                .accessibilityIdentifier("nearby-status")
            Text(nearby.held == 0 ? "Holding no messages" : nearby.held == 1 ? "Holding 1 message to pass on" : "Holding \(nearby.held) messages to pass on")
                .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DLSpace.md).background(Color.dlPanel, in: RoundedRectangle.panel())
        .accessibilityElement(children: .combine)
    }
}
