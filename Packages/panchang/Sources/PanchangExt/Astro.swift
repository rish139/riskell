// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import Foundation

/// Where the Sun and the Moon are, from the series in Meeus, *Astronomical Algorithms* (2nd ed.): the Sun from chapter 25 (about 0.01°),
/// the Moon from chapter 47 (about 10″ in longitude), nutation and obliquity from chapter 22, sidereal time from chapter 12. Longitudes are
/// apparent and of the date, which is what a panchang subtracts the ayanamsa from. Times are Julian Days in UT; the series take TT.
/// Everything is a pure function of the time: no ephemeris file, no network, no state.
enum Astro {
    static let rad = Double.pi / 180

    static func jd(_ d: Date) -> Double { d.timeIntervalSince1970 / 86400 + 2440587.5 }
    static func date(_ jd: Double) -> Date { Date(timeIntervalSince1970: (jd - 2440587.5) * 86400) }

    /// TT - UT. It is about 69 s in the 2020s and drifts by a second or two a decade; a few seconds move the Moon by about 1″, so a constant is enough.
    static let deltaT = 69.0 / 86400

    static func mod360(_ x: Double) -> Double { let r = x.truncatingRemainder(dividingBy: 360); return r < 0 ? r + 360 : r }
    /// An angle as the shortest turn, in (-180, 180].
    static func turn(_ x: Double) -> Double { let r = mod360(x); return r > 180 ? r - 360 : r }

    /// Julian centuries of TT since J2000.
    private static func centuries(_ jdUT: Double) -> Double { (jdUT + deltaT - 2451545) / 36525 }

    /// Nutation in longitude and the true obliquity, in degrees (Meeus 22, the short form: 0.5″ and 0.1″).
    static func nutation(_ T: Double) -> (dpsi: Double, eps: Double) {
        let om = (125.04452 - 1934.136261 * T) * rad
        let l = (280.4665 + 36000.7698 * T) * rad, lm = (218.3165 + 481267.8813 * T) * rad
        let dpsi = (-17.20 * sin(om) - 1.32 * sin(2 * l) - 0.23 * sin(2 * lm) + 0.21 * sin(2 * om)) / 3600
        let deps = (9.20 * cos(om) + 0.57 * cos(2 * l) + 0.10 * cos(2 * lm) - 0.09 * cos(2 * om)) / 3600
        let eps0 = 23.439291111 - (46.8150 * T + 0.00059 * T * T - 0.001813 * T * T * T) / 3600
        return (dpsi, eps0 + deps)
    }

    /// The Sun's apparent longitude (degrees) and distance (AU).
    static func sun(_ jdUT: Double) -> (lon: Double, dist: Double) {
        let T = centuries(jdUT)
        let l0 = 280.46646 + 36000.76983 * T + 0.0003032 * T * T
        let m = (357.52911 + 35999.05029 * T - 0.0001537 * T * T) * rad
        let e = 0.016708634 - 0.000042037 * T - 0.0000001267 * T * T
        let c = (1.914602 - 0.004817 * T - 0.000014 * T * T) * sin(m) + (0.019993 - 0.000101 * T) * sin(2 * m) + 0.000289 * sin(3 * m)
        let r = 1.000001018 * (1 - e * e) / (1 + e * cos(m + c * rad))
        let lon = l0 + c + nutation(T).dpsi - 20.4898 / 3600 / r
        return (mod360(lon), r)
    }

