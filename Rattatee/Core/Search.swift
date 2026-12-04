import CoreLocation
import Foundation

/// Somewhere to ride to: a place off the website's search, a street off its
/// geocoder, something Google Maps was asked for, or a point on the map — a
/// place Apple's map names, tapped, or anywhere at all, held.
struct Spot: Identifiable, Equatable, Codable {
    /// Written to the phone by name (`Recents`): a case renamed is a place
    /// somebody chose that no longer reads back.
    enum Kind: String, Codable {
        /// On the Tallinn Tastebuds map: `map: true` in a row of /api/places.
        case mine
        /// One of the city's other venues, out of the same search.
        case place
        /// A street, an address or a district, from /api/geocode.
        case street
        /// What Google Maps just answered with, through /api/lookup.
        case google
        /// A place Apple's map names, tapped, that the website does not know.
        case apple
        /// Anywhere at all on the map, held: a dropped pin.
        case pin
    }

    let id: String
    let name: String
    /// The address, and what kind of place it is where the site says. A pin
    /// learns its address a moment after it is dropped.
    var detail: String
    let lat: Double
    let lng: Double
    let kind: Kind

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

/// Which way a way bends at a corner: the website's own nine words, under
/// `steps` in /api/route. Each is one recording in `Voice/`, so a word the
/// website adds later is one this build does not know, and it is left out
/// rather than guessed at.
///
/// `tunnel` is one of the website's words and not a corner: where the way
/// goes into a tunnel, said so a rider in a pocket knows the dark ahead is
/// the way.
///
/// And `train`, which is not one of the website's words but this app's: the
/// corner where a way by train leaves the bike — the station — made here
/// out of the train in /api/v1/route's `trains`. The row shows which
/// train, and the voice says "Take the train" (`Guide.board`).
enum Turn: String {
    case left, right, straight, around, roundabout, arrive, tunnel, train
    case keepLeft = "keep-left"
    case keepRight = "keep-right"

    /// The arrow in the row.
    var symbol: String {
        switch self {
        case .left: return "arrow.turn.up.left"
        case .right: return "arrow.turn.up.right"
        case .keepLeft: return "arrow.up.left"
        case .keepRight: return "arrow.up.right"
        case .straight: return "arrow.up"
        case .around: return "arrow.uturn.down"
        case .roundabout: return "arrow.triangle.2.circlepath"
        case .arrive: return "flag.checkered"
        case .tunnel: return "arrow.up"
        case .train: return "tram.fill"
        }
    }

    /// Whether it is a corner the rider is told to take: one that riding
    /// straight on would miss. Not "Go straight", arriving, a tunnel or a
    /// station.
    var corner: Bool {
        switch self {
        case .left, .right, .keepLeft, .keepRight, .around, .roundabout: return true
        case .straight, .arrive, .tunnel, .train: return false
        }
    }
}

/// One corner of a way: which way it bends, the street it is onto, the exit
/// of a roundabout where the router counted one (nought where it did not),
/// and how far along the way's own line the corner is. A train's corner
/// also carries which train, when and to where, for its words.
struct Step: Equatable {
    let turn: Turn
    let name: String
    let exit: Int
    let along: Double
    var train: [String: String] = [:]

    /// What the row says, and what is said aloud where there is no
    /// recording. Key by key, so the strings check in CI sees each.
    var words: String {
        switch turn {
        case .left: return L.t("turnLeft")
        case .right: return L.t("turnRight")
        case .keepLeft: return L.t("turnKeepLeft")
        case .keepRight: return L.t("turnKeepRight")
        case .straight: return L.t("turnStraight")
        case .around: return L.t("turnAround")
        case .roundabout: return exit > 0 ? L.t("turnRoundaboutExit", ["n": "\(exit)"]) : L.t("turnRoundabout")
        case .arrive: return L.t("turnArrive")
        case .tunnel: return L.t("turnTunnel")
        case .train: return L.t("turnTrain", train)
        }
    }

    /// What is said aloud where there is no recording: the row's words, and
    /// for a train where it is going as well, which the row leaves to the
    /// line over it (`TrainLine`).
    var said: String {
        turn == .train ? Train.sentence(train) : words
    }
}

/// A suggested way by bike, from /api/route.
struct Way: Equatable {
    let metres: Double
    let seconds: Int
    let line: [CLLocationCoordinate2D]
    /// Where it turns, in the order the corners come. Empty for a way the
    /// website answered before it sent any, which is then a line and silent.
    var steps: [Step] = []
    /// Where it is a way by train: what the card and the map say of it.
    /// Nil for a way that is all bike, which is nearly every one.
    var train: Train?
    /// What kind of way it is, where the website says. It says one thing
    /// now: `ridden: true` on the way people have ridden and held their
    /// pace on, which it puts first. The other four are `style`, a name the
    /// website gave every way for a day from 2026-11-19 and then took back.
    /// Nil for a way with no name, which is every way but a ridden one.
    var style: Style?
    /// Found under the owner's rules though the rider keeps off something
    /// else: the website could not keep theirs — a ride between cities, a
    /// new way mid-ride, BRouter resting, or a website from before it
    /// learnt them. The card says so (`WayRules`).
    var usual = false

