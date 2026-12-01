import CoreLocation
import MapKit
import SwiftUI

/// Choose on map: a pin held still in the middle of the screen and the map
/// moved under it, as Google Maps and Waze choose a starting point — for
/// the card's From, which had no way to a point but typing one.
///
/// Somewhere to go is chosen on the map itself, by a hold (`RideMap`); a
/// start cannot be, since the map is busy being the ride's, so it is this
/// screen, pushed from From where?.
///
/// WHAT IT ASKS
///
/// Nothing of the website until the rider chooses: the street under the pin
/// is Apple's answer, on the phone, as a held pin's is (`Store.touched`),
/// asked once the map has stood still for `settle` — the geocoder is kept
/// to about one question a second and a map being dragged would spend it.
/// Choosing is then the one way request any choice costs.
///
/// A point chosen here is a pin, and pins join no recents: "Dropped pin" in
/// the list three times over is not a history (`Recents.add`). The pin is
/// named after its street where Apple knows one, so the card's pill reads
/// "From Narva mnt 40" rather than "From Dropped pin".
struct MapPicker: View {
    let pick: (Spot) -> Void

    @State private var position: MapCameraPosition
    @State private var centre: CLLocationCoordinate2D
    /// While the map is being moved the pin lifts and the button waits.
    @State private var moving = false
    /// The street under the pin, from Apple, and which point it is for.
    @State private var street: (key: String, text: String)?

    /// How long the map stands still before its street is asked.
    private static let settle = Duration.milliseconds(400)
    /// The middle of Tallinn, for a phone that does not know where it is.
    private static let tallinn = CLLocationCoordinate2D(latitude: 59.437, longitude: 24.7536)

    init(near: CLLocationCoordinate2D?, pick: @escaping (Spot) -> Void) {
        self.pick = pick
        let start = near ?? Self.tallinn
        _position = State(initialValue: .region(MKCoordinateRegion(center: start, latitudinalMeters: 800,
                                                                   longitudinalMeters: 800)))
        _centre = State(initialValue: start)
    }

    private var key: String { "\(Geo.round5(centre.latitude)),\(Geo.round5(centre.longitude))" }

    /// The street for the point under the pin now, or empty.
    private var here: String { street?.key == key ? street?.text ?? "" : "" }

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange(frequency: .continuous) { _ in moving = true }
        .onMapCameraChange(frequency: .onEnd) { context in
            centre = context.region.center
            moving = false
        }
        .overlay {
            // The tip of the pin on the middle of the map, lifted a little
            // while the map moves under it.
            Image(systemName: "mappin")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .shadow(color: .black.opacity(0.25), radius: moving ? 6 : 2, y: moving ? 6 : 2)
                .offset(y: moving ? -30 : -20)
                .animation(.easeOut(duration: 0.15), value: moving)
                .allowsHitTesting(false)
        }
        .safeAreaInset(edge: .bottom) { bar }
        .task(id: key) {
            try? await Task.sleep(for: Self.settle)
            guard !Task.isCancelled else { return }
            let asked = key
            let found = try? await CLGeocoder().reverseGeocodeLocation(
                CLLocation(latitude: centre.latitude, longitude: centre.longitude))
            guard !Task.isCancelled, let mark = found?.first else { return }
            let text = [mark.thoroughfare, mark.subThoroughfare].compactMap { $0 }.joined(separator: " ")
            street = (asked, text.isEmpty ? (mark.name ?? "") : text)
        }
        .navigationTitle(L.t("mapPickRow"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var bar: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(here.isEmpty ? L.t("mapPickHint") : here)
                .font(here.isEmpty ? .subheadline : .body.weight(.semibold))
                .foregroundStyle(here.isEmpty ? Theme.muted : Theme.ink)
                .lineLimit(2)
            Button {
                let lat = Geo.round5(centre.latitude), lng = Geo.round5(centre.longitude)
                let name = !here.isEmpty ? here : L.t("pinName")
                pick(Spot(id: "pin-\(lat)-\(lng)", name: name, detail: here, lat: lat, lng: lng, kind: .pin))
            } label: {
                Text(L.t("mapPickStart"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .disabled(moving)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
    }
}
