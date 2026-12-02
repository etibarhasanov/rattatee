import CoreLocation

/// How much of the town a ride went round: the area inside its outermost
/// points, for the ride page's **Area**. The owner's sum, asked for on
/// 2026-12-02 as a fun number: join every point, drop the ones that sit
/// inside, and measure what the points left on the outside enclose — the
/// convex hull, and the shoelace formula over its corners.
///
/// It is the stretch of town a ride reached around, not the ground under
/// the wheels: a ride out along one road and back along it encloses next to
/// nothing, and a ride out to Pirita and back by another way encloses
/// everything between the two. That was shown on the mockup and is the
/// number wanted.
///
/// Worked out on the phone from the points it already holds, every time the
/// page is drawn — a sort and a walk over a few thousand points — so it asks
/// the website nothing and reads no row. It counts the riding only: a walk
/// or a train set aside (`Ride.aside`) is not in `points`, and so not in the
/// shape. The ends are the phone's whole ride, as the page's map is.
struct Area {
    /// The outside corners, in order round the shape, for the map.
    let corners: [CLLocationCoordinate2D]
    /// Square metres inside them.
    let squareMetres: Double

    /// Nil for a ride whose points enclose nothing: under three, or all
    /// on one line.
    init?(_ points: [Point]) {
        guard points.count > 2 else { return nil }
        // Flat metres round the ride's middle latitude, the approximation
        // `Geo.metres` uses; across a town it is exact to well under a
        // percent.
        let mid = points.reduce(0) { $0 + $1.lat } / Double(points.count)
        let east = Geo.degree * cos(mid * Double.pi / 180)
        let flat = points.map { (x: $0.lng * east, y: $0.lat * Geo.degree, at: $0.coordinate) }

        let hull = Self.hull(flat)
        guard hull.count > 2 else { return nil }
        var twice = 0.0
        for i in hull.indices {
            let a = hull[i], b = hull[(i + 1) % hull.count]
            twice += a.x * b.y - b.x * a.y
        }
        let area = abs(twice) / 2
        guard area > 0 else { return nil }
        corners = hull.map { $0.at }
        squareMetres = area
    }

    /// The outside points in order round them — Andrew's monotone chain:
    /// sorted left to right, the lower edge and then the upper, each
    /// dropping a point the moment the turn to the next one goes the wrong
    /// way, which is a point that sits inside.
    private static func hull<P>(_ points: [(x: Double, y: Double, at: P)]) -> [(x: Double, y: Double, at: P)] {
        let sorted = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        func turn(_ o: (x: Double, y: Double, at: P), _ a: (x: Double, y: Double, at: P),
                  _ b: (x: Double, y: Double, at: P)) -> Double {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var lower: [(x: Double, y: Double, at: P)] = []
        for p in sorted {
            while lower.count > 1 && turn(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        var upper: [(x: Double, y: Double, at: P)] = []
        for p in sorted.reversed() {
            while upper.count > 1 && turn(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        return Array(lower.dropLast()) + Array(upper.dropLast())
    }

    /// "12,340 m²" under a tenth of a square kilometre, "6.08 km²" from it.
    var text: String {
        squareMetres < 100_000
            ? "\(Int((squareMetres / 10).rounded() * 10).formatted()) m²"
            : String(format: "%.2f km²", squareMetres / 1_000_000)
    }
}