    enum Style: String { case ridden, fastest, safest, quietest, shortest }

    /// About how long it takes, in whole minutes and never none: what the
    /// card's row and the buttons say.
    var minutes: Int { Self.minutes(Double(seconds)) }

    static func minutes(_ seconds: Double) -> Int { max(1, Int((seconds / 60).rounded())) }

    /// Further than this from the line is not on it: the turns stop, and
    /// `Store.follow` says the rider is off the way and, if they stay off,
    /// finds a new one.
    static let astray: Double = 60
    /// Further than this from the line, and nearer than `astray`, the row
    /// points the rider back to it (`JoinRow`) in place of the corner. Past
    /// the twenty metres a fix wanders in the Old Town, so a rider on the
    /// street the line is drawn down is not told to join it.
    static let join: Double = 25

    /// Where a point is on the way: how far along the line the nearest spot
    /// on it is, how far off the point is from that spot, and the spot. Measured to
    /// the segments and not the vertices, because a straight street is two
    /// vertices however long it is.
    ///
    /// In flat metres around each segment, on `Geo.metres`' own earth, so
    /// `along` is the line's own length up to the spot wherever on it the
    /// point is, and agrees with `length(of:)`. Until 2026-11-25 the whole
    /// line was laid flat around the point, which is good to centimetres
    /// across a city and was fifty metres out at the far end of a train to
    /// Keila.
    func place(of here: CLLocationCoordinate2D) -> (along: Double, off: Double, at: CLLocationCoordinate2D) {
        guard line.count > 1 else { return (0, .infinity, here) }
        var best = (along: 0.0, off: Double.infinity, at: here)
        var run = 0.0
        for i in 1..<line.count {
            let a = line[i - 1], b = line[i]
            let east = Geo.degree * cos((a.latitude + b.latitude) / 2 * .pi / 180)
            let dx = (b.longitude - a.longitude) * east, dy = (b.latitude - a.latitude) * Geo.degree
            let hx = (here.longitude - a.longitude) * east, hy = (here.latitude - a.latitude) * Geo.degree
            let length = (dx * dx + dy * dy).squareRoot()
            let t = length > 0 ? min(1, max(0, (hx * dx + hy * dy) / (length * length))) : 0
            let ox = hx - t * dx, oy = hy - t * dy
            let off = (ox * ox + oy * oy).squareRoot()
            if off < best.off {
                best = (run + t * length, off,
                        CLLocationCoordinate2D(latitude: a.latitude + t * (b.latitude - a.latitude),
                                               longitude: a.longitude + t * (b.longitude - a.longitude)))
            }
            run += length
        }
        return best
    }

    /// How long a line is, every step of it counted. Not `Geo.length`, which
    /// is a ride's and leaves out any step past `Geo.gap` as a walk or a
    /// lost signal: a railway is drawn with a point at each bend, a
    /// kilometre apart on a straight, and measured that way the 7.8 km of
    /// rail from Tallinn to Nõmme came to 4.0.
    static func length(of line: [CLLocationCoordinate2D]) -> Double {
        guard line.count > 1 else { return 0 }
        return (1..<line.count).reduce(0.0) { $0 + Geo.metres(line[$1 - 1], line[$1]) }
    }

    /// The corner coming up from a point, and how far along the way it is —
    /// or nothing off the way, past the last corner, or on a way with none.
    ///
    /// A corner is behind the rider only once they are further past it than
    /// they are off the line. The nearest spot on the line to a rider beside
    /// a corner is often on the street after it, and until 2026-11-30 that
    /// was the corner done: the owner, coming up Tatari a few dozen metres short
    /// of the line, where the way turns left along Vabaduse väljak, was
    /// shown "120 m, turn right" — the corner after — with the left still to
    /// make. Now the left is the corner, at no metres, until they are on the
    /// line past it, and it is said if it was not.
    func next(from here: CLLocationCoordinate2D) -> (step: Step, metres: Double)? {
        guard !steps.isEmpty else { return nil }
        let spot = place(of: here)
        guard spot.off <= Self.astray,
              let step = steps.first(where: { $0.along > spot.along - spot.off }) else { return nil }
        return (step, max(0, step.along - spot.along))
    }

