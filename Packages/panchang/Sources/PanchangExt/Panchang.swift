// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import Foundation

/// Where the panchang is reckoned: a latitude and longitude (east positive) and the time zone its clock times are shown in.
struct Place: Equatable {
    var lat: Double, lon: Double, zone: TimeZone
    var coords: (lat: Double, lon: Double) { (lat, lon) }
}

/// The Hindu almanac for one day at one place, the way a printed panchang gives it: each limb as it stands at local sunrise, with the
/// moment it ends; the Sun and the Moon; the day's eight-part and fifteen-part windows; the lunar month (amanta) and the festivals.
struct Day: Equatable {
    /// a limb: its index in its list of names and the moment it gives way to the next
    struct Limb: Equatable { var index: Int; var end: Date }
    var key: String                         // yyyy-MM-dd in the place's zone
    var start: Date                         // local midnight
    var sunrise: Date?, sunset: Date?, moonrise: Date?, moonset: Date?
    var tithi: Limb                         // 0..<30: 0...14 Shukla Pratipada to Purnima, 15...29 Krishna Pratipada to Amavasya
    var nakshatra: Limb                     // 0..<27
    var yoga: Limb                          // 0..<27
    var karana: Int                         // 0..<11, `Names.karana`
    var rahu: DateInterval?, yama: DateInterval?, gulika: DateInterval?, abhijit: DateInterval?, brahma: DateInterval?
    var month: Int                          // 0..<12 from Chaitra
    var adhika: Bool                        // a leap month: no sankranti in it
    var samvat: Int                         // Vikram Samvat year
    var sankranti: Int?                     // the rashi the Sun enters on this day, if it does
    var festivals: [String] = []

    var shukla: Bool { tithi.index < 15 }
}

enum Names {
    static let tithi = ["Pratipada", "Dwitiya", "Tritiya", "Chaturthi", "Panchami", "Shashthi", "Saptami", "Ashtami", "Navami", "Dashami",
                        "Ekadashi", "Dwadashi", "Trayodashi", "Chaturdashi", "Purnima"]
    static func tithi(_ i: Int) -> String { i == 29 ? "Amavasya" : tithi[i % 15] }
    static let nakshatra = ["Ashwini", "Bharani", "Krittika", "Rohini", "Mrigashira", "Ardra", "Punarvasu", "Pushya", "Ashlesha", "Magha",
                            "Purva Phalguni", "Uttara Phalguni", "Hasta", "Chitra", "Swati", "Vishakha", "Anuradha", "Jyeshtha", "Mula",
                            "Purva Ashadha", "Uttara Ashadha", "Shravana", "Dhanishtha", "Shatabhisha", "Purva Bhadrapada", "Uttara Bhadrapada", "Revati"]
    static let yoga = ["Vishkambha", "Priti", "Ayushmana", "Saubhagya", "Shobhana", "Atiganda", "Sukarma", "Dhriti", "Shula", "Ganda",
                       "Vriddhi", "Dhruva", "Vyaghata", "Harshana", "Vajra", "Siddhi", "Vyatipata", "Variyana", "Parigha", "Shiva",
                       "Siddha", "Sadhya", "Shubha", "Shukla", "Brahma", "Indra", "Vaidhriti"]
    /// the seven movable karanas, then the four fixed ones
    static let karana = ["Bava", "Balava", "Kaulava", "Taitila", "Garaja", "Vanija", "Vishti", "Shakuni", "Chatushpada", "Naga", "Kimstughna"]
    static let month = ["Chaitra", "Vaishakha", "Jyeshtha", "Ashadha", "Shravana", "Bhadrapada", "Ashwina", "Kartika", "Margashirsha",
                        "Pausha", "Magha", "Phalguna"]
    static let rashi = ["Mesha", "Vrishabha", "Mithuna", "Karka", "Simha", "Kanya", "Tula", "Vrishchika", "Dhanu", "Makara", "Kumbha", "Meena"]
}

enum Panchang {
    static let span27 = 360.0 / 27

    /// Lahiri ayanamsa, degrees: 23.854° at 2000.0, growing 50.29″ a year.
    static func ayanamsa(_ jd: Double) -> Double { 23.854 + (jd - 2451545) / 365.25 * 0.0139685 }

