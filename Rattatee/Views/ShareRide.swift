import MapKit
import Photos
import SwiftUI

/// A ride as a picture to post: the owner's ask of 2026-12-02, "like
/// Strava's", with the app's name and its bike on it and no link, since the
/// app has none to give yet.
///
/// FOUR STYLES, SWIPED BETWEEN
///
/// The share screen shows four pictures of the same ride, one at a time,
/// and the rider swipes to the one they want, as Strava's does. The owner
/// chose all four from the mockup:
///
/// - **Colour**: the shape and four numbers in white on the rider's own
///   colour (Account's Style).
/// - **Dark**: the distance large, the shape small beside the other three,
///   on the night ground of that colour.
/// - **Sticker**: no ground at all — a PNG that is see-through but for the
///   line and the numbers, to lay over a photo in an Instagram story. White
///   with a soft shadow so it reads on a light photo too.
/// - **Map**: the ride over a real map (MKMapSnapshotter), the area shaded,
///   as the ride's page draws it, and the numbers under it.
///
/// Each is 360 × 450 points drawn at three times, 1080 × 1350 — the 4:5 an
/// Instagram post shows whole — and written as a PNG, which is what keeps
/// the sticker see-through. **Save to Photos** adds the one on screen to the
/// library; **Share…** opens the phone's own menu with it and a line of
/// text, so every app the phone has is offered and none is written in here.
///
/// THE DOORS NEVER LEAVE THE PHONE
///
/// A picture is posted to strangers, so it shows the ride as the website
/// is sent it: `ends` cut off the start and the finish (`Geo.trim`), the
/// cut the ride was sent with or, for one not sent yet, the most there is.
/// The shape, the area on the picture and the map's frame are all of what
/// is left; the distance, the time and the average are the whole ride's, as
/// numbers say nothing of where anybody lives.
///
/// LATEST RIDE ONLY, FOR NOW
///
/// The owner's word: only the most recent ride has the buttons —
/// `RideView.shareable`. Nothing here asks the website anything; the map
/// is Apple's, asked once each time the screen opens.
enum ShareStyle: Int, CaseIterable, Identifiable {
    case colour, dark, sticker, map
    var id: Int { rawValue }
}

/// What every style prints, worked out once.
struct ShareFacts {
    let title: String
    let date: String
    let distance: String
    let km: String
    let time: String
    let average: String
    let area: String?
    /// The trimmed riding, split where it jumps (`Geo.gap`).
    let runs: [[CLLocationCoordinate2D]]
    let hull: [CLLocationCoordinate2D]

    init(ride: Ride, points: [Point]) {
        title = ride.title
        date = L.date(ride.started)
        distance = L.distance(ride.metres)
        km = String(format: "%.1f", ride.metres / 1000)
        time = L.clock(ride.ridden())
        average = ride.average.map { String(format: "%.1f km/h", $0) } ?? "–"
        let area = Area(points)
        self.area = area?.text
        hull = area?.corners ?? []
        var runs: [[CLLocationCoordinate2D]] = []
        var run: [CLLocationCoordinate2D] = []
        var last: Point?
        for p in points {
            if let last, Geo.metres(last, p) > Geo.gap, !run.isEmpty {
                runs.append(run)
                run = []
            }
            run.append(p.coordinate)
            last = p
        }
        if run.count > 1 { runs.append(run) }
        self.runs = runs
    }
}

// MARK: The share screen

struct ShareRideSheet: View {
    let ride: Ride
    let points: [Point]
    @Environment(\.dismiss) private var dismiss

    @State private var style: ShareStyle = .colour
    @State private var snapshot: MKMapSnapshotter.Snapshot?
    /// Each style's PNG, written once the screen has opened.
    @State private var files: [ShareStyle: URL] = [:]
    @State private var saved: ShareStyle?
    @State private var failed = false