    /// Whether the way turns within `reach` of a spot `along` it: a corner
    /// the rider was told to take (`Turn.corner`). A rider riding away from
    /// the way there has missed the turn or declined it; anywhere else they
    /// have turned off a way that goes straight on (`Store.follow`). A way
    /// the website sent no corners for turns anywhere, for all this knows.
    func turns(near along: Double, within reach: Double) -> Bool {
        steps.isEmpty || steps.contains { $0.turn.corner && abs($0.along - along) <= reach }
    }

    /// One of the website's steps, placed on this way's line.
    func step(_ raw: [String: Any]) -> Step? {
        guard let word = raw["turn"] as? String, let turn = Turn(rawValue: word),
              let at = raw["at"] as? [Double], at.count > 1 else { return nil }
        let spot = place(of: CLLocationCoordinate2D(latitude: at[0], longitude: at[1]))
        guard spot.off <= Self.astray else { return nil }
        return Step(turn: turn, name: raw["name"] as? String ?? "", exit: raw["exit"] as? Int ?? 0, along: spot.along)
    }

    static func == (a: Way, b: Way) -> Bool {
        a.metres == b.metres && a.seconds == b.seconds && a.line.count == b.line.count && a.steps == b.steps
            && a.train == b.train
    }

    /// How much of the way is left from a point: from the point to the
    /// nearest spot on the line, and the line from there to its end. Until
    /// 2026-11-25 it was from the nearest vertex, which on a railway drawn
    /// a point a kilometre could be half a kilometre out.
    func left(from here: CLLocationCoordinate2D) -> Double {
        guard line.count > 1 else { return 0 }
        let spot = place(of: here)
        return spot.off + max(0, Self.length(of: line) - spot.along)
    }
}

/// A way by train, out of /api/v1/route's `trains`: ride to a station, the
/// train with the bike on it, ride on. The way's `line` is all three end to
/// end, so how much is left, the turns and being off the way all work along
/// it as along any way; this is what is said and drawn differently.
struct Train: Equatable {
    /// Which train, from and to which station, when it leaves and when it
    /// gets in, and when to set off to catch it — the clock in Tallinn, as
    /// the website says it. `until` is empty from an answer without one.
    let name: String
    let from: String
    let to: String
    let at: String
    let until: String
    let leave: String
    /// Where the train itself is going — the website's `headsign`, the word
    /// on the platform's board and on the front of the train. It is rarely
    /// where the rider gets off: the RE33 ridden two stops to Ülemiste says
    /// Narva. Empty from a website that does not say.
    var toward = ""
    /// The legs in order, to draw: a ride as any way, the rail orange. And
    /// how long each ride takes, in whole minutes, for the card's row: nil
    /// for the rail, and for a ride the website gave no time for.
    let legs: [(bike: Bool, line: [CLLocationCoordinate2D], minutes: Int?)]
    /// Where along the way's line the rail runs. A point kept there would
    /// be the train's, not the bike's, and `Store.add` keeps none.
    let rail: ClosedRange<Double>

    /// The two stations, where the rail begins and where it ends: what the
    /// map names (`StationView` in RideMap.swift).
    var stations: [(name: String, at: CLLocationCoordinate2D)] {
        guard let track = legs.first(where: { !$0.bike })?.line, let first = track.first, let last = track.last else {
            return []
        }
        return [(name: from, at: first), (name: to, at: last)].filter { !$0.name.isEmpty }
    }

    /// Where the rail begins: the station the train leaves from, where the
    /// way waits for the rider to find it (`Store.platform`).
    var boards: CLLocationCoordinate2D? { legs.first(where: { !$0.bike })?.line.first }

    /// The moment the train leaves: `at` on Tallinn's clock, on whichever
    /// day puts it nearest the moment given, since the website says a time
    /// and no date and a train a little after midnight is asked for before
    /// it. Nil where `at` is not a clock time.
    func leaves(near now: Date) -> Date? {
        let clock = at.split(separator: ":").compactMap { Int($0) }
        guard clock.count == 2, let tallinn = TimeZone(identifier: "Europe/Tallinn") else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tallinn
        guard let day = calendar.date(bySettingHour: clock[0], minute: clock[1], second: 0, of: now) else { return nil }
        let apart = day.timeIntervalSince(now)
        return abs(apart) <= 12 * 3600 ? day : day.addingTimeInterval(apart > 0 ? -86_400 : 86_400)
    }