    // Meeus table 47.A: D, M, M', F, then the longitude term (1e-6 degree) and the distance term (1e-3 km).
    private static let lr: [(Int8, Int8, Int8, Int8, Int32, Int32)] = [
        (0, 0, 1, 0, 6288774, -20905355), (2, 0, -1, 0, 1274027, -3699111), (2, 0, 0, 0, 658314, -2955968), (0, 0, 2, 0, 213618, -569925),
        (0, 1, 0, 0, -185116, 48888), (0, 0, 0, 2, -114332, -3149), (2, 0, -2, 0, 58793, 246158), (2, -1, -1, 0, 57066, -152138),
        (2, 0, 1, 0, 53322, -170733), (2, -1, 0, 0, 45758, -204586), (0, 1, -1, 0, -40923, -129620), (1, 0, 0, 0, -34720, 108743),
        (0, 1, 1, 0, -30383, 104755), (2, 0, 0, -2, 15327, 10321), (0, 0, 1, 2, -12528, 0), (0, 0, 1, -2, 10980, 79661),
        (4, 0, -1, 0, 10675, -34782), (0, 0, 3, 0, 10034, -23210), (4, 0, -2, 0, 8548, -21636), (2, 1, -1, 0, -7888, 24208),
        (2, 1, 0, 0, -6766, 30824), (1, 0, -1, 0, -5163, -8379), (1, 1, 0, 0, 4987, -16675), (2, -1, 1, 0, 4036, -12831),
        (2, 0, 2, 0, 3994, -10445), (4, 0, 0, 0, 3861, -11650), (2, 0, -3, 0, 3665, 14403), (0, 1, -2, 0, -2689, -7003),
        (2, 0, -1, 2, -2602, 0), (2, -1, -2, 0, 2390, 10056), (1, 0, 1, 0, -2348, 6322), (2, -2, 0, 0, 2236, -9884),
        (0, 1, 2, 0, -2120, 5751), (0, 2, 0, 0, -2069, 0), (2, -2, -1, 0, 2048, -4950), (2, 0, 1, -2, -1773, 4130),
        (2, 0, 0, 2, -1595, 0), (4, -1, -1, 0, 1215, -3958), (0, 0, 2, 2, -1110, 0), (3, 0, -1, 0, -892, 3258),
        (2, 1, 1, 0, -810, 2616), (4, -1, -2, 0, 759, -1897), (0, 2, -1, 0, -713, -2117), (2, 2, -1, 0, -700, 2354),
        (2, 1, -2, 0, 691, 0), (2, -1, 0, -2, 596, 0), (4, 0, 1, 0, 549, -1423), (0, 0, 4, 0, 537, -1117),
        (4, -1, 0, 0, 520, -1571), (1, 0, -2, 0, -487, -1739), (2, 1, 0, -2, -399, 0), (0, 0, 2, -2, -381, -4421),
        (1, 1, 1, 0, 351, 0), (3, 0, -2, 0, -340, 0), (4, 0, -3, 0, 330, 0), (2, -1, 2, 0, 327, 0),
        (0, 2, 1, 0, -323, 1165), (1, 1, -1, 0, 299, 0), (2, 0, 3, 0, 294, 0), (2, 0, -1, -2, 0, 8752),
    ]
    // Meeus table 47.B: D, M, M', F, then the latitude term (1e-6 degree).
    private static let b: [(Int8, Int8, Int8, Int8, Int32)] = [
        (0, 0, 0, 1, 5128122), (0, 0, 1, 1, 280602), (0, 0, 1, -1, 277693), (2, 0, 0, -1, 173237), (2, 0, -1, 1, 55413),
        (2, 0, -1, -1, 46271), (2, 0, 0, 1, 32573), (0, 0, 2, 1, 17198), (2, 0, 1, -1, 9266), (0, 0, 2, -1, 8822),
        (2, -1, 0, -1, 8216), (2, 0, -2, -1, 4324), (2, 0, 1, 1, 4200), (2, 1, 0, -1, -3359), (2, -1, -1, 1, 2463),
        (2, -1, 0, 1, 2211), (2, -1, -1, -1, 2065), (0, 1, -1, -1, -1870), (4, 0, -1, -1, 1828), (0, 1, 0, 1, -1794),
        (0, 0, 0, 3, -1749), (0, 1, -1, 1, -1565), (1, 0, 0, 1, -1491), (0, 1, 1, 1, -1475), (0, 1, 1, -1, -1410),
        (0, 1, 0, -1, -1344), (1, 0, 0, -1, -1335), (0, 0, 3, 1, 1107), (4, 0, 0, -1, 1021), (4, 0, -1, 1, 833),
        (0, 0, 1, -3, 777), (4, 0, -2, 1, 671), (2, 0, 0, -3, 607), (2, 0, 2, -1, 596), (2, -1, 1, -1, 491),
        (2, 0, -2, 1, -451), (0, 0, 3, -1, 439), (2, 0, 2, 1, 422), (2, 0, -3, -1, 421), (2, 1, -1, 1, -366),
        (2, 1, 0, 1, -351), (4, 0, 0, 1, 331), (2, -1, 1, 1, 315), (2, -2, 0, -1, 302), (0, 0, 1, 3, -283),
        (2, 1, 1, -1, -229), (1, 1, 0, -1, 223), (1, 1, 0, 1, 223), (0, 1, -2, -1, -220), (2, 1, -1, -1, -220),
        (1, 0, 1, 1, -185), (2, -1, -2, -1, 181), (0, 1, 2, 1, -177), (4, 0, -2, -1, 176), (4, -1, -1, -1, 166),
        (1, 0, 1, -1, -164), (4, 0, 1, -1, 132), (1, 0, -1, -1, -119), (4, -1, 0, -1, 115), (2, -2, 0, 1, 107),
    ]