    private var facts: ShareFacts { ShareFacts(ride: ride, points: points) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TabView(selection: $style) {
                    ForEach(ShareStyle.allCases) { s in
                        preview(s).tag(s).padding(.bottom, 36)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))

                Text(failed ? L.t("rideShareFailed") : L.t("rideShareSwipe"))
                    .font(.footnote)
                    .foregroundStyle(failed ? Theme.bad : Theme.muted)
                    .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    Button {
                        save(style)
                    } label: {
                        Label(saved == style ? L.t("rideShareSaved") : L.t("rideShareSave"),
                              systemImage: saved == style ? "checkmark" : "square.and.arrow.down")
                    }
                    .buttonStyle(.bigQuiet)
                    .disabled(files[style] == nil || saved == style)

                    if let file = files[style] {
                        ShareLink(item: file, message: Text(L.t("rideShareMessage")),
                                  preview: SharePreview(facts.title, image: Image(uiImage: UIImage(contentsOfFile: file.path) ?? UIImage()))) {
                            Label(L.t("rideShareSend"), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.big)
                    } else {
                        Button {} label: { ProgressView().tint(Theme.onAccent) }
                            .buttonStyle(.big)
                            .disabled(true)
                    }
                }
            }
            .padding(16)
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle(L.t("rideShare"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(L.t("close")) { dismiss() } }
            }
        }
        .task { await prepare() }
    }

    /// One style at the size of the screen. The sticker is shown over the
    /// ink so its white can be seen; the ink is not in the picture.
    private func preview(_ s: ShareStyle) -> some View {
        GeometryReader { box in
            let scale = min(box.size.width / ShareCard.size.width, box.size.height / ShareCard.size.height)
            ShareCard(style: s, facts: facts, snapshot: snapshot)
                .background(s == .sticker ? Theme.ink.opacity(0.85) : .clear,
                            in: RoundedRectangle(cornerRadius: 18))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .scaleEffect(scale)
                .frame(width: ShareCard.size.width * scale, height: ShareCard.size.height * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The map for its style, then every style written to a PNG.
    @MainActor
    private func prepare() async {
        snapshot = await Self.map(facts)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("share", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for s in ShareStyle.allCases {
            let renderer = ImageRenderer(content: ShareCard(style: s, facts: facts, snapshot: snapshot)
                .environment(\.colorScheme, .light))
            renderer.scale = 3
            renderer.isOpaque = s != .sticker
            guard let data = renderer.uiImage?.pngData() else { continue }
            let file = folder.appendingPathComponent("Rattatee-\(ride.id)-\(s.rawValue).png")
            if (try? data.write(to: file)) != nil { files[s] = file }
        }
    }

    /// Apple's map round the trimmed ride, light, with no places on it.
    private static func map(_ facts: ShareFacts) async -> MKMapSnapshotter.Snapshot? {
        let all = facts.runs.flatMap { $0 }
        guard !all.isEmpty else { return nil }
        var rect = all.reduce(MKMapRect.null) { box, c in
            box.union(MKMapRect(origin: MKMapPoint(c), size: MKMapSize(width: 1, height: 1)))
        }
        rect = rect.insetBy(dx: -max(rect.width * 0.15, 300), dy: -max(rect.height * 0.15, 300))
        let options = MKMapSnapshotter.Options()
        options.mapRect = rect
        options.size = ShareCard.mapSize
        options.scale = 3
        options.pointOfInterestFilter = .excludingAll
        options.traitCollection = UITraitCollection(userInterfaceStyle: .light)
        return try? await MKMapSnapshotter(options: options).start()
    }

    /// Adds the PNG itself, so the sticker stays see-through in Photos.
    private func save(_ s: ShareStyle) {
        guard let file = files[s], let data = try? Data(contentsOf: file) else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in failed = true }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            } completionHandler: { ok, _ in
                Task { @MainActor in
                    if ok { saved = s; failed = false } else { failed = true }
                }
            }
        }
    }
}

// MARK: The picture

struct ShareCard: View {
    let style: ShareStyle
    let facts: ShareFacts
    let snapshot: MKMapSnapshotter.Snapshot?

    static let size = CGSize(width: 360, height: 450)
    static let mapSize = CGSize(width: 360, height: 230)

    private var day: Palette { Palette.of(StyleStore.shared.hue, dark: false) }
    private var night: Palette { Palette.of(StyleStore.shared.hue, dark: true) }