    /// The train as its own front says it, "RE33 Narva": the line and where
    /// it is going, which is the sign to follow at the station. What the
    /// orange pill reads wherever it is drawn.
    var sign: String {
        [name, toward].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "17:34 Kitseküla → 17:39 Tallinn": the train alone, each time beside
    /// its station. A website that does not say when it gets in leaves that
    /// one time out.
    var journey: String {
        [[at, from], [until, to]]
            .map { $0.filter { !$0.isEmpty }.joined(separator: " ") }
            .joined(separator: " → ")
    }

    /// The gaps of the train's sentences, as `Step.train` carries them.
    var gaps: [String: String] {
        ["line": name, "at": at, "to": to, "toward": toward]
    }

    /// The train as a sentence, for the voice and for VoiceOver: with where
    /// it is going, unless the website did not say or it is the very
    /// station the rider gets off at, which would only say it twice.
    static func sentence(_ gaps: [String: String]) -> String {
        let toward = gaps["toward"] ?? ""
        return toward.isEmpty || toward == gaps["to"] ? L.t("turnTrain", gaps) : L.t("turnTrainToward", gaps)
    }

    /// When the rider is at the door: `leave` and the way's minutes on —
    /// the very minutes the card says beside it, so the two agree. Nil
    /// where `leave` is not a clock time.
    func arrive(after minutes: Int) -> String? {
        let clock = leave.split(separator: ":").compactMap { Int($0) }
        guard clock.count == 2 else { return nil }
        let then = (clock[0] * 60 + clock[1] + minutes) % 1440
        return String(format: "%02d:%02d", then / 60, then % 60)
    }

    static func == (a: Train, b: Train) -> Bool {
        a.name == b.name && a.at == b.at && a.from == b.from && a.to == b.to
    }
}

/// Where the rider is going, if they said: the place, and the way there once
/// the site has answered with one.
struct Goal: Equatable {
    enum Finding: Equatable { case looking, found(Way), missing }
    var spot: Spot
    /// The way the rider is going by: the one chosen of `ways`.
    var way: Finding = .looking
    /// Every way the website answered, its first first: up to five, and
    /// mostly one. More than one is a choice on the card.
    var ways: [Way] = []
    /// Which of `ways` is chosen.
    var chosen = 0
    /// Whether the rider has left the way, and how: nil while they are on
    /// it. `Store.follow` keeps it.
    var lost: Lost?
    /// What `Store.follow` remembers between points about the way being
    /// ridden: where along it the last point was, how far of it has been
    /// ridden backwards in a row, and how many points in a row were off it.
    /// Started again with every new way.
    var along = 0.0
    var back = 0.0
    var astray = 0
    /// The last few points followed, each by how far the ride was and how
    /// far from the way, and how many of them in a row were plainly going
    /// away from it: `Store.leaving`. Started again with every new way.
    var trail: [Trace] = []
    var leaving = 0
    /// How much of the way being followed the rider has ridden, in metres,
    /// since it became the way; and how many new ways in a row the app
    /// asked for them and they left before `Store.followFor` of that. The
    /// first is started again with every new way and the second is not: it
    /// is what makes the next new way quiet and later — FEWER NEW WAYS, AND
    /// FEWER WORDS in Store.swift.
    var followed = 0.0
    var unridden = 0
    /// And how many fixes in a row the way was not followed by — too
    /// unsure, too fast, or on a train — were plainly far from it:
    /// `Store.note`.
    var adrift = 0
    /// Got onto a train or into a car since the last new way was asked: the
    /// next is asked with no heading, since the way the train went says
    /// nothing of the way the rider will. Cleared once a new way is asked,
    /// or the rider is on the way again (CARRIED, NOT RIDDEN in Store.swift).
    var alighted = false
    /// At the station of a way by train, looking for the platform: the way
    /// waits, and the row says which train to take (`Store.platform`).
    var atStation = false
    /// Where along the way the rider is on the train of a way by train,
    /// from the last fix placed on its rail: what the row counts down to
    /// the station to get off at. Nil off the rail, and cleared by the
    /// first point ridden after it (`Store.follow`).
    var railAlong: Double?
    /// When the website was last asked for a new way off this one, answered
    /// or not: it is not asked again sooner than `Store.rerouteEvery`. Kept
    /// through every new way, since the wait is between two questions and
    /// not about either way.
    var asked: Date?
    /// After a new way off the old one, while its others are still a choice:
    /// how far the ride was, in metres, when it opened. Nil the rest of the
    /// time, which is before a ride, after the choice is made, and whenever
    /// the website answered one way. `Store.pick` keeps it.
    var picking: Double?
    /// Which of `ways` the rider has been on alone — on it and off every
    /// other — and for how many points in a row, while `picking`.
    var aloneOn: Int?
    var alonePoints = 0
    /// Where the way sets off, where the rider chose somewhere other than
    /// where the phone is, and when: the card's From and When (A PLAN FOR
    /// LATER, below). Nil is from here, and now.
    var from: Spot?
    var when: When?

