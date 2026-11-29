import SwiftUI

/// From and When, on the card before a ride — A PLAN FOR LATER in
/// Search.swift says why they are there and what Go does with them.
///
/// A pill each, under the place's name: grey as they are, "From your
/// location" and "Leave now", and in the waiting amber once the rider has
/// changed one, as the website's When button turns the bus's amber. From
/// opens the same search as Where to?, with Your location on top
/// (`SearchSheet(from:)`); When opens `WhenSheet` below. Two pills that do
/// not fit side by side — Azerbaijani, a long station name — stand one
/// over the other rather than being cut.
struct PlanRow: View {
    let goal: Goal
    let from: () -> Void
    let when: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { pills }
            VStack(alignment: .leading, spacing: 8) { pills }
        }
    }

    @ViewBuilder
    private var pills: some View {
        PlanPill(symbol: "location.fill",
                 text: goal.from.map { L.t("planFromPlace", ["name": $0.name]) } ?? L.t("planFromHere"),
                 set: goal.from != nil, action: from)
        PlanPill(symbol: "clock", text: goal.when?.label ?? L.t("whenLeaveNow"),
                 set: goal.when != nil, action: when)
    }
}

struct PlanPill: View {
    let symbol: String
    let text: String
    let set: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(text, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(set ? Theme.wait : Theme.ink)
                .background(set ? Theme.waitWash : Theme.wash, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// When, from the card's clock pill: Now, Leave at or Arrive by, a day of
/// the next fortnight and a time on Tallinn's clock, and Show departures —
/// the website's When panel, as a sheet. Now puts the card back to leaving
/// now and asks again at once.
///
/// The day is a list of the fourteen the website plans for (`When.ahead`)
/// rather than a calendar, since a calendar offers every day of the year
/// and the website refuses all but those. The time is the phone's own
/// wheel, set to Tallinn's clock whatever the phone's is, since the trains
/// run on it.
struct WhenSheet: View {
    @Environment(\.dismiss) private var dismiss
    let when: When?
    let chosen: (When?) -> Void

    enum Kind: Hashable { case now, leave, arrive }
    @State private var kind: Kind = .leave
    @State private var day = 0
    @State private var time = Date()

    init(when: When?, chosen: @escaping (When?) -> Void) {
        self.when = when
        self.chosen = chosen
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker(L.t("whenTitle"), selection: $kind) {
                    Text(L.t("whenNow")).tag(Kind.now)
                    Text(L.t("whenLeave")).tag(Kind.leave)
                    Text(L.t("whenArrive")).tag(Kind.arrive)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                if kind != .now {
                    Section {
                        Picker(L.t("whenDay"), selection: $day) {
                            ForEach(0..<When.ahead, id: \.self) { n in Text(dayName(n)).tag(n) }
                        }
                        DatePicker(L.t("whenTime"), selection: $time, displayedComponents: .hourAndMinute)
                            .environment(\.timeZone, When.tallinn)
                    } footer: {
                        Text(L.t("whenFooter"))
                    }
                }
                Section {
                    Button(L.t("whenShow")) {
                        chosen(moment)
                        dismiss()
                    }
                    .buttonStyle(.big)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle(L.t("whenTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(L.t("close")) { dismiss() } }
            }
        }
        .onAppear(perform: begin)
    }

    /// Opened on what is set, or on Leave at, today, at the next whole hour.
    private func begin() {
        let c = When.calendar
        if let when {
            kind = when.arrive ? .arrive : .leave
            let days = c.dateComponents([.day], from: c.startOfDay(for: Date()), to: c.startOfDay(for: when.at)).day ?? 0
            day = max(0, min(When.ahead - 1, days))
            time = when.at
        } else {
            let hour = c.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
            time = c.date(bySetting: .minute, value: 0, of: hour) ?? hour
        }
    }

    /// The moment chosen: the day's date with the wheel's hour and minute,
    /// both on Tallinn's clock. Nil is now.
    private var moment: When? {
        guard kind != .now else { return nil }
        let c = When.calendar
        let date = c.date(byAdding: .day, value: day, to: c.startOfDay(for: Date())) ?? Date()
        let hm = c.dateComponents([.hour, .minute], from: time)
        let at = c.date(bySettingHour: hm.hour ?? 0, minute: hm.minute ?? 0, second: 0, of: date) ?? date
        return When(arrive: kind == .arrive, at: at)
    }

    private func dayName(_ n: Int) -> String {
        let c = When.calendar
        let date = c.date(byAdding: .day, value: n, to: c.startOfDay(for: Date())) ?? Date()
        return When(arrive: false, at: date).day
    }
}
