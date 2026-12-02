import SwiftUI

/// How far, how many and how long, at the top of My rides: today, this
/// week, this month, or all of it.
///
/// Today, Week and Month are added up on the phone from the rides
/// `RidesTab` already lists, so they cost no request and work with no
/// signal. Nothing is asked of the website for them on purpose: the phone
/// has every ride it recorded, and the server does not know which of its
/// rides are this rider's — one saved with no account is nobody's from the
/// next day on — so its sums would be smaller than the phone's and need
/// sending to say so.
///
/// ALL IS THE ACCOUNT'S, SIGNED IN
///
/// All is the one span the website can say better, for somebody signed in:
/// it adds up every ride saved to the account, from any phone, the ones
/// outside the four cities included (`AccountTotals`). Once it has
/// answered — just now, or on an earlier visit and kept on the phone — All
/// is that answer: the account's distance large, its rides and riding time
/// under it, then the time stopped, the average, the top speed, the
/// fastest kilometre and the longest ride, and at the foot a line saying
/// they are the account's and since when. The owner's word, on 2026-11-22,
/// was that these are part of All. The same day they had been a section
/// of their own under this card, On your account, and for a few hours
/// before that under the Account tab's signed-in rows. Today, Week and
/// Month stay the phone's, and All has no week bars, as it never had.
///
/// Until there is an answer with a ride in it, All is the phone's rides, as
/// it always was: signed out, in CI's screenshots, signed in before the
/// first answer has come, and for an account the website has added nothing
/// up for yet. There is no spinner. The phone's figures are numbers worth
/// showing while the website's are on their way, and a card that went to a
/// wait and back each time All was chosen would say less than either. With
/// no signal the last answer stays, and the foot says how old it is.
///
/// EARLIER DAYS, WEEKS AND MONTHS
///
/// Today, Week and Month have a row under the picker with the day, the
/// week or the month shown between two arrows: back a span at a time, and
/// forward again as far as now, the right arrow faint there. The owner's
/// word on 2026-12-02 was that a rider could not see last week or last
/// month; until then each span was only the current one. Choosing another
/// span starts from now again. All has no row, being everything.
///
/// The two sums are not meant to agree, and the foot line is what says
/// which one All is showing. The account's has every ride from another
/// phone, and leaves out a ride still waiting here and one saved here with
/// nobody signed in; the phone's is the other way about.
///
/// In the phone's sums waiting rides count with saved ones, since they were
/// ridden; a ride the server refused for good (too short, too fast) does
/// not, the same way it is listed as Not kept. A week starts on Monday and a
/// month on its 1st, in the phone's own time zone — the calendar the rider
/// lives by, rather than a rolling seven or thirty days that would change
/// under them by the hour.
///
/// Every figure of the account's carries its unit: "9 h 43 min", "2 min
/// 17 s", "13.1 km/h". They said 9:43 and 2:17 at first, the way a ride's
/// row says a time, and the owner's word was that a figure by itself makes
/// no sense without one: a row's 34 min sits beside a distance and a date,
/// and a total stands alone. So the account's figures have their own two
/// ways of saying a time (`hours`, `minSec`), and `L.duration` and
/// `L.clock` stay as every other screen has them — the phone's own line on
/// this card included, which says "1:12 riding" past an hour as it always
/// has.
struct StatsCard: View {
    let rides: [Ride]
    /// Who is signed in, whose account All shows; nil signed out, and in
    /// CI's screenshots (`Store.demo`), which keeps All the phone's and asks
    /// the website nothing.
    let user: String?

    enum Span: String, CaseIterable, Identifiable {
        case today, week, month, all
        var id: String { rawValue }
        var label: String {
            switch self {
            case .today: return L.t("statsToday")
            case .week: return L.t("statsWeek")
            case .month: return L.t("statsMonth")
            case .all: return L.t("statsAll")
            }
        }
        /// What a span with no riding in it says: "yet" of the one going
        /// on now, and plainly none of one gone by (`back` past nought).
        /// `.all` never shows it: with no ride at all there is no card.
        func none(back: Int) -> String {
            guard back == 0 else { return L.t("statsNonePast") }
            switch self {
            case .today: return L.t("statsNoneToday")
            case .week: return L.t("statsNoneWeek")
            case .month, .all: return L.t("statsNoneMonth")
            }
        }