    static func moonSidereal(_ jd: Double) -> Double { Astro.mod360(Astro.moon(jd, full: false).lon - ayanamsa(jd)) }
    static func sunSidereal(_ jd: Double) -> Double { Astro.mod360(Astro.sun(jd).lon - ayanamsa(jd)) }
    static func yogaAngle(_ jd: Double) -> Double {
        let a = ayanamsa(jd)
        return Astro.mod360(Astro.moon(jd, full: false).lon + Astro.sun(jd).lon - 2 * a)
    }

    // MARK: limbs at an instant

    /// The tithi at `jd`, with the moments it began and ends.
    static func tithi(at jd: Double) -> (index: Int, start: Double, end: Double) {
        let k = Int(Astro.elongation(jd) / 12) % 30
        let start = Astro.previous(Astro.elongation, before: jd, target: Double(k) * 12, rate: 12.19)
        let end = Astro.next(Astro.elongation, after: jd, target: Double(k + 1) * 12, rate: 12.19)
        return (k, start, end)
    }

    static func nakshatra(at jd: Double) -> (index: Int, start: Double, end: Double) {
        let k = Int(moonSidereal(jd) / span27) % 27
        return (k, Astro.previous(moonSidereal, before: jd, target: Double(k) * span27, rate: 13.18),
                Astro.next(moonSidereal, after: jd, target: Double(k + 1) * span27, rate: 13.18))
    }

    static func yoga(at jd: Double) -> (index: Int, start: Double, end: Double) {
        let k = Int(yogaAngle(jd) / span27) % 27
        return (k, Astro.previous(yogaAngle, before: jd, target: Double(k) * span27, rate: 14.17),
                Astro.next(yogaAngle, after: jd, target: Double(k + 1) * span27, rate: 14.17))
    }

    /// The karana at `jd`: the sixty half-tithis of a lunar month are Kimstughna, the seven movable karanas eight times over, then Shakuni,
    /// Chatushpada and Naga.
    static func karana(at jd: Double) -> (index: Int, end: Double) {
        let h = Int(Astro.elongation(jd) / 6) % 60
        let i = h == 0 ? 10 : h >= 57 ? h - 50 : (h - 1) % 7
        return (i, Astro.next(Astro.elongation, after: jd, target: Double(h + 1) * 6, rate: 12.19))
    }

    /// The lunar month (amanta: new moon to new moon) that `jd` falls in. It is named for the sign the Sun enters during it (Mesha:
    /// Chaitra, Vrishabha: Vaishakha, ...); a month in which the Sun enters no sign is adhika and takes the next month's name.
    static func month(at jd: Double) -> (index: Int, adhika: Bool, start: Double, end: Double) {
        let a = Astro.previous(Astro.elongation, before: jd, target: 0, rate: 12.19)
        let b = Astro.next(Astro.elongation, after: jd, target: 0, rate: 12.19)
        let ra = Int(sunSidereal(a) / 30) % 12, rb = Int(sunSidereal(b) / 30) % 12
        return ((ra + 1) % 12, ra == rb, a, b)
    }

    // MARK: one day

