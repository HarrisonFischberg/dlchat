import CoreLocation
import DLCore
import SwiftUI

/// Mesh Map data: radios this phone's radio has heard, radios meshmap.net lists (downloaded on request,
/// through Tor when Tor is on), and the phone's own location to measure from. Everything stays in
/// memory and is gone when the map closes; the location is never stored or sent.
@MainActor
@Observable
final class MeshMapModel: NSObject, CLLocationManagerDelegate {
    private(set) var worldwide: [MeshNode] = []
    private(set) var loadingWorldwide = false
    private(set) var worldwideNote: String?
    private(set) var here: CLLocation?
    private(set) var locationNote: String?

    @ObservationIgnored private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        if Launch().screen == .meshmap, ProcessInfo.processInfo.arguments.contains("-seed-demo") { seedDemo() }
    }

    // MARK: Location

    var locationAllowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }
    var locationDenied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    /// Asks iOS (once) and starts updates while the map is open.
    func useLocation() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        else if locationAllowed { manager.startUpdatingLocation() }
        else { locationNote = "Location is off for DLChat. Allow it in iOS Settings > DLChat to see distances." }
    }

    func stop() { manager.stopUpdatingLocation() }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if self.locationAllowed { self.locationNote = nil; self.manager.startUpdatingLocation() }
            else if self.locationDenied { self.locationNote = "Location is off for DLChat. Allow it in iOS Settings > DLChat to see distances." }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in self.here = last }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    // MARK: Worldwide

    /// Downloads meshmap.net's list. Through Tor when Tor is on (fails closed while it starts); straight
    /// over the internet only when the person has turned Tor off.
    func loadWorldwide(online: OnlineModel) async {
        guard !loadingWorldwide else { return }
        var port: UInt16?
        if online.torOn {
            guard online.isOn else { worldwideNote = "Worldwide radios download through Tor, which runs with online chat. Turn on online chat in Settings first."; return }
            guard let torPort = online.torPort else { worldwideNote = "Waiting for Tor to connect. Try again in a moment."; return }
            port = torPort
        }
        loadingWorldwide = true
        worldwideNote = online.torOn ? "Downloading through Tor…" : "Downloading without Tor…"
        defer { loadingWorldwide = false }
        guard let data = await RelayPool.download(MeshMap.worldwideURL, socksPort: port, isolation: "meshmap", maxBytes: MeshMap.maxWorldwideBytes) else {
            worldwideNote = "Could not get the list from meshmap.net. Check the connection and try again."
            return
        }
        guard let nodes = await Task.detached(operation: { MeshMap.parseWorldwide(data) }).value else {
            worldwideNote = "meshmap.net sent something DLChat cannot read."
            return
        }
        worldwide = nodes
        worldwideNote = "\(nodes.count.formatted()) radios from meshmap.net, which collects them from radios that share over the internet."
    }

    // MARK: Measuring

    func distance(to node: MeshNode) -> Double? {
        guard let here, let lat = node.latitude, let lon = node.longitude else { return nil }
        return MeshMap.distance(fromLat: here.coordinate.latitude, lon: here.coordinate.longitude, toLat: lat, lon: lon)
    }

    func bearing(to node: MeshNode) -> Double? {
        guard let here, let lat = node.latitude, let lon = node.longitude else { return nil }
        return MeshMap.bearing(fromLat: here.coordinate.latitude, lon: here.coordinate.longitude, toLat: lat, lon: lon)
    }

    // MARK: Demo (screenshots only)

    @ObservationIgnored private(set) var demoRadio: [MeshNode] = []

    private func seedDemo() {
        let lat = 37.7749, lon = -122.4194
        here = CLLocation(latitude: lat, longitude: lon)
        let ago = { (m: Double) in Date().addingTimeInterval(-m * 60) }
        demoRadio = [
            MeshNode(num: 0xA1, longName: "Porch radio", latitude: lat + 0.008, longitude: lon + 0.009, lastHeard: ago(1), hops: 0, source: .radio),
            MeshNode(num: 0xA2, longName: "Hilltop relay", latitude: lat + 0.043, longitude: lon + 0.002, lastHeard: ago(3), hops: 1, source: .radio),
            MeshNode(num: 0xA3, longName: "K4 base", latitude: lat - 0.040, longitude: lon + 0.055, lastHeard: ago(12), hops: 2, source: .radio),
            MeshNode(num: 0x9F2C, lastHeard: ago(60), hops: 1, source: .radio),
        ]
        worldwide = [
            MeshNode(num: 0xB1, longName: "Twin Peaks", latitude: lat - 0.022, longitude: lon - 0.028, lastHeard: ago(5), model: "RAK4631", source: .worldwide),
            MeshNode(num: 0xB2, longName: "Oakland hills", latitude: 37.8044, longitude: -122.2012, lastHeard: ago(20), model: "T_ECHO", source: .worldwide),
        ]
        worldwideNote = "2 radios from meshmap.net (demo)."
    }
}