        /// The calendar's word for the span, to step it back by.
        var unit: Calendar.Component? {
            switch self {
            case .today: return .day
            case .week: return .weekOfYear
            case .month: return .month
            case .all: return nil
            }
        }
    }

    @State private var span: Span = .week
    /// How many spans back from now: nought is today, this week or this
    /// month. Back to nought whenever the span changes.
    @State private var back = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(L.t("statsSpan"), selection: $span) {
                ForEach(Span.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .onChange(of: span) { back = 0 }

            if span != .all { stepper }

            if let account {
                accountFigures(account.sum, at: account.at)
            } else {
                phoneFigures(Totals(rides: counted, span: span, back: back))
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }

    /// ‹ 24 – 30 Nov › : the span shown, and the arrows to step it. In a
    /// list row a button takes the whole row's tap unless it is borderless.
    private var stepper: some View {
        HStack {
            Button { back += 1 } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 32)
            }
            .accessibilityLabel(L.t("statsEarlier"))
            Spacer()
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
            Spacer()
            Button { back -= 1 } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 32)
            }
            .disabled(back == 0)
            .accessibilityLabel(L.t("statsLater"))
        }
        .buttonStyle(.borderless)
        .tint(Theme.accent)
    }

    /// What the span shown is called: Today, or the day; the week's first
    /// and last day; the month and its year.
    private var title: String {
        guard let range = Totals.range(span, back: back) else { return span.label }
        let locale = Locale(identifier: L.lang)
        switch span {
        case .today:
            return back == 0 ? L.t("statsToday") : L.date(range.start)
        case .week:
            let f = DateIntervalFormatter()
            f.locale = locale
            f.calendar = Totals.calendar
            f.dateTemplate = Totals.calendar.isDate(range.start, equalTo: Date(), toGranularity: .year) ? "MMMd" : "yMMMd"
            // The interval's end is the next Monday; the week ends on Sunday.
            return f.string(from: range.start, to: range.end.addingTimeInterval(-1))
        case .month:
            return range.start.formatted(.dateTime.month(.wide).year().locale(locale))
        case .all:
            return span.label
        }
    }

    private var counted: [Ride] {
        rides.filter { $0.status == .waiting || $0.status == .saved }
    }

    /// The account's answer, kept or fresh, and when it came — for All,
    /// signed in, once the website has added up a ride for the account.
    /// Nil is the phone's own figures. Reading it here is what redraws the
    /// card when an answer comes in, `AccountTotals` being observed.
    private var account: (sum: AccountTotals.Sum, at: Date)? {
        guard span == .all, let user, let kept = AccountTotals.shared.kept(for: user),
              let sum = kept.sum else { return nil }
        return (sum, kept.at)
    }

    /// Today, Week and Month, and All with no answer from the website.
    @ViewBuilder
    private func phoneFigures(_ totals: Totals) -> some View {
        distance(totals.metres)
        if totals.count == 0 {
            Text(span.none(back: back))
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        } else {
            count(totals.count, riding: L.duration(totals.seconds))
        }
        if span == .week { WeekBars(days: totals.days) }
    }

    /// All, signed in: what the website has added up of the account. A
    /// number it has none of — a top speed, a fastest kilometre — is a row
    /// left out rather than a dash, and so is the average with no riding
    /// time to take it over.
    @ViewBuilder
    private func accountFigures(_ sum: AccountTotals.Sum, at: Date) -> some View {
        distance(sum.meters)
        count(sum.rides, riding: Self.hours(sum.seconds))
        VStack(spacing: 6) {
            row(L.t("totalsStopped"), Self.hours(sum.stopped))
            if sum.seconds > 0 { row(L.t("totalsAverage"), Self.kmh(sum.meters / sum.seconds * 3.6)) }
            if let top = sum.top { row(L.t("totalsTop"), Self.kmh(top)) }
            if let fastest = sum.fastest { row(L.t("totalsFastest"), Self.minSec(fastest)) }
            row(L.t("totalsLongest"), L.distance(sum.longest))
        }
        Text(AccountTotals.shared.failed
             ? L.t("totalsAsOf", ["when": L.date(at) + " " + L.time(at)])
             : L.t("statsAllAccount", ["date": L.day(sum.first)]))
            .font(.footnote)
            .foregroundStyle(Theme.muted)
    }

    /// The big number.
    private func distance(_ metres: Double) -> some View {
        Text(L.distance(metres))
            .font(.system(size: 40, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.ink)
            .monospacedDigit()
    }

    /// "12 rides · 9 h 43 min riding", under the big number.
    private func count(_ n: Int, riding: String) -> some View {
        Text([n == 1 ? L.t("statsRidesOne") : L.t("statsRidesMany", ["n": String(n)]),
              L.t("statsRiding", ["time": riding])].joined(separator: " · "))
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
    }

    /// One of the account's figures: its name on the left, the figure on
    /// the right.
    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Text(value).monospacedDigit().foregroundStyle(Theme.muted)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    /// A time in whole minutes, with its units: "9 h 43 min", or "43 min"
    /// under an hour. Under half a minute is "0 min", which is right for no
    /// standing at all; `L.duration` makes anything under a minute one,
    /// which is right for a ride's row.
    private static func hours(_ seconds: Double) -> String {
        let minutes = max(0, Int((seconds / 60).rounded()))
        return minutes < 60
            ? L.t("totalsMinutes", ["m": String(minutes)])
            : L.t("totalsHours", ["h": String(minutes / 60), "m": String(minutes % 60)])
    }

    /// The fastest kilometre: "2 min 17 s", where `L.clock` says 2:17.
    private static func minSec(_ seconds: Double) -> String {
        let whole = max(0, Int(seconds.rounded()))
        return L.t("totalsMinSec", ["m": String(whole / 60), "s": String(whole % 60)])
    }

    private static func kmh(_ speed: Double) -> String {
        String(format: "%.1f km/h", speed)
    }
}