    var body: some View {
        Group {
            switch style {
            case .colour: colour
            case .dark: dark
            case .sticker: sticker
            case .map: map
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    private var colour: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(.white)
            RideShape(facts: facts, fill: .white.opacity(0.14), edge: .white.opacity(0.55), line: .white, width: 4)
                .frame(height: 210).padding(.vertical, 10)
            numbers(.white)
            Spacer(minLength: 0)
            brand(.white)
        }
        .padding(22)
        .background(Color(UIColor(hex: day.accent)))
    }

    private var dark: some View {
        let ink = Color(UIColor(hex: night.ink)), accent = Color(UIColor(hex: night.accent))
        return VStack(alignment: .leading, spacing: 0) {
            Text("\(facts.date) · \(facts.title)").font(.system(size: 13)).foregroundStyle(ink.opacity(0.8)).lineLimit(1)
            Text(facts.km).font(.system(size: 64, weight: .heavy)).monospacedDigit().foregroundStyle(ink)
                .padding(.top, 16)
            Text(L.t("rideShareKm").uppercased()).font(.system(size: 12)).foregroundStyle(ink.opacity(0.6))
            HStack(alignment: .bottom, spacing: 16) {
                RideShape(facts: facts, fill: accent.opacity(0.16), edge: accent.opacity(0.6), line: accent, width: 3.5)
                    .frame(width: 150, height: 150)
                VStack(alignment: .leading, spacing: 10) {
                    figure(facts.time, L.t("statRidingTime"), ink)
                    if let area = facts.area { figure(area, L.t("statArea"), ink) }
                    figure(facts.average, L.t("statAverage"), ink)
                }
            }
            .padding(.top, 16)
            Spacer(minLength: 0)
            brand(accent)
        }
        .padding(22)
        .background(Color(UIColor(hex: night.paper)))
    }

    private var sticker: some View {
        VStack(alignment: .leading, spacing: 0) {
            RideShape(facts: facts, fill: .white.opacity(0.18), edge: .white, line: .white, width: 5, halo: true)
                .frame(height: 250).padding(.top, 8).padding(.bottom, 18)
            numbers(.white)
            Spacer(minLength: 0)
            brand(.white)
        }
        .padding(22)
        .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
    }

    private var map: some View {
        let ink = Color(UIColor(hex: day.ink)), accent = Color(UIColor(hex: day.accent))
        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let snapshot {
                    Image(uiImage: snapshot.image).resizable()
                } else {
                    Color(UIColor(hex: day.wash))
                }
                RideShape(facts: facts, fill: accent.opacity(0.16), edge: accent,
                          line: Color(UIColor(hex: day.here)), width: 4, place: onMap)
            }
            .frame(width: Self.mapSize.width, height: Self.mapSize.height)
            .clipped()
            VStack(alignment: .leading, spacing: 0) {
                heading(ink)
                numbers(ink).padding(.top, 10)
                Spacer(minLength: 0)
                brand(accent)
            }
            .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 18)
        }
        .background(Color(UIColor(hex: day.paper)))
    }

    /// Where a point is on the map's picture, or nil before it has come.
    private var onMap: ((CLLocationCoordinate2D) -> CGPoint)? {
        guard let snapshot else { return nil }
        return { snapshot.point(for: $0) }
    }

    private func heading(_ colour: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(facts.title).font(.system(size: 22, weight: .bold)).lineLimit(1)
            Text(facts.date).font(.system(size: 13)).opacity(0.8)
        }
        .foregroundStyle(colour)
    }

    private func numbers(_ colour: Color) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
            GridRow {
                figure(facts.distance, L.t("statDistance"), colour)
                figure(facts.time, L.t("statRidingTime"), colour)
            }
            GridRow {
                figure(facts.average, L.t("statAverage"), colour)
                if let area = facts.area {
                    figure(area, L.t("statArea"), colour)
                } else {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                }
            }
        }
    }

    private func figure(_ value: String, _ label: String, _ colour: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 22, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label.uppercased()).font(.system(size: 11)).opacity(0.75)
        }
        .foregroundStyle(colour)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func brand(_ colour: Color) -> some View {
        HStack(spacing: 8) {
            BikeMark().frame(width: 44, height: 30)
            Text("Rattatee").font(.system(size: 17, weight: .heavy)).foregroundStyle(colour)
        }
    }
}

/// The trimmed ride and the area round it, fitted to the space it is given
/// on a flat earth, or placed by `place` on a map.
struct RideShape: View {
    let facts: ShareFacts
    let fill: Color
    let edge: Color
    let line: Color
    let width: CGFloat
    var halo = false
    var place: ((CLLocationCoordinate2D) -> CGPoint)?