    /// The calendar of the place's zone, for day keys and weekdays.
    static func calendar(_ zone: TimeZone) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }

    static func key(_ d: Date, _ cal: Calendar) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // Rahu Kalam, Yamaganda and Gulika: which of the eight parts of the daytime each one is (1-based), by weekday (Sunday first).
    private static let rahuPart = [8, 2, 7, 5, 6, 4, 3], yamaPart = [5, 4, 3, 2, 1, 7, 6], gulikaPart = [7, 6, 5, 4, 3, 2, 1]

    /// The day that starts at local midnight `start`. Festivals are not filled in: they need the neighbouring days (`days(from:count:at:)`).
    static func day(_ start: Date, at place: Place) -> Day {
        let cal = calendar(place.zone)
        let j0 = Astro.jd(start), j1 = Astro.jd(cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400))
        let sun = Astro.riseSet({ Astro.sunUp($0, place.coords) }, from: j0, to: j1)
        let moon = Astro.riseSet({ Astro.moonUp($0, place.coords) }, from: j0, to: j1)
        // the limbs are read at sunrise; where the Sun does not rise (polar day or night), at 06:00
        let sr = sun.rise ?? j0 + 0.25
        let t = tithi(at: sr), n = nakshatra(at: sr), y = yoga(at: sr), m = month(at: sr)
        let wd = cal.component(.weekday, from: start) - 1
        var rahu: DateInterval?, yama: DateInterval?, gulika: DateInterval?, abhijit: DateInterval?, brahma: DateInterval?
        if let r = sun.rise, let s = sun.set, s > r {
            let part = (s - r) / 8
            func eighth(_ p: Int) -> DateInterval { DateInterval(start: Astro.date(r + Double(p - 1) * part), end: Astro.date(r + Double(p) * part)) }
            rahu = eighth(rahuPart[wd]); yama = eighth(yamaPart[wd]); gulika = eighth(gulikaPart[wd])
            // Abhijit: the eighth of the fifteen muhurtas of the day
            abhijit = DateInterval(start: Astro.date(r + 7 * (s - r) / 15), end: Astro.date(r + 8 * (s - r) / 15))
            // Brahma Muhurta: the last but one of the fifteen muhurtas of the night before (the previous sunset to this sunrise)
            let prevSet = Astro.riseSet({ Astro.sunUp($0, place.coords) }, from: j0 - 1, to: j0).set ?? j0 - 0.25
            let mu = (r - prevSet) / 15
            brahma = DateInterval(start: Astro.date(r - 2 * mu), end: Astro.date(r - mu))
        }
        // the Vikram Samvat year turns at Chaitra Shukla Pratipada: from January to May only Chaitra, Vaishakha and Jyeshtha are in the new year
        let year = cal.component(.year, from: start), gm = cal.component(.month, from: start)
        let samvat = gm >= 6 || m.index <= 2 ? year + 57 : year + 56
        let r0 = Int(sunSidereal(j0) / 30) % 12, r1 = Int(sunSidereal(j1) / 30) % 12
        return Day(key: key(start, cal), start: start,
                   sunrise: sun.rise.map(Astro.date), sunset: sun.set.map(Astro.date), moonrise: moon.rise.map(Astro.date), moonset: moon.set.map(Astro.date),
                   tithi: .init(index: t.index, end: Astro.date(t.end)), nakshatra: .init(index: n.index, end: Astro.date(n.end)),
                   yoga: .init(index: y.index, end: Astro.date(y.end)), karana: karana(at: sr).index,
                   rahu: rahu, yama: yama, gulika: gulika, abhijit: abhijit, brahma: brahma,
                   month: m.index, adhika: m.adhika, samvat: samvat, sankranti: r0 != r1 ? r1 : nil)
    }

    /// `count` consecutive days from the one that contains `first`, festivals filled in.
    static func days(from first: Date, count: Int, at place: Place) -> [Day] {
        let cal = calendar(place.zone)
        let d0 = cal.startOfDay(for: first)
        // one day either side: a festival on a day depends on the day before (a repeated tithi) and the day after (a skipped one)
        let raw = (-1...count).map { day(cal.date(byAdding: .day, value: $0, to: d0)!, at: place) }
        return (1...count).map { i in
            var d = raw[i]
            d.festivals = Festivals.on(d, before: raw[i - 1], after: raw[i + 1])
            return d
        }
    }
}

/// The festival rules of the panchang this widget replaces, in amanta terms. A festival that lists give in purnimanta reckoning is in the same
/// month in Shukla paksha and on Purnima, and in the month before in Krishna paksha and on Amavasya (Janmashtami, purnimanta Bhadrapada
/// Krishna Ashtami, is amanta Shravana Krishna Ashtami). A tithi is the festival's on the first day it holds at sunrise; a tithi that holds at
/// no sunrise (kshaya) is the festival's on the day it begins. Adhika months carry none.
enum Festivals {
    /// tithi index of Shukla `n` and Krishna `n` (1...15; Shukla 15 is Purnima, Krishna 15 Amavasya)
    private static func s(_ n: Int) -> Int { n - 1 }
    private static func k(_ n: Int) -> Int { n + 14 }

