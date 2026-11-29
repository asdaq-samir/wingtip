import SwiftUI
import WingtipKit

/// A temporary flight restriction's card, from a tap on one (the airspace
/// card's TFR rows) or its link (`tfr=6/4116`), as the web's TfrCard (the
/// owner's iPhone screenshot of TFR 6/4116 near Grand Forks, 2026-11-14):
/// its NOTAM number, "6/4116", the name, and its kind ("TFR · Security")
/// with Active or Later as a badge the line under it (rules.md §9, §13), Share at the bar's start sending its link; then its
/// altitudes and where (the engine's tfr_read), when it is in force, the
/// rule it is under, and its NOTAM on tfr.faa.gov. A TFR the list no longer
/// has (ended or cancelled) says so, its NOTAM's page still a tap away.
struct TfrCard: View {
    let notamId: String
    @State private var tfr: APITfr?
    @State private var problem: String?
    @State private var gone = false

    var body: some View {
        List {
            Section {
                VStack(spacing: WingtipSpace.xs) {
                    Text(notamId).font(WingtipType.card).accessibilityAddTraits(.isHeader)
                    if let tfr {
                        HStack(spacing: WingtipSpace.sm) {
                            Text((["TFR"] + [tfr.kind].compactMap { $0 }).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                            TimelineView(.everyMinute) { context in
                                let active = Self.active(tfr, now: context.date)
                                StatusBadge(active ? .active : .later).accessibilityIdentifier(active ? "status-active" : "status-later")
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            if let tfr {
                let read = FieldNotamWords.readTfr(tfr)
                Section {
                    if let place = read?.where { Text(place) }
                    if let times = Self.times(tfr) { Text(times).accessibilityIdentifier("tfr-times") }
                    // Its purpose, or the rule it is under with its section.
                    if let purpose = tfr.purpose.map(AirportWords.faaWords) ?? read?.rule { Text(purpose).accessibilityIdentifier("tfr-purpose") }
                }
            } else if gone || problem != nil {
                Section {
                    Text(problem ?? "Not on tfr.faa.gov's list now: ended or cancelled.").foregroundStyle(.secondary)
                }
            } else {
                Section { ProgressView("Fetching the TFRs…") }
            }
            Section {
                Link("The NOTAM on tfr.faa.gov", destination: AirspaceCard.tfrPage(notamId))
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("TFR \(notamId)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                ShareLink(item: Self.link(notamId), subject: Text("TFR \(notamId)")) { Label("Share", systemImage: WingtipIcon.share) }
            }
        }
        .task(id: notamId) {
            do {
                tfr = try await Planner.tfrs().first { $0.notamId == notamId }
                gone = tfr == nil
            } catch {
                problem = Wording.tfrsNotLoaded
            }
        }
    }

    /// Its own link, which opens this card.
    static func link(_ notamId: String) -> URL {
        Config.gateway.appending(path: Screen.linkPath).appending(queryItems: [URLQueryItem(name: LinkKey.tfr.rawValue, value: notamId)])
    }

    /// In force now, by the engine's rule the map draws it by
    /// (TfrLayer.inForce, gonogo_tfr_when), so the card's Active and the
    /// area's solid edge never differ.
    static func active(_ tfr: APITfr, now: Date) -> Bool { TfrLayer.inForce(tfr, now: now) }

    /// When it is in force, in the device's own time and zone with UTC
    /// beside it, as the web's tfrTimes: "Tue 6 Oct, 18:00 CDT (2300Z) –
    /// 20:00 CDT (0100Z)", "From Thu 1 Oct, 11:00 CDT (1600Z) until further
    /// notice"; "6:00 PM" on a phone set to a 12-hour clock. The hour was
    /// two figures with the AM or PM left off, so on a 12-hour phone a TFR
    /// from 18:00 read "06:00". The year is said on both ends where either
    /// is not this year's, as the web's ("Sun 1 Nov 2026, ... – Sun 14 Mar
    /// 2027, ...").
    static func times(_ tfr: APITfr, now: Date = Date(), locale: Locale = .current, zone: TimeZone = .current) -> String? {
        let from = FieldNotamWords.date(tfr.effective), to = FieldNotamWords.date(tfr.expires)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let year = calendar.component(.year, from: now)
        let withYear = [from, to].contains { $0.map { calendar.component(.year, from: $0) != year } ?? false }
        let date = Date.FormatStyle(locale: locale, timeZone: zone).weekday(.abbreviated).day().month(.abbreviated)
        let day = withYear ? date.year() : date
        let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: zone)
        let clock = { (d: Date) in "\(d.formatted(time)) \(zone.abbreviation(for: d) ?? "") (\(Format.zulu(d)))" }
        switch (from, to) {
        case let (from?, to?):
            let sameDay = calendar.isDate(from, inSameDayAs: to)
            return "\(from.formatted(day)), \(clock(from)) – \(sameDay ? "" : "\(to.formatted(day)), ")\(clock(to))"
        case let (from?, nil): return "From \(from.formatted(day)), \(clock(from)) until further notice"
        case let (nil, to?): return "Until \(to.formatted(day)), \(clock(to))"
        default: return nil
        }
    }
}

extension Planner {
    /// Every TFR tfr.faa.gov lists now and to come (/api/tfrs).
    static func tfrs() async throws -> [APITfr] {
        try await call { try await $0.tfrs(.init()).ok.body.json }.tfrs
    }
}