    /// The Moon's apparent longitude and latitude (degrees) and distance (km). `full` false skips the latitude and distance, which only
    /// rising and setting need.
    static func moon(_ jdUT: Double, full: Bool = true) -> (lon: Double, lat: Double, dist: Double) {
        let T = centuries(jdUT), T2 = T * T, T3 = T2 * T, T4 = T3 * T
        let lp = 218.3164477 + 481267.88123421 * T - 0.0015786 * T2 + T3 / 538841 - T4 / 65194000
        let d = (297.8501921 + 445267.1114034 * T - 0.0018819 * T2 + T3 / 545868 - T4 / 113065000) * rad
        let m = (357.5291092 + 35999.0502909 * T - 0.0001536 * T2 + T3 / 24490000) * rad
        let mp = (134.9633964 + 477198.8675055 * T + 0.0087414 * T2 + T3 / 69699 - T4 / 14712000) * rad
        let f = (93.2720950 + 483202.0175233 * T - 0.0036539 * T2 - T3 / 3526000 + T4 / 863310000) * rad
        let a1 = (119.75 + 131.849 * T) * rad, a2 = (53.09 + 479264.290 * T) * rad, a3 = (313.45 + 481266.484 * T) * rad
        let e = 1 - 0.002516 * T - 0.0000074 * T2
        func ecc(_ k: Int8) -> Double { k == 0 ? 1 : abs(k) == 1 ? e : e * e }
        var sl = 0.0, sr = 0.0
        for t in lr {
            let arg = Double(t.0) * d + Double(t.1) * m + Double(t.2) * mp + Double(t.3) * f
            let w = ecc(t.1)
            sl += Double(t.4) * w * sin(arg)
            if full, t.5 != 0 { sr += Double(t.5) * w * cos(arg) }
        }
        let lpr = lp * rad
        sl += 3958 * sin(a1) + 1962 * sin(lpr - f) + 318 * sin(a2)
        let lon = mod360(lp + sl / 1e6 + nutation(T).dpsi)
        guard full else { return (lon, 0, 385000.56) }
        var sb = 0.0
        for t in b { sb += Double(t.4) * ecc(t.1) * sin(Double(t.0) * d + Double(t.1) * m + Double(t.2) * mp + Double(t.3) * f) }
        sb += -2235 * sin(lpr) + 382 * sin(a3) + 175 * sin(a1 - f) + 175 * sin(a1 + f) + 127 * sin(lpr - mp) - 115 * sin(lpr + mp)
        return (lon, sb / 1e6, 385000.56 + sr / 1000)
    }

    /// The Moon's longitude minus the Sun's, 0..<360: the elongation a tithi is a twelfth of.
    static func elongation(_ jdUT: Double) -> Double { mod360(moon(jdUT, full: false).lon - sun(jdUT).lon) }