    /// Whether the ways on the card are a plan rather than the ride about
    /// to start: from somewhere else, or at another time.
    var planned: Bool { from != nil || when != nil }
}

/// A PLAN FOR LATER
///
/// The way by train hangs on the timetable, and a rider deciding tonight
/// how to get to Tartu tomorrow wants tomorrow's train, from the station
/// they will set off from — not the one leaving now from the sofa. So the
/// card before a ride carries From and When, as the website's Directions
/// panel does, at the owner's word on 2026-11-29: From is where the phone
/// is until the rider picks somewhere in the same search as Where to?, and
/// When is Leave now until they pick Leave at or Arrive by, a day of the
/// next fortnight and a time on Tallinn's clock.
///
/// /api/v1/route by bike takes `at=YYYY-MM-DDTHH:MM` and `arrive=1` and
/// picks the train against that moment — the first that leaves after it, or
/// the last that still gets there by it. The ways by bike do not change
/// with the hour; the router has no traffic. A plan is one request a
/// choice, as a place picked is.
///
/// A plan is to look at. Go rides from where the rider is, now: it asks
/// the way again that way and starts (`Store.go`), and every new way asked
/// mid-ride is from here and now as it always was. And a plan is asked
/// with no cookie: a way asked from somewhere else would otherwise move the
/// website's last-seen pin for the site's own account, which reads `from`
/// as where its rider is (`functions/api/_seen.js` there).
struct When: Equatable {
    /// Arrive by, rather than leave at.
    var arrive: Bool
    var at: Date

    /// How far ahead the website plans: WHEN_AHEAD in its route.js, past
    /// which it refuses with `bad-time`.
    static let ahead = 14

    static let tallinn: TimeZone = TimeZone(identifier: "Europe/Tallinn") ?? .current

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tallinn
        return c
    }