    var body: some View {
        Canvas { ctx, size in
            let at = place ?? Self.fit(facts.runs.flatMap { $0 } + facts.hull, into: size, pad: 8)
            if facts.hull.count > 2 {
                var shape = Path()
                shape.addLines(facts.hull.map(at))
                shape.closeSubpath()
                ctx.fill(shape, with: .color(fill))
                ctx.stroke(shape, with: .color(edge), lineWidth: 1.5)
            }
            for run in facts.runs where run.count > 1 {
                var path = Path()
                path.addLines(run.map(at))
                if halo {
                    ctx.stroke(path, with: .color(.black.opacity(0.3)),
                               style: StrokeStyle(lineWidth: width + 4, lineCap: .round, lineJoin: .round))
                }
                ctx.stroke(path, with: .color(line), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// Flat metres east and north, scaled to fit the box with north up.
    static func fit(_ all: [CLLocationCoordinate2D], into size: CGSize, pad: CGFloat) -> (CLLocationCoordinate2D) -> CGPoint {
        guard let first = all.first else { return { _ in .zero } }
        let east = cos(first.latitude * .pi / 180)
        let xs = all.map { $0.longitude * east }, ys = all.map { $0.latitude }
        let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
        let w = max(x1 - x0, 1e-9), h = max(y1 - y0, 1e-9)
        let scale = min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h)
        let ox = (size.width - w * scale) / 2, oy = (size.height - h * scale) / 2
        return { c in
            CGPoint(x: ox + (c.longitude * east - x0) * scale, y: size.height - oy - (c.latitude - y0) * scale)
        }
    }
}

/// The bike off the app icon (`docs/icon.html`) without the flag behind it:
/// the blue frame, black fork and bar, the red mudguard, in the icon's own
/// white outline — drawn here rather than kept as a picture, so it is the
/// same at any size. Its coordinates are the icon's, in the box round the
/// bike there.
struct BikeMark: View {
    private static let box = CGRect(x: 15, y: 395, width: 900, height: 600)
    private static let black = Color(UIColor(hex: 0x1D1A1C))
    private static let blue = Color(UIColor(hex: 0x3B7FD6))
    private static let red = Color(UIColor(hex: 0xE8322F))
    private static let grey = Color(UIColor(hex: 0x8F99A3))

    private enum Mark {
        case ring(CGPoint, CGFloat, CGFloat, Color)
        case line([CGPoint], CGFloat, Color)
        case shape(Path, Color)
    }

    private static let marks: [Mark] = {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        var guard_ = Path()
        guard_.addLines([p(560, 700), p(775, 528), p(782, 540), p(585, 712)])
        guard_.closeSubpath()
        var saddle = Path()
        saddle.move(to: p(545, 478))
        saddle.addQuadCurve(to: p(662, 470), control: p(600, 455))
        saddle.addQuadCurve(to: p(600, 494), control: p(640, 496))
        saddle.addQuadCurve(to: p(545, 478), control: p(565, 494))
        var hubs = Path()
        hubs.addEllipse(in: CGRect(x: 188, y: 798, width: 24, height: 24))
        hubs.addEllipse(in: CGRect(x: 703, y: 798, width: 24, height: 24))
        return [
            .ring(p(200, 810), 172, 34, black), .ring(p(715, 810), 172, 34, black),
            .shape(guard_, red),
            .line([p(520, 812), p(715, 810), p(588, 572)], 22, blue),
            .line([p(312, 598), p(520, 812), p(588, 572)], 26, blue),
            .line([p(335, 548), p(588, 572)], 24, blue),
            .line([p(335, 548), p(312, 600)], 30, blue),
            .line([p(312, 598), p(200, 810)], 20, black),
            .line([p(588, 572), p(600, 492)], 18, black),
            .line([p(333, 550), p(338, 500), p(304, 446)], 20, black),
            .line([p(304, 446), p(310, 412)], 30, black),
            .shape(saddle, black),
            .ring(p(520, 812), 34, 12, black),
            .line([p(520, 812), p(480, 850)], 14, black),
            .shape(hubs, black)
        ]
    }()

    var body: some View {
        Canvas { ctx, size in
            let scale = min(size.width / Self.box.width, size.height / Self.box.height)
            ctx.translateBy(x: (size.width - Self.box.width * scale) / 2, y: (size.height - Self.box.height * scale) / 2)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -Self.box.minX, y: -Self.box.minY)
            let round = { (w: CGFloat) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }
            // The icon's outline: everything once in white, 9 wider each side.
            for pass in 0..<2 {
                let outline = pass == 0
                for mark in Self.marks {
                    switch mark {
                    case let .ring(c, r, w, colour):
                        let path = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                        ctx.stroke(path, with: .color(outline ? .white : colour), style: round(outline ? w + 18 : w))
                    case let .line(points, w, colour):
                        var path = Path()
                        path.addLines(points)
                        ctx.stroke(path, with: .color(outline ? .white : colour), style: round(outline ? w + 18 : w))
                    case let .shape(path, colour):
                        if outline {
                            ctx.stroke(path, with: .color(.white), style: round(18))
                        }
                        ctx.fill(path, with: .color(outline ? .white : colour))
                    }
                }
            }
            // The rims and spokes, outside the outline, as on the icon.
            for x in [200.0, 715.0] {
                ctx.stroke(Path(ellipseIn: CGRect(x: x - 150, y: 660, width: 300, height: 300)),
                           with: .color(Self.grey), lineWidth: 7)
                var spokes = Path()
                spokes.move(to: CGPoint(x: x, y: 662)); spokes.addLine(to: CGPoint(x: x, y: 958))
                spokes.move(to: CGPoint(x: x - 148, y: 810)); spokes.addLine(to: CGPoint(x: x + 148, y: 810))
                spokes.move(to: CGPoint(x: x - 105, y: 705)); spokes.addLine(to: CGPoint(x: x + 105, y: 915))
                spokes.move(to: CGPoint(x: x - 105, y: 915)); spokes.addLine(to: CGPoint(x: x + 105, y: 705))
                ctx.stroke(spokes, with: .color(Self.grey.opacity(0.7)), lineWidth: 2.5)
            }
        }
    }
}