/// The sums for one span. `days` is the week's seven, Monday first, in
/// metres; empty for any other span.
struct Totals {
    var metres: Double = 0
    var seconds = 0
    var count = 0
    var days: [Double] = []

    /// Monday-first weeks in the phone's own time zone, whatever the
    /// phone's region says a week starts on.
    static var calendar: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = .current
        return c
    }

    /// The day, week or month `back` spans before the one `now` is in;
    /// nil for All, which is every ride.
    static func range(_ span: StatsCard.Span, back: Int, now: Date = Date()) -> DateInterval? {
        let cal = calendar
        guard let unit = span.unit, let then = cal.date(byAdding: unit, value: -back, to: now) else { return nil }
        return cal.dateInterval(of: unit, for: then)
    }

    init(rides: [Ride], span: StatsCard.Span, back: Int = 0, now: Date = Date()) {
        let cal = Totals.calendar
        let range = Totals.range(span, back: back, now: now)
        let from = range?.start
        if span == .week { days = Array(repeating: 0, count: 7) }
        for ride in rides {
            if let range, !(range.start <= ride.started && ride.started < range.end) { continue }
            let m = ride.metres
            metres += m
            seconds += ride.ridden()
            count += 1
            if span == .week, let from {
                let day = cal.dateComponents([.day], from: from, to: cal.startOfDay(for: ride.started)).day ?? 0
                if (0..<7).contains(day) { days[day] += m }
            }
        }
    }
}

/// A bar a day, Monday to Sunday, the longest day full height and a day
/// with no riding a hairline.
private struct WeekBars: View {
    let days: [Double]

    var body: some View {
        let most = max(days.max() ?? 0, 1)
        let letters = Totals.calendar.veryShortWeekdaySymbolsMondayFirst
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(days.indices, id: \.self) { i in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(days[i] > 0 ? Theme.good : Theme.hairline)
                        .frame(height: days[i] > 0 ? max(4, 56 * days[i] / most) : 3)
                        .frame(height: 56, alignment: .bottom)
                    Text(letters[i])
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(letters[i]) \(L.distance(days[i]))")
            }
        }
    }
}

private extension Calendar {
    /// The one-letter day names in the chosen language, Monday first.
    var veryShortWeekdaySymbolsMondayFirst: [String] {
        var c = self
        c.locale = Locale(identifier: L.lang)
        let s = c.veryShortStandaloneWeekdaySymbols
        return Array(s[1...] + s[..<1])
    }
}