    /// `at` as the website reads it: the wall clock in Tallinn.
    var query: String {
        let c = Self.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        return String(format: "%04d-%02d-%02dT%02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }

    /// "18:30", on Tallinn's clock.
    var clock: String {
        let c = Self.calendar.dateComponents([.hour, .minute], from: at)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// Today, Tomorrow, or the day's own short name and date.
    var day: String {
        let c = Self.calendar
        if c.isDateInToday(at) { return L.t("whenToday") }
        if c.isDateInTomorrow(at) { return L.t("whenTomorrow") }
        let f = DateFormatter()
        f.timeZone = Self.tallinn
        f.locale = Locale(identifier: L.lang)
        f.setLocalizedDateFormatFromTemplate("EEEMMMd")
        return f.string(from: at)
    }

    /// The When button, set: "Leave at 18:30 · Tomorrow".
    var label: String {
        let gaps = ["time": clock, "day": day]
        return arrive ? L.t("whenArriveBy", gaps) : L.t("whenLeaveAt", gaps)
    }
}

/// One point followed, as `Store.leaving` and `Store.beside` read it: how
/// far the ride was when it was kept, how far from the way it is, and how
/// far along the way the nearest spot on it is, all in metres.
struct Trace: Equatable {
    let ridden: Double
    let off: Double
    var along = 0.0
}

/// The rider has left the way to `Goal`, in one of two ways, and the row on
/// the riding screen says which in place of the next turn.
///
/// What is said aloud is what the rider can do something about. Turned
/// round along the way, "Going the wrong way" is said at once, since
/// turning back is theirs to do. Off the way there is nothing to do but
/// ride, so nothing is said until the app asks the website for a new way
/// from where the rider is, setting off the way they are riding — by itself
/// and with no button, since the phone is in a pocket — and then it says
/// "Rerouting" (`Guide.rerouting`). That is the owner's word on 2026-11-28:
/// "You're off the way" was said so early, and said of what? A rider told
/// they are off the way and then left with the old one has been told
/// nothing; a rider being given a new way needs to be told that. Until then
/// it was the other way round, the warning spoken two points off the way
/// and the new way arriving half a minute later with no word.
///
/// When it is asked is `Store.follow`'s to say: at once for a rider plainly
/// riding away, never for one on the next street over going the same way,
/// and after `Store.lostSeconds` of riding for one who is neither. Until it
/// is, and wherever the app holds back — beside the way, near the place,
/// after new ways nobody rode — the row is an arrow with a button, *New
/// way*, for the rider who is looking (`AwayRow`). Where the website has more
/// than one new way, all of them are offered, quietly, and the one the
/// rider rides on is the one they get: `Goal.picking`. Where it has none,
/// "You're off the way" is what is left to say, once, and the row says it
/// will be tried again.
///
/// On a train or in a car it is the same row with how far, and no more:
/// nothing is said, and no new way is asked until the rider is riding
/// again (`Store.note`).
struct Lost: Equatable {
    enum Kind: Equatable { case off, back }
    var kind: Kind
    /// How long the rider has ridden since they left the way, in seconds:
    /// the time between the points kept since, but for a leg spent standing
    /// (`Timeline.still`). Ridden and not on the clock, because a stop off
    /// the way is a shop or a door, and not somebody riding somewhere else.
    var seconds = 0.0
    /// How far from the way the rider is, for "80 m from it".
    var metres: Double
    /// Asking the website for a new way right now.
    var finding = false
    /// The last time it was asked and answered nothing, which the row then
    /// says. When it is asked again is `Goal.asked`'s to say.
    var failed: Date?
    /// The row points at the place itself rather than back to the way:
    /// the rider is nearly there, or has left two new ways in a row and is
    /// plainly going their own (`Store.follow`).
    var toPlace = false
}

/// Search and go, on the website's own search.
///
/// Nothing here is Rattatee's. The places are `GET /api/places?q=`, the one
/// search of the city the website's find bar and the map app use; the streets
/// are `GET /api/geocode?q=` with `near`; the way and its turns are `GET /api/v1/route` with `mode=bike`,
/// or `GET /api/route` where that does not answer;
/// and what none of them knows is `POST /api/lookup`, the website's **Look
/// for it on Google Maps**, offered from five letters as it is there. A place
/// Google answers with is kept by the site, so the next search finds it
/// without the button — for this app, the map app and the website alike.
///
/// All of it needs a connection and none of it is needed to record: a search
/// that fails says so and Start still works.
enum Search {
    /// The fewest letters worth asking the website — one or two are
    /// answered by the phone alone, from where the rider has been and its
    /// copy of the places, which is a request saved at every search — and
    /// the fewest before Google is offered, the website's five.
    static let shortest = 3
    static let googleFrom = 5
    /// The most rows Where to? lists, at the owner's word on 2026-12-02:
    /// "kopli" listed every restaurant on Kopli street before anything
    /// called Kopli, and a list past the keyboard is not read.
    static let most = 7

    /// How a row's name matches what was typed, folded as the website folds
    /// its roll: 0 the name exactly, 1 a name starting with it, and nil for
    /// any other — a name that only holds it somewhere is not listed. The
    /// owner's rule on 2026-12-02: "kopli" is the places and the streets
    /// whose names start with those letters — Kopli, Kopli Köök, Kopli
    /// liinid — and not the restaurants whose address is on Kopli street,
    /// which the website's search finds, as it finds a place by its kind
    /// and its kitchen: right for its find bar, and wrong for somewhere to
    /// ride to.
    static func rank(_ spot: Spot, _ q: String) -> Int? {
        let name = Venues.fold(spot.name), typed = Venues.fold(q)
        guard !typed.isEmpty, name.hasPrefix(typed) else { return nil }
        return name == typed ? 0 : 1
    }

    struct Failed: Error {}

    private static func rows(_ path: String, _ query: [String: String], signed: Bool = true) async throws -> Any {
        try JSONSerialization.jsonObject(with: try await API.data(path, query, signed: signed))
    }

    private static func spot(_ row: [String: Any], kind: Spot.Kind? = nil) -> Spot? {
        guard let id = row["id"] as? String, let name = row["name"] as? String,
              let lat = row["lat"] as? Double, let lng = row["lng"] as? Double else { return nil }
        let parts = [row["address"] as? String, row["category"] as? String].compactMap { $0 }.filter { !$0.isEmpty }
        // "Masina 20, 10144 Tallinn" reads better without the postcode and
        // the city every result shares.
        let detail = parts.map { $0.replacingOccurrences(of: #", \d{5} Tallinn$"#, with: "", options: .regularExpression) }
            .joined(separator: " · ")
        return Spot(id: id, name: name, detail: detail, lat: lat, lng: lng,
                    kind: kind ?? ((row["map"] as? Bool ?? false) ? .mine : .place))
    }

    /// The website's places for these letters, nearest first where it knows
    /// where the rider is. Twenty, though `most` are listed: the sheet keeps
    /// only those named what was typed, and the website searches a copy in
    /// memory, so a longer answer reads no rows.
    static func places(_ q: String, near: CLLocationCoordinate2D?) async throws -> [Spot] {
        var query = ["q": q, "limit": "20"]
        if let near { query["near"] = "\(Geo.round5(near.latitude)),\(Geo.round5(near.longitude))" }
        guard let list = try await rows("api/places", query) as? [[String: Any]] else { throw Failed() }
        return list.compactMap { spot($0) }
    }

    /// Streets, addresses and districts for these letters — anywhere in
    /// Estonia, nearest first, where the phone knows where the rider is, and
    /// Tallinn's where it does not. `near` goes to one decimal, about ten
    /// kilometres, which is all the website uses of it: finer would tell it
    /// where somebody is standing for nothing, and would make every rider's
    /// request a different address, so none was answered from its cache.
    static func streets(_ q: String, near: CLLocationCoordinate2D?) async throws -> [Spot] {
        var query = ["q": q]
        if let near {
            query["near"] = "\((near.latitude * 10).rounded() / 10),\((near.longitude * 10).rounded() / 10)"
        }
        guard let object = try await rows("api/geocode", query) as? [String: Any],
              let list = object["results"] as? [[String: Any]] else { throw Failed() }
        return list.enumerated().compactMap { i, row in
            guard let lat = row["lat"] as? Double, let lng = row["lng"] as? Double,
                  let label = row["label"] as? String else { return nil }
            return Spot(id: "street-\(i)-\(lat)-\(lng)", name: label, detail: row["where"] as? String ?? "",
                        lat: lat, lng: lng, kind: .street)
        }
    }

    /// Whether Look for it on Google Maps can be offered at all. Asked once
    /// a launch, and only when somebody has typed enough letters for the
    /// button: most searches end at the second or third.
    @MainActor private static var ready: Bool?

    @MainActor
    static func googleReady() async -> Bool {
        if let ready { return ready }
        guard let object = try? await rows("api/lookup", [:]) as? [String: Any] else { return false }
        let answer = object["ready"] as? Bool ?? false
        ready = answer
        return answer
    }

    enum Looked {
        case found([Spot])
        /// Google has nothing in Tallinn for it.
        case nothing
        /// The day's budget is gone, or Google did not answer.
        case resting
        /// The site has no key: the button goes away.
        case off
    }

    static func google(_ q: String) async -> Looked {
        guard let object = try? await API.postObject("api/lookup", ["q": q]) else { return .resting }
        if object["ok"] as? Bool ?? false {
            let found = (object["places"] as? [[String: Any]] ?? []).compactMap { spot($0, kind: .google) }
            return found.isEmpty ? .nothing : .found(found)
        }
        return object["why"] as? String == "no-key" ? .off : .resting
    }

    /// The suggested ways by bike, the website's first first and then its
    /// `others` — up to two more, and mostly none — then its `trains`, at
    /// most two and mostly none, or nothing where the site finds no way at
    /// all.
    ///
    /// Asked of /api/v1/route, which is /api/route with a version on it and
    /// the trains. Where it does not answer — a website from before it, or
    /// a refusal — /api/route is asked as it always was, and the ways come
    /// without trains: a new app reads an old website. An app from before
    /// this asks /api/route alone and is never offered a train it could not
    /// draw.
    ///
    /// `when`, from the card's When, asks the trains for that moment, and
    /// `signed: false` asks with no cookie — both for a plan, A PLAN FOR
    /// LATER above.
    static func ways(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D, heading: Int? = nil,
                     when: When? = nil, signed: Bool = true) async -> [Way] {
        var query = [
            "from": "\(Geo.round5(from.latitude)),\(Geo.round5(from.longitude))",
            "to": "\(Geo.round5(to.latitude)),\(Geo.round5(to.longitude))",
            "mode": "bike"
        ]
        // Asked mid-ride, the way is to set off the way the rider is going:
        // the website's `heading`, which one from before it simply ignores.
        if let heading { query["heading"] = "\(heading)" }
        // What the rider keeps off, every time and whole (`WayRules`).
        query["avoid"] = WayRules.avoid
        if let when {
            query["at"] = when.query
            if when.arrive { query["arrive"] = "1" }
        }
        var object = try? await rows("api/v1/route", query, signed: signed) as? [String: Any]
        if object?["version"] == nil { object = try? await rows("api/route", query, signed: signed) as? [String: Any] }
        guard let object, let first = way(object) else { return [] }
        // An answer from before the website offered others has no such
        // field, and is the one way.
        var ways = [first] + (object["others"] as? [[String: Any]] ?? []).compactMap { way($0) }
            + (object["trains"] as? [[String: Any]] ?? []).compactMap { train($0) }
        // A rider off the defaults whose rules the website did not keep —
        // or a website from before it answered `prefer` at all — is told.
        let kept = (object["prefer"] as? [String: Any])?["kept"] as? Bool ?? false
        if !kept && !WayRules.onDefaults {
            for i in ways.indices { ways[i].usual = true }
        }
        return ways
    }

    /// One of the website's `trains` as a way: its legs end to end as the
    /// line, the rides' turns placed along it with the first ride's arrival
    /// — at the station, which is not arriving — turned into the train's
    /// own corner. Nil for one in a shape this build does not know.
    private static func train(_ object: [String: Any]) -> Way? {
        guard let metres = object["meters"] as? Double, let seconds = object["seconds"] as? Double,
              let leave = object["leave"] as? String,
              let raws = object["legs"] as? [[String: Any]], !raws.isEmpty else { return nil }
        func coords(_ raw: [String: Any]) -> [CLLocationCoordinate2D] {
            (raw["line"] as? [[Double]] ?? []).compactMap { $0.count > 1 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil }
        }
        let legs: [(raw: [String: Any], bike: Bool, line: [CLLocationCoordinate2D])] =
            raws.map { (raw: $0, bike: $0["kind"] as? String == "bike", line: coords($0)) }
        guard let rail = legs.first(where: { $0.raw["kind"] as? String == "train" }), rail.line.count > 1,
              legs.allSatisfy({ $0.line.count > 1 }) else { return nil }

        var line: [CLLocationCoordinate2D] = []
        var start = 0.0
        var railFrom = 0.0, railTo = 0.0
        var steps: [Step] = []
        let said = ["line": rail.raw["name"] as? String ?? "", "at": rail.raw["at"] as? String ?? "",
                    "to": rail.raw["to"] as? String ?? "", "toward": rail.raw["headsign"] as? String ?? ""]
        for (i, leg) in legs.enumerated() {
            // Where the leg begins along the whole line, as `Way.place`
            // measures it: every step of the legs before it — a rail's long
            // straights too, which `Geo.length` left out until 2026-11-25,
            // so the turns of the ride on from Keila were placed eighteen
            // kilometres early, in the middle of the train, and none was
            // shown or said once the rider got off — and the step from one
            // leg's end to the next one's start.
            if let last = line.last { start += Geo.metres(last, leg.line[0]) }
            let length = Way.length(of: leg.line)
            if leg.bike {
                // Each ride's turns placed on that ride alone, so a turn
                // cannot snap to another part of the trip that passes by.
                let ride = Way(metres: length, seconds: 0, line: leg.line)
                for raw in leg.raw["steps"] as? [[String: Any]] ?? [] {
                    guard let step = ride.step(raw) else { continue }
                    if step.turn == .arrive && i < legs.count - 1 { continue }
                    steps.append(Step(turn: step.turn, name: step.name, exit: step.exit, along: step.along + start))
                }
            } else {
                railFrom = start
                railTo = start + length
                steps.append(Step(turn: .train, name: "", exit: 0, along: start, train: said))
            }
            line += leg.line
            start += length
        }
        var way = Way(metres: metres, seconds: Int(seconds), line: line, steps: steps.sorted { $0.along < $1.along })
        // A ride's `seconds` and the train's `until` are for the card's row:
        // how long each ride is, and when the train gets in.
        let shown: [(bike: Bool, line: [CLLocationCoordinate2D], minutes: Int?)] = legs.map { leg in
            let took = leg.bike ? leg.raw["seconds"] as? Double : nil
            return (bike: leg.bike, line: leg.line, minutes: took.map { Way.minutes($0) })
        }
        way.train = Train(name: said["line"] ?? "", from: rail.raw["from"] as? String ?? "", to: said["to"] ?? "",
                          at: said["at"] ?? "", until: rail.raw["until"] as? String ?? "", leave: leave,
                          toward: said["toward"] ?? "", legs: shown, rail: railFrom...railTo)
        return way
    }

    /// One way as the website sends it: `meters`, `seconds` and `line`.
    private static func way(_ object: [String: Any]) -> Way? {
        guard let metres = object["meters"] as? Double,
              let line = object["line"] as? [[Double]], line.count > 1 else { return nil }
        var way = Way(metres: metres, seconds: Int(object["seconds"] as? Double ?? 0),
                      line: line.compactMap { $0.count > 1 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil })
        // Where it turns, for the row while riding and the voice. A website
        // from before it sent any answers none, and the way is still a way.
        let steps = (object["steps"] as? [[String: Any]] ?? []).compactMap { way.step($0) }
        way.steps = steps.sorted { $0.along < $1.along }
        // Until this read `ridden`, the ridden way came first with a button
        // like any other's: the website had stopped sending `style`.
        way.style = (object["style"] as? String).flatMap(Way.Style.init(rawValue:))
            ?? (object["ridden"] as? Bool == true ? Way.Style.ridden : nil)
        return way
    }
}
