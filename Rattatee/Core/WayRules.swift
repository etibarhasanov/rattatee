import Foundation
import Observation

/// What the rider keeps off on a way by bike: the switches under Ways by bike
/// in the Account tab, kept on the phone.
///
/// EVERYBODY STARTS ON THE OWNER'S RULES
///
/// The website finds a way by bike under the owner's rules: quiet first, off
/// the shoulders of the main roads, parks ridden. On 2026-11-28 the owner
/// asked for riders to be able to change that themselves — a rider who wants
/// the quick way along Pärnu maantee, one who would rather not ride the Old
/// Town's cobbles, one who cannot carry a cargo bike up a flight of stairs —
/// with everybody on the defaults until they change something, and room for
/// more switches later. So each switch here has a default, the defaults are
/// the owner's rules, and a rider who never opens the section is asked for
/// exactly as before.
///
/// WHAT IS SENT
///
/// `/api/v1/route` by bike takes `avoid`, the words of the switches that are
/// on: `avoid=mainroads` is the defaults, `avoid=` is nothing kept off. The
/// whole list is sent every time, defaults included, so a default the
/// website changes later does not change a rider's choice under them. A
/// website that does not know a word leaves it out rather than refusing it,
/// and answers `prefer` beside the ways: the words it read, and `kept`, true
/// where the ways were found under them. Only the website's BRouter takes
/// rules — not a new way mid-ride, not a ride between cities, and not while
/// BRouter is resting — so a rider off the defaults is told on the card when
/// the usual way was shown instead (`Way.usual`). The words are a promise
/// between this app and the website: **What the app reads** in the site's
/// CLAUDE.md lists them.
///
/// A NEW SWITCH
///
/// is a row in `all`, its strings in `Seed/strings.json`, and its word in
/// `AVOID` in the website's `functions/api/_brouter.js`. A word the website
/// has not learnt yet is left out there and the rider is told the usual way
/// was shown, so the row can go in either side first.
///
/// WHAT IT COSTS
///
/// Nothing of its own. The way is asked when it always was; the words are
/// on the same request. A rider off the defaults is asked for under an
/// address of their own, so the website's answers kept for everybody else
/// are not theirs, and their first ask of a trip is a real one. Changing a
/// switch with a way on the card asks it again once, when the Account tab is
/// left (`Store.askWayAgain`), not once a switch.
@Observable
final class WayRules {
    static let shared = WayRules()

    /// One switch: its word on the website, whether it is on until the rider
    /// says otherwise, and what it says under Account.
    struct Rule: Identifiable {
        let id: String
        let byDefault: Bool
        let title: () -> String
        let note: () -> String
    }

    static let all: [Rule] = [
        Rule(id: "mainroads", byDefault: true, title: { L.t("avoidMainroads") }, note: { L.t("avoidMainroadsNote") }),
        Rule(id: "cobbles", byDefault: false, title: { L.t("avoidCobbles") }, note: { L.t("avoidCobblesNote") }),
        Rule(id: "stairs", byDefault: false, title: { L.t("avoidStairs") }, note: { L.t("avoidStairsNote") })
    ]

    /// Each switch as the rider left it, or its default.
    private(set) var on: [String: Bool]

    /// Changed since `takeChanged()` was last asked: the way on the card is
    /// then asked again.
    private var changed = false

    private init() {
        on = Self.stored()
    }

    func isOn(_ id: String) -> Bool { on[id] ?? false }

    func set(_ id: String, _ value: Bool) {
        guard on[id] != value else { return }
        on[id] = value
        UserDefaults.standard.set(value, forKey: Self.key(id))
        changed = true
    }

    /// Every switch back to its default.
    func reset() {
        for rule in Self.all { set(rule.id, rule.byDefault) }
    }

    var isDefault: Bool { Self.all.allSatisfy { isOn($0.id) == $0.byDefault } }

    func takeChanged() -> Bool {
        defer { changed = false }
        return changed
    }

    // MARK: Read off the phone, from anywhere

    /// What `Search.ways` sends as `avoid`, read straight off the phone's
    /// settings, which any thread may: the words of the switches that are on.
    static var avoid: String {
        stored().filter { $0.value }.map(\.key).sorted { a, b in
            (all.firstIndex { $0.id == a } ?? 0) < (all.firstIndex { $0.id == b } ?? 0)
        }.joined(separator: ",")
    }

    /// Whether every switch is at its default, read the same way.
    static var onDefaults: Bool {
        let now = stored()
        return all.allSatisfy { now[$0.id] == $0.byDefault }
    }

    private static func key(_ id: String) -> String { "avoid." + id }

    private static func stored() -> [String: Bool] {
        var out: [String: Bool] = [:]
        for rule in all {
            out[rule.id] = UserDefaults.standard.object(forKey: key(rule.id)) as? Bool ?? rule.byDefault
        }
        return out
    }
}