    // (month, tithi, name)
    static let rules: [(Int, Int, String)] = [
        (0, s(1), "Gudi Padwa / Ugadi"), (0, s(8), "Durga Ashtami"), (0, s(9), "Rama Navami"), (0, s(15), "Hanuman Jayanti"),
        (1, s(3), "Akshaya Tritiya"), (1, s(11), "Mohini Ekadashi"), (1, s(15), "Buddha Purnima"),
        (2, s(10), "Ganga Dussehra"), (2, s(11), "Nirjala Ekadashi"),
        (3, s(11), "Devshayani Ekadashi"), (3, s(15), "Guru Purnima"),
        (4, s(3), "Hariyali Teej"), (4, s(5), "Nag Panchami"), (4, s(15), "Raksha Bandhan"), (4, k(8), "Krishna Janmashtami"),
        (4, k(15), "Sarva Pitru Amavasya"),
        (5, s(4), "Ganesh Chaturthi"), (5, s(5), "Rishi Panchami"), (5, s(8), "Radha Ashtami"), (5, s(15), "Bhadrapada Purnima"),
        (6, s(8), "Durga Ashtami"), (6, s(9), "Maha Navami"), (6, s(10), "Vijayadashami"), (6, k(14), "Narak Chaturdashi"),
        (6, k(15), "Diwali"), (6, s(15), "Sharad Purnima"),
        (7, s(1), "Annakut / Govardhan Puja"), (7, s(2), "Bhai Dooj"), (7, s(15), "Kartik Purnima"), (7, k(11), "Geeta Jayanti"),
        (8, s(15), "Datta Jayanti"),
        (9, s(15), "Pausha Purnima"),
        (10, s(5), "Vasant Panchami"), (10, s(7), "Ratha Saptami"), (10, s(15), "Magha Purnima"), (10, k(14), "Maha Shivaratri"),
        (11, s(15), "Holika Dahan"), (11, k(1), "Holi"),
    ]
    /// the same every lunar month
    static let monthly: [(Int, String)] = [
        (s(4), "Vinayaka Chaturthi"), (s(8), "Masik Durga Ashtami"), (s(11), "Shukla Ekadashi"), (k(11), "Krishna Ekadashi"),
        (s(15), "Purnima"), (k(15), "Amavasya"), (k(13), "Pradosh Vrat"), (k(14), "Masik Shivaratri"),
    ]
    /// the monthly ones, which every month has: a day with only these is not marked as a festival day
    static let routine = Set(monthly.map(\.1))
    /// several days: (month, first tithi, last tithi, name), every day whose sunrise tithi is in the range
    static let windows: [(Int, Int, Int, String)] = [
        (0, s(1), s(9), "Chaitra Navratri"), (4, k(1), k(15), "Pitru Paksha"), (6, s(1), s(9), "Sharadiya Navratri"),
    ]

    static func on(_ d: Day, before p: Day, after n: Day) -> [String] {
        var out: [String] = []
        func add(_ s: String) { if !out.contains(s) { out.append(s) } }
        // the tithi at this sunrise, unless the day before already had it at its sunrise
        let held: (tithi: Int, month: Int, adhika: Bool)? = p.tithi.index == d.tithi.index ? nil : (d.tithi.index, d.month, d.adhika)
        // a tithi that begins after this sunrise and is over before the next one; past Amavasya it is in the next month
        var skipped: (tithi: Int, month: Int, adhika: Bool)?
        if n.tithi.index == (d.tithi.index + 2) % 30 {
            let t = (d.tithi.index + 1) % 30
            skipped = t == 0 ? (t, n.month, n.adhika) : (t, d.month, d.adhika)
        }
        let present = [held, skipped].compactMap { $0 }.filter { !$0.adhika }
        for (m, t, name) in rules where present.contains(where: { $0.month == m && $0.tithi == t }) { add(name) }
        for (t, name) in monthly where present.contains(where: { $0.tithi == t }) { add(name) }
        if !d.adhika { for (m, a, b, name) in windows where d.month == m && (a...b).contains(d.tithi.index) { add(name) } }
        if let r = d.sankranti { add(Names.rashi[r] + " Sankranti") }
        return out
    }
}