/// Mesh Map: a radar of radios around you by direction and distance, or a list. Offline except the
/// worldwide download the person asks for; no map tiles, so nothing reveals where you are looking.
struct MeshMapView: View {
    let mesh: MeshtasticModel
    let online: OnlineModel
    let done: () -> Void
    @State private var map = MeshMapModel()
    @State private var mode = 0
    @State private var showRadio = true
    @State private var showWorldwide = true
    @State private var rangeKm: Double = 5
    @Environment(\.colorSchemeContrast) private var contrast

    private static let ranges: [Double] = [1, 5, 25, 100]

    private var radioNodes: [MeshNode] { map.demoRadio.isEmpty ? Array(mesh.nodes.values) : map.demoRadio }

    private var shown: [MeshNode] {
        let all = (showRadio ? radioNodes : []) + (showWorldwide ? map.worldwide : [])
        if map.here != nil {
            return all.sorted { (map.distance(to: $0) ?? .infinity) < (map.distance(to: $1) ?? .infinity) }
        }
        return all.sorted { ($0.lastHeard ?? .distantPast) > ($1.lastHeard ?? .distantPast) }
    }

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DLSpace.md) {
                    HStack {
                        Text("Mesh map").font(.dl(.title2, .semibold)).foregroundStyle(Color.dlText)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Done", action: done).font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .frame(minWidth: DLSize.control, minHeight: DLSize.control)
                    }
                    TabSlider(selection: $mode, labels: ["Radar", "List"])
                    sources
                    location
                    if mode == 0 { radar } else { list }
                    worldwideControls
                    Text("No map pictures are downloaded, so nobody learns where you are looking. Your own radio's location sharing is off, so it is not on anyone's map.")
                        .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
                }
                .padding(DLSpace.md)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { if map.locationAllowed { map.useLocation() } }
        .onDisappear { map.stop() }
    }

    // MARK: Pieces

    private var sources: some View {
        HStack(spacing: DLSpace.xs) {
            chip("Your radio · \(radioNodes.count)", on: $showRadio, id: "meshmap-source-radio")
            chip("Worldwide · \(map.worldwide.count)", on: $showWorldwide, id: "meshmap-source-world")
        }
    }

    private func chip(_ title: String, on: Binding<Bool>, id: String) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            Text(title).font(.dl(.subheadline, .semibold))
                .foregroundStyle(on.wrappedValue ? Color.dlNight : Color.dlSoft)
                .padding(.horizontal, DLSpace.md).frame(minHeight: 44)
                .background(on.wrappedValue ? Color.dlText : Color.dlPanel, in: Capsule())
                .overlay { Capsule().stroke(contrast == .increased ? Color.dlSoft : Color.dlHairline, lineWidth: 1) }
        }
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    @ViewBuilder private var location: some View {
        if map.here == nil {
            VStack(alignment: .leading, spacing: DLSpace.xs) {
                Text(map.locationNote ?? "Distances and the radar need this phone's location. It stays on this phone, only while the map is open.")
                    .font(.dl(.subheadline)).foregroundStyle(map.locationNote == nil ? Color.dlSoft : Color.dlWarn)
                if !map.locationDenied {
                    Button("Use my location") { map.useLocation() }.buttonStyle(.dlSecondary)
                        .accessibilityIdentifier("meshmap-location")
                }
            }
        }
    }

    // MARK: Radar

    private var radar: some View {
        VStack(spacing: DLSpace.sm) {
            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let radius = size / 2 - 14
                let center = CGPoint(x: geo.size.width / 2, y: size / 2)
                ZStack {
                    ForEach(1...3, id: \.self) { ring in
                        Circle().stroke(Color.dlHairline, lineWidth: 1)
                            .frame(width: radius * 2 * CGFloat(ring) / 3, height: radius * 2 * CGFloat(ring) / 3)
                            .position(center)
                    }
                    Path { p in
                        p.move(to: CGPoint(x: center.x, y: center.y - radius)); p.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                        p.move(to: CGPoint(x: center.x - radius, y: center.y)); p.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                    }
                    .stroke(Color.dlHairline.opacity(0.6), lineWidth: 1)
                    Text("N").font(.dl(.caption, .semibold)).foregroundStyle(Color.dlSoft)
                        .position(x: center.x, y: center.y - radius - 8)
                    ForEach(1...3, id: \.self) { ring in
                        let km = rangeKm * Double(ring) / 3
                        Text(km < 1 ? String(format: "%.1f km", km) : String(format: km < 10 && km != km.rounded() ? "%.1f km" : "%.0f km", km))
                            .font(.dl(.caption2)).foregroundStyle(Color.dlSoft)
                            .position(x: center.x + radius * CGFloat(ring) / 3 - 18, y: center.y + 10)
                    }
                    Circle().fill(Color.dlText).frame(width: 12, height: 12)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                        .position(center)
                        .accessibilityLabel("You")
                    ForEach(onRadar) { node in
                        if let d = map.distance(to: node), let b = map.bearing(to: node) {
                            let r = radius * CGFloat(min(d / (rangeKm * 1000), 1))
                            let angle = (b - 90) * .pi / 180
                            Circle().fill(node.source == .radio ? Color.dlGo : Color.dlText.opacity(0.75))
                                .frame(width: 10, height: 10)
                                .frame(width: 44, height: 44)  // VoiceOver and touch need a 44pt target, not the 10pt dot
                                .contentShape(Rectangle())
                                .position(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
                                .accessibilityLabel("\(node.displayName), \(detail(node))")
                        }
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Radar, \(onRadar.count) radios within \(Int(rangeKm)) kilometres")
            .accessibilityIdentifier("meshmap-radar")

            HStack(spacing: DLSpace.xs) {
                ForEach(Self.ranges, id: \.self) { km in
                    Button { rangeKm = km } label: {
                        Text("\(Int(km)) km").font(.dl(.subheadline, .semibold))
                            .foregroundStyle(rangeKm == km ? Color.dlNight : Color.dlSoft)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(rangeKm == km ? Color.dlText : Color.dlPanel, in: Capsule())
                    }
                    .accessibilityAddTraits(rangeKm == km ? .isSelected : [])
                }
            }
            HStack(spacing: DLSpace.md) {
                legend(Color.dlGo, "Heard by your radio")
                legend(Color.dlText.opacity(0.75), "Worldwide")
            }
            let hidden = shown.filter { !$0.hasLocation }.count
            if hidden > 0 {
                Text("\(hidden) more \(hidden == 1 ? "radio shares" : "radios share") no location: see the list.")
                    .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
            }
        }
    }

    /// Radios with a location inside the chosen range, nearest 300 at most so the radar stays readable.
    private var onRadar: [MeshNode] {
        Array(shown.filter { (map.distance(to: $0) ?? .infinity) <= rangeKm * 1000 }.prefix(300))
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(text).font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
        }
    }

    // MARK: List

    @ViewBuilder private var list: some View {
        let rows = Array(shown.prefix(200))
        if rows.isEmpty {
            Text(mesh.isOn ? "No radios yet. Your radio lists others as it hears them; you can also load worldwide radios below."
                           : "Turn on the radio in Settings to see the radios it hears, or load worldwide radios below.")
                .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
        }
        LazyVStack(spacing: DLSpace.xs) {
            ForEach(rows) { node in
                HStack(spacing: DLSpace.sm) {
                    Circle().fill(node.hasLocation ? (node.source == .radio ? Color.dlGo : Color.dlText) : Color.dlEdge)
                        .frame(width: 10, height: 10).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(node.displayName).font(.dl(.body, .semibold)).foregroundStyle(Color.dlText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(detail(node)).font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, DLSpace.md).padding(.vertical, DLSpace.sm)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(Color.dlPanel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.dlHairline, lineWidth: 1) }
                .accessibilityElement(children: .combine)
            }
        }
        if shown.count > rows.count {
            Text("Showing the \(rows.count) \(map.here == nil ? "most recently heard" : "nearest") of \(shown.count.formatted()).")
                .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
        }
    }

    private func detail(_ node: MeshNode) -> String {
        var parts: [String] = []
        if let d = map.distance(to: node), let b = map.bearing(to: node) {
            let km = d / 1000
            parts.append((km < 10 ? String(format: "%.1f km", km) : "\(Int(km.rounded())) km") + " " + MeshMap.compass(b))
        } else if !node.hasLocation {
            parts.append("No location")
        }
        if let hops = node.hops { parts.append(hops == 0 ? "direct" : hops == 1 ? "1 hop" : "\(hops) hops") }
        if let heard = node.lastHeard { parts.append(heard.formatted(.relative(presentation: .named))) }
        parts.append(node.source == .radio ? "your radio" : "worldwide")
        return parts.joined(separator: " · ")
    }

    // MARK: Worldwide

    private var worldwideControls: some View {
        VStack(alignment: .leading, spacing: DLSpace.xs) {
            Text("Worldwide radios").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText).padding(.top, DLSpace.sm)
                .accessibilityAddTraits(.isHeader)
            Text(map.worldwideNote ?? "Download meshmap.net's public list of radios that share their location over the internet (about 4 MB). Through Tor when Tor is on, so meshmap.net does not see your address.")
                .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
            Button(map.loadingWorldwide ? "Downloading…" : (map.worldwide.isEmpty ? "Load worldwide radios" : "Refresh worldwide radios")) {
                Task { await map.loadWorldwide(online: online) }
            }
            .buttonStyle(.dlSecondary).disabled(map.loadingWorldwide)
            .accessibilityIdentifier("meshmap-load-world")
        }
    }
}
