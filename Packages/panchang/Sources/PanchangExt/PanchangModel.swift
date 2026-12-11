// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import Foundation
import RiskellKit

/// A limb as it stands now: its index and the moments it began and ends.
struct Span: Equatable {
    var index: Int, start: Date, end: Date
    func progress(_ now: Date) -> Double { max(0, min(1, now.timeIntervalSince(start) / max(1, end.timeIntervalSince(start)))) }
}

/// The limbs at this moment (not at sunrise, as a day's are), with their spans.
struct Live: Equatable {
    var tithi: Span, nakshatra: Span, yoga: Span, karana: Span
    var ashtami: DateInterval                   // the next Ashtami (Shukla or Krishna) that has not begun
    /// when any of these changes: nothing needs computing before then
    var until: Date { [tithi.end, nakshatra.end, yoga.end, karana.end, ashtami.start].min()! }
}

/// The almanac for the bar and the card. Everything is computed here, in a few milliseconds, and only when something changes: the date turns,
/// a limb ends, or the place moves. The face observes this object (it publishes a handful of times a day); the card also observes `minute`.
final class PanchangModel: ObservableObject {
    static let shared = PanchangModel()

    @Published private(set) var place: Place?
    @Published private(set) var today: Day?
    @Published private(set) var live: Live?
    @Published private(set) var nextFestival: Day?
    let minute = PanchangMinute()
    private var months: [String: [String: Day]] = [:]        // the month grids, by "yyyy-MM": a place change empties it

    /// The place from riskell's config.json (`location.lat`, `location.lon`, as the weather uses) and this Mac's time zone.
    static func place(_ config: HostConfig) -> Place? {
        guard let lat = config.number("location.lat"), let lon = config.number("location.lon") else { return nil }
        return Place(lat: lat, lon: lon, zone: .current)
    }

    /// Once a minute while the atom is on a showing bar.
    func tick(_ config: HostConfig) {
        let now = Date()
        minute.set(now)
        let p = Self.place(config)
        if p != place { place = p; months = [:]; today = nil; live = nil; nextFestival = nil }
        guard let p else { return }
        let cal = Panchang.calendar(p.zone)
        if today?.key != Panchang.key(now, cal) {
            today = Panchang.days(from: now, count: 1, at: p).first
            nextFestival = Self.nextFestival(after: now, at: p)
        }
        if live.map({ now >= $0.until }) ?? true { live = Self.live(now) }
    }

    static func live(_ now: Date) -> Live {
        let j = Astro.jd(now)
        func span(_ s: (index: Int, start: Double, end: Double)) -> Span { Span(index: s.index, start: Astro.date(s.start), end: Astro.date(s.end)) }
        let t = Panchang.tithi(at: j), k = Panchang.karana(at: j)
        let kStart = Astro.previous(Astro.elongation, before: j, target: Double(Int(Astro.elongation(j) / 6)) * 6, rate: 12.19)
        // Ashtami begins when the elongation reaches 84° (Shukla) or 264° (Krishna) and lasts 12°
        let shukla = Astro.next(Astro.elongation, after: j, target: 84, rate: 12.19), krishna = Astro.next(Astro.elongation, after: j, target: 264, rate: 12.19)
        let a = min(shukla, krishna)
        let aEnd = Astro.next(Astro.elongation, after: a, target: shukla < krishna ? 96 : 276, rate: 12.19)
        return Live(tithi: span(t), nakshatra: span(Panchang.nakshatra(at: j)), yoga: span(Panchang.yoga(at: j)),
                    karana: Span(index: k.index, start: Astro.date(kStart), end: Astro.date(k.end)),
                    ashtami: DateInterval(start: Astro.date(a), end: Astro.date(aEnd)))
    }

    /// The first day after today with any festival or observance. A month has several, so two weeks nearly always find one; an adhika month
    /// has none, so the search goes on for up to two months.
    static func nextFestival(after now: Date, at p: Place) -> Day? {
        let cal = Panchang.calendar(p.zone)
        for chunk in 0..<4 {
            let first = cal.date(byAdding: .day, value: 1 + chunk * 16, to: now)!
            if let d = Panchang.days(from: first, count: 16, at: p).first(where: { !$0.festivals.isEmpty }) { return d }
        }
        return nil
    }

    /// The days of the 6-week grid that shows the month of `first` (which is the grid's first day), by key; computed once per month and place.
    func grid(from first: Date, month: String) -> [String: Day] {
        if let m = months[month] { return m }
        guard let p = place else { return [:] }
        let days = Panchang.days(from: first, count: 42, at: p)
        let m = Dictionary(uniqueKeysWithValues: days.map { ($0.key, $0) })
        if months.count > 12 { months = [:] }
        months[month] = m
        return m
    }
}

/// The minute, for the card's live figures (the tithi's progress, the countdowns, the muhurta now).
final class PanchangMinute: ObservableObject {
    @Published private(set) var now = Date()
    func set(_ d: Date) { now = d }
}
