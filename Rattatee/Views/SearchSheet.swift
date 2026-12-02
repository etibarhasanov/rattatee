import CoreLocation
import SwiftUI

/// Where to? — the search behind the bar on the Record tab.
///
/// It opens with the keyboard up and little else on it: the last eight
/// places the rider chose (`Recents`), and no more than that, the way a map's
/// search shows what was looked for last and gets out of the way. It opened
/// on places nearby once, twenty and then five, and a list nobody asked for
/// read as the app fetching things, though it never left the phone.
///
/// Typing takes the recent rows away. One letter or two are answered by the
/// phone alone, out of its copy of the website's places (`Venues`), the
/// rider's own places first. From the third letter the website's own search
/// is asked, after a pause in the typing, and replaces the phone's rows when
/// it answers: its places, streets and districts whose names start with
/// what was typed — not those on a street of that name — the name exactly
/// first (`Search.rank`: "Tartu" is the city), with their addresses, and
/// seven rows at the most (`Search.most`). From five
/// letters a last row offers to look on Google Maps, as the website's find
/// bar does, and what Google answers with goes to the top of the list. Choosing a row closes
/// the sheet and puts the place on the map with the way there.
///
/// WHAT IS WORKED OUT WHEN
///
/// The phone's rows are worked out once for each thing that changes them —
/// the sheet opening, a letter — and kept in `@State`. They
/// were computed properties once, and SwiftUI asks a computed property again
/// at every redraw and every place the body names it: eleven hundred
/// distances sorted three times over whenever anything on the sheet moved.
///
/// FROM WHERE?
///
/// The same sheet is the card's From (`PlanRow`): titled From where?, with
/// Your location as its first row, and a row chosen is handed to `from`
/// rather than made somewhere to go — nil for Your location. It asks
/// nothing the search does not, and a start is not a place the rider went,
/// so it joins no recents.
///
/// Under it, **Choose on map**: a pin in the middle of the map, moved under
/// it, for a start no name or street finds (`MapPicker`). Where to? has no
/// such row — somewhere to go is a hold on the map itself (`RideMap`).
struct SearchSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Where a row goes when the sheet is the card's From; nil is Where to?.
    let from: ((Spot?) -> Void)?

    init(from: ((Spot?) -> Void)? = nil) {
        self.from = from
    }

    @State private var text = ""
    @State private var found: [Spot] = []
    /// Which letters `found` is the answer to, so a slow answer to "pa" does
    /// not replace the answer to "paper".
    @State private var answered = ""
    @State private var failed = false
    @State private var searching = false

    /// The phone's own rows: what the sheet opens on, and its answer to the
    /// letters typed until the site has one. See WHAT IS WORKED OUT WHEN.
    @State private var recent: [Spot] = []
    @State private var local: [Spot] = []

    @State private var googleReady = false
    @State private var asking = false
    /// What Google said for which letters: a sentence, when it found nothing.
    @State private var googleSaid: (q: String, text: String)?
    /// Whether the search field has the keyboard. Set as the sheet opens,
    /// so there is nothing to tap before typing.
    @State private var typing = false
    /// Choose on map, pushed over the list (`MapPicker`).
    @State private var onMap = false

    private var q: String { text.trimmingCharacters(in: .whitespaces) }

    /// Whether the site has answered these letters. Until it has, the rows
    /// are the phone's.
    private var siteAnswered: Bool { answered == q && !failed }

    /// The rows on screen: the site's answer once it has one, and the
    /// phone's until then — or instead, when the site cannot be reached, or
    /// is not asked because there are too few letters.
    private var rows: [Spot] {
        if q.isEmpty { return [] }
        return Array((siteAnswered ? found : local).prefix(Search.most))
    }

    /// Whether the website is being asked about these letters at all.
    private var asksSite: Bool { q.count >= Search.shortest }

    var body: some View {
        NavigationStack {
            List {
                if from != nil && q.isEmpty {
                    Button { choose(nil) } label: {
                        Label(L.t("planFromHereRow"), systemImage: "location.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    .listRowBackground(Theme.card)
                }
                if from != nil && q.isEmpty {
                    Button { onMap = true } label: {
                        Label(L.t("mapPickRow"), systemImage: "mappin.and.ellipse")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    .listRowBackground(Theme.card)
                }
                if q.isEmpty && !recent.isEmpty {
                    Section {
                        ForEach(recent) { spot in
                            Button { choose(spot) } label: { SpotRow(spot: spot, here: store.recorder.here) }
                                .listRowBackground(Theme.card)
                                .swipeActions {
                                    Button(L.t("searchRecentRemove"), role: .destructive) { forget(spot) }
                                }
                        }
                    } header: {
                        Text(L.t("searchRecent"))
                    }
                }
                ForEach(rows) { spot in
                    Button { choose(spot) } label: { SpotRow(spot: spot, here: store.recorder.here) }
                        .listRowBackground(Theme.card)
                }
                // The phone's rows are up; the site's are on their way.
                if asksSite && !rows.isEmpty && !siteAnswered && !failed {
                    HStack { Spacer(); ProgressView(); Spacer() }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                if showsGoogle {
                    Section {
                        if asking {
                            HStack(spacing: 10) { ProgressView(); Text(L.t("findGoogleAsking")) }
                                .foregroundStyle(Theme.muted)
                        } else if let said = googleSaid, said.q == q {
                            Text(said.text).foregroundStyle(Theme.muted)
                        } else {
                            Button(L.t("findGoogleAsk", ["q": q])) { askGoogle() }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.paper.ignoresSafeArea())
            .overlay { if !q.isEmpty && rows.isEmpty { empty } }
            .navigationTitle(from == nil ? L.t("searchPrompt") : L.t("planFromTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(L.t("close")) { dismiss() } }
            }
            .searchable(text: $text, isPresented: $typing, placement: .navigationBarDrawer(displayMode: .always), prompt: from == nil ? L.t("searchPrompt") : L.t("planFromTitle"))
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationDestination(isPresented: $onMap) {
                MapPicker(near: store.recorder.here) { spot in choose(spot) }
            }
        }
        .task {
            // For how far each row is; nothing is listed by it any more.
            store.recorder.locate()
            recent = Array(Recents.shared.all.prefix(Recents.shown))
            typing = true
            // The copy the phone keeps is asked for at launch; this is for a
            // phone that had no signal then, and asks nothing of one that
            // has a copy less than a week old.
            await Venues.shared.refresh()
        }
        // Wait for a pause in the typing before asking, as the website does:
        // the task is cancelled and begun again at every keystroke.
        .task(id: q) {
            // The phone's answer first, at once, and for a letter or two it
            // is the whole answer.
            local = q.isEmpty ? [] : phone(q)
            guard asksSite else { found = []; answered = ""; failed = false; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await search(q)
            // Whether Google can be asked is only worth knowing once the
            // button could be shown.
            if q.count >= Search.googleFrom, !googleReady, !Task.isCancelled {
                googleReady = await Search.googleReady()
            }
        }
    }

    /// The phone's answer to these letters: the rider's own places first,
    /// then its copy of the website's — by the same rule as the website's
    /// rows (`Search.rank`), so a row does not show for a moment and go.
    private func phone(_ q: String) -> [Spot] {
        let own = Recents.shared.matching(q).filter { Search.rank($0, q) != nil }
        let known = Set(own.map(\.id))
        return own + Venues.shared.matching(q, near: store.recorder.here)
            .filter { !known.contains($0.id) && Search.rank($0, q) != nil }
    }

    private func forget(_ spot: Spot) {
        Recents.shared.remove(spot)
        recent.removeAll { $0.id == spot.id }
    }

    /// Offered from five letters, once the site's own answer is in, as on
    /// the website — under whatever was found, or under nothing.
    private var showsGoogle: Bool {
        googleReady && q.count >= Search.googleFrom && answered == q && !failed
    }

    @ViewBuilder
    private var empty: some View {
        if !asksSite {
            // Letters the phone has nothing for: the third asks the site,
            // and there is nothing to say until then.
            EmptyView()
        } else if failed {
            ContentUnavailableView(L.t("searchOfflineTitle"), systemImage: "wifi.slash",
                                   description: Text(L.t("searchOfflineWhy")))
        } else if searching || answered != q {
            ProgressView()
        } else if !showsGoogle {
            ContentUnavailableView(L.t("searchNoneTitle"), systemImage: "magnifyingglass",
                                   description: Text(L.t("searchNoneWhy")))
        }
    }

    private func search(_ q: String) async {
        searching = true
        defer { searching = false }
        // Side by side, and each may fail on its own.
        let here = store.recorder.here
        async let places = try? Search.places(q, near: here)
        async let streets = try? Search.streets(q, near: here)
        let (a, b) = await (places, streets)
        guard !Task.isCancelled else { return }
        // One of the two answering is an answer; neither is no connection.
        failed = a == nil && b == nil
        // Only names that start with what was typed, the name exactly
        // first (`Search.rank`): not the places on a street called what was
        // typed, nor a place by its kind. So "Tartu" is the city of Tartu,
        // and not the dozen restaurants on Tartu maantee, which once pushed
        // the city below the keyboard; and "kopli" is Kopli, then Kopli
        // Köök. Within a rank the website's places come before its streets,
        // each in the website's order: "Kumu" is the museum the site knows
        // before the building Photon knows by the same name.
        let all = (a ?? []) + (b ?? [])
        found = all.enumerated()
            .compactMap { i, spot in Search.rank(spot, q).map { (spot, $0, i) } }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.2 < $1.2 }
            .map(\.0)
        answered = q
    }

    private func askGoogle() {
        let asked = q
        asking = true
        Task {
            let looked = await Search.google(asked)
            asking = false
            guard asked == q else { return }
            switch looked {
            case .found(let spots):
                // On top, and not twice: a place Google names may be one the
                // site's own search had already found.
                let known = Set(found.map(\.id))
                let new = spots.filter { !known.contains($0.id) }
                found = new + found
                googleSaid = (asked, L.t("findGoogleNoMore", ["q": asked]))
            case .nothing:
                googleSaid = (asked, L.t("findGoogleNone", ["q": asked]))
            case .resting:
                googleSaid = (asked, L.t("findGoogleResting"))
            case .off:
                googleReady = false
            }
        }
    }

    private func choose(_ spot: Spot?) {
        if let from {
            from(spot)
        } else if let spot {
            store.head(to: spot)
        }
        dismiss()
    }
}

struct SpotRow: View {
    let spot: Spot
    let here: CLLocationCoordinate2D?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.uppercased()).font(.caption2).foregroundStyle(Theme.accent)
                Text(spot.name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                if !spot.detail.isEmpty {
                    Text(spot.detail).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let here {
                Text(L.distance(Geo.metres(Point(lat: here.latitude, lng: here.longitude, t: 0, acc: 0),
                                           Point(lat: spot.lat, lng: spot.lng, t: 0, acc: 0))))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
        .contentShape(Rectangle())
    }

    private var kind: String {
        switch spot.kind {
        case .mine: return L.t("searchKindMine")
        case .place: return L.t("searchKindPlace")
        case .street: return L.t("searchKindStreet")
        case .google: return L.t("findFromGoogle")
        case .apple: return L.t("searchKindApple")
        case .pin: return L.t("searchKindPin")
        }
    }
}
