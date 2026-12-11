// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import Foundation

/// The panchang against published values, for Dresden (51.0504 N, 13.7373 E, Europe/Berlin): the festival days of 2026 as DrikPanchang
/// lists them, and DrikPanchang's limbs for 28 August 2026 (tithi, nakshatra and yoga to the minute it gives, within 2 minutes; the Sun
/// within 2). It also reports how long a year takes. The app draws the cases.
public enum PanchangSelfTest {
    static let festivals2026: [(String, String)] = [
        ("2026-01-14", "Makara Sankranti"), ("2026-01-23", "Vasant Panchami"), ("2026-03-03", "Holika Dahan"), ("2026-03-04", "Holi"),
        ("2026-03-19", "Gudi Padwa / Ugadi"), ("2026-03-26", "Rama Navami"), ("2026-04-01", "Hanuman Jayanti"), ("2026-04-14", "Mesha Sankranti"),
        ("2026-05-01", "Buddha Purnima"), ("2026-07-29", "Guru Purnima"), ("2026-09-04", "Krishna Janmashtami"), ("2026-09-14", "Ganesh Chaturthi"),
        ("2026-10-21", "Vijayadashami"), ("2026-11-07", "Narak Chaturdashi"), ("2026-11-08", "Diwali"), ("2026-11-24", "Kartik Purnima"),
        ("2026-12-23", "Datta Jayanti"),
    ]

    public static func cases() -> [(name: String, ok: Bool, detail: String?)] {
        let zone = TimeZone(identifier: "Europe/Berlin")!
        let place = Place(lat: 51.0504, lon: 13.7373, zone: zone)
        let cal = Panchang.calendar(zone)
        let t = DispatchTime.now().uptimeNanoseconds
        let year = Panchang.days(from: cal.date(from: DateComponents(year: 2026, month: 1, day: 1))!, count: 365, at: place)
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6
        let byKey = Dictionary(uniqueKeysWithValues: year.map { ($0.key, $0) })
        let missed = festivals2026.filter { !(byKey[$0.0]?.festivals.contains($0.1) ?? false) }
        var out: [(String, Bool, String?)] = [
            ("a year of days", year.count == 365, String(format: "%.0f ms", ms)),
            ("2026 festivals on DrikPanchang's days", missed.isEmpty,
             missed.isEmpty ? "\(festivals2026.count) of \(festivals2026.count)" : missed.map { "\($0.1) not on \($0.0)" }.joined(separator: "; ")),
        ]
        guard let d = byKey["2026-08-28"] else { return out + [("28 Aug 2026", false, "no such day")] }
        func at(_ hm: String) -> Date {
            let p = hm.split(separator: ":").compactMap { Int($0) }
            return cal.date(bySettingHour: p[0], minute: p[1], second: 0, of: d.start)!
        }
        // a limb that ends after midnight ends on the next day
        func near(_ a: Date?, _ hm: String, next: Bool = false) -> (Bool, String) {
            guard let a else { return (false, "none") }
            let want = next ? at(hm).addingTimeInterval(86400) : at(hm)
            let off = a.timeIntervalSince(want) / 60
            return (abs(off) <= 2, String(format: "%+.0f min", off))
        }
        let checks: [(String, Bool, (Bool, String))] = [
            ("tithi Purnima till 06:18", d.tithi.index == 14, near(d.tithi.end, "06:18")),
            ("nakshatra Shatabhisha till 23:43", d.nakshatra.index == 23, near(d.nakshatra.end, "23:43")),
            ("yoga Sukarma till 03:06", d.yoga.index == 6, near(d.yoga.end, "03:06", next: true)),
            ("karana Bava", d.karana == 0, (true, Names.karana[d.karana])),
            ("sunrise 06:12", true, near(d.sunrise, "06:12")),
            ("sunset 20:00", true, near(d.sunset, "20:00")),
            ("Rahu Kalam from 11:22", true, near(d.rahu?.start, "11:22")),
        ]
        out += checks.map { ("28 Aug 2026 " + $0.0, $0.1 && $0.2.0, $0.2.1) }
        return out
    }
}