    // MARK: rising and setting

    /// Greenwich apparent sidereal time, degrees.
    private static func gast(_ jdUT: Double) -> Double {
        let t = (jdUT - 2451545) / 36525
        let mean = 280.46061837 + 360.98564736629 * (jdUT - 2451545) + 0.000387933 * t * t - t * t * t / 38710000
        let n = nutation(t)
        return mod360(mean + n.dpsi * cos(n.eps * rad))
    }

    /// Geocentric altitude (degrees) of a body at ecliptic `lon`/`lat` for an observer at `lat`/`lon` (east positive).
    private static func altitude(_ jdUT: Double, eclLon: Double, eclLat: Double, at place: (lat: Double, lon: Double)) -> Double {
        let eps = nutation(centuries(jdUT)).eps * rad, l = eclLon * rad, bt = eclLat * rad
        let ra = atan2(sin(l) * cos(eps) - tan(bt) * sin(eps), cos(l))
        let dec = asin(sin(bt) * cos(eps) + cos(bt) * sin(eps) * sin(l))
        let h = (gast(jdUT) + place.lon) * rad - ra, phi = place.lat * rad
        return asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h)) / rad
    }

    /// The Sun's centre against its standard altitude, -0.8333° (refraction and semi-diameter): positive while it is up.
    static func sunUp(_ jdUT: Double, _ place: (lat: Double, lon: Double)) -> Double {
        altitude(jdUT, eclLon: sun(jdUT).lon, eclLat: 0, at: place) + 0.8333
    }

    /// The Moon's centre against its standard altitude, 0.7275 × parallax - 0.5667° (Meeus 15): positive while it is up.
    static func moonUp(_ jdUT: Double, _ place: (lat: Double, lon: Double)) -> Double {
        let p = moon(jdUT)
        let parallax = asin(6378.14 / p.dist) / rad
        return altitude(jdUT, eclLon: p.lon, eclLat: p.lat, at: place) - (0.7275 * parallax - 0.5667)
    }

    /// The first rising and the first setting of `up` in [from, to): sampled every hour, then halved to under a second.
    static func riseSet(_ up: (Double) -> Double, from: Double, to: Double) -> (rise: Double?, set: Double?) {
        var rise: Double?, set: Double?
        let step = 1.0 / 24
        var t0 = from, v0 = up(t0)
        while t0 < to, rise == nil || set == nil {
            let t1 = min(t0 + step, to), v1 = up(t1)
            if (v0 < 0) != (v1 < 0) {
                var a = t0, b = t1, va = v0
                for _ in 0..<17 {
                    let mid = (a + b) / 2, vm = up(mid)
                    if (vm < 0) == (va < 0) { a = mid; va = vm } else { b = mid }
                }
                let t = (a + b) / 2
                if v0 < 0 { rise = rise ?? t } else { set = set ?? t }
            }
            t0 = t1; v0 = v1
        }
        return (rise, set)
    }

    // MARK: when an angle reaches a value

    /// The next time (after `jdUT`) at which the steadily increasing angle `f` reaches `target`. `rate` is its mean speed in degrees a day;
    /// the solver corrects by the angle still to go over that speed, so it converges for anything whose speed stays within a third of it.
    static func next(_ f: (Double) -> Double, after jdUT: Double, target: Double, rate: Double) -> Double {
        var t = jdUT + mod360(target - f(jdUT)) / rate
        for _ in 0..<40 {
            let d = turn(target - f(t))
            t += d / rate
            if abs(d) < 1e-6 { break }
        }
        return t
    }

    /// The last time (at or before `jdUT`) at which `f` was at `target`.
    static func previous(_ f: (Double) -> Double, before jdUT: Double, target: Double, rate: Double) -> Double {
        var t = jdUT - mod360(f(jdUT) - target) / rate
        for _ in 0..<40 {
            let d = turn(target - f(t))
            t += d / rate
            if abs(d) < 1e-6 { break }
        }
        return t
    }
}
