import DLCore
import MapLibre
import SwiftUI

/// The street map behind the Mesh Map's Map view: MapLibre (open source) drawing OpenFreeMap's dark
/// OpenStreetMap style. Built only with Tor's port, and every download it makes (style, map pieces,
/// fonts, icons) goes through Tor, so the map service sees a Tor exit, never this phone. No map pieces
/// are cached on disk, so the phone keeps no record of the areas viewed. This is the only file that
/// uses MapLibre (HygieneTests).
struct MeshStreetMap: UIViewRepresentable {
    static let styleURL = URL(string: "https://tiles.openfreemap.org/styles/dark")!

    let torPort: UInt16
    let nodes: [MeshNode]
    let here: CLLocationCoordinate2D?
    let rangeMetres: Double
    let onSelect: (MeshNode) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeUIView(context: Context) -> MLNMapView {
        // Must be set before the map makes its first request.
        let config = RelayPool.configuration(socksPort: torPort, isolation: "map")
        config.httpAdditionalHeaders = ["User-Agent": "DLChat-iOS"]  // OpenFreeMap asks apps to identify themselves
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = config
        MLNOfflineStorage.shared.setMaximumAmbientCacheSize(0) { _ in }
        let map = MLNMapView(frame: .zero, styleURL: Self.styleURL)
        map.delegate = context.coordinator
        map.logoView.isHidden = true            // attribution (OpenStreetMap, OpenFreeMap) stays, as required
        map.compassViewPosition = .topRight
        map.showsUserLocation = false           // DLChat draws "You" itself; MapLibre never reads location
        map.backgroundColor = UIColor(Color.dlNight)
        map.accessibilityLabel = "Street map of radios around you"
        context.coordinator.recenter = true
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        let c = context.coordinator
        c.onSelect = onSelect
        c.nodes = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        if let old = map.annotations { map.removeAnnotations(old) }
        var pins: [MLNPointAnnotation] = nodes.compactMap { node in
            guard let lat = node.latitude, let lon = node.longitude else { return nil }
            let pin = MLNPointAnnotation()
            pin.coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            pin.title = node.displayName
            pin.subtitle = node.id
            return pin
        }
        if let here {
            let you = MLNPointAnnotation()
            you.coordinate = here
            you.title = "You"
            pins.append(you)
        }
        map.addAnnotations(pins)
        if c.recenter || c.lastRange != rangeMetres, let center = here ?? pins.first?.coordinate {
            c.recenter = false
            c.lastRange = rangeMetres
            let dLat = rangeMetres / 111_000
            let dLon = dLat / max(cos(center.latitude * .pi / 180), 0.1)
            let bounds = MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: center.latitude - dLat, longitude: center.longitude - dLon),
                                             ne: CLLocationCoordinate2D(latitude: center.latitude + dLat, longitude: center.longitude + dLon))
            map.setVisibleCoordinateBounds(bounds, animated: false)
        }
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var onSelect: (MeshNode) -> Void
        var nodes: [String: MeshNode] = [:]
        var recenter = true
        var lastRange: Double = 0
        init(onSelect: @escaping (MeshNode) -> Void) { self.onSelect = onSelect }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            let isYou = annotation.title == "You"
            let node = (annotation.subtitle ?? nil).flatMap { nodes[$0] }
            let id = isYou ? "you" : (node?.source == .radio ? "radio" : "world")
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: id) ?? {
                let v = MLNAnnotationView(reuseIdentifier: id)
                v.frame = CGRect(x: 0, y: 0, width: 44, height: 44)  // 44pt target around a small dot
                let dot = UIView(frame: CGRect(x: 15, y: 15, width: 14, height: 14))
                dot.layer.cornerRadius = 7
                dot.layer.borderWidth = 2
                dot.layer.borderColor = UIColor(Color.dlNight).cgColor
                dot.backgroundColor = isYou ? UIColor(Color.dlText) : (id == "radio" ? UIColor(Color.dlGo) : UIColor(Color.dlSoft))
                v.addSubview(dot)
                return v
            }()
            view.isAccessibilityElement = true
            view.accessibilityLabel = isYou ? "You" : node?.displayName
            view.accessibilityTraits = isYou ? [] : .button
            return view
        }

        func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {
            mapView.deselectAnnotation(annotation, animated: false)
            guard let key = annotation.subtitle ?? nil, let node = nodes[key] else { return }
            onSelect(node)
        }

        func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool { false }
    }
}
