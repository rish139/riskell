// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import SwiftUI
import RiskellKit

/// The panchang card. Stage 1 (hover): the almanac now. The year and lunar month, the tithi with how much of it has passed, the other
/// limbs with when they end, the Sun and the Moon, the window of the day that holds now, and what comes next. Stage 2 (click): the card grows
/// down into the month, every day with its sunrise tithi and a tick on a festival, and the chosen day's limbs and festivals under it.
struct PanchangCard: View {
    @ObservedObject private var model = PanchangModel.shared
    @ObservedObject private var minute = PanchangModel.shared.minute
    @ObservedObject private var pop = PopState.shared
    @State private var viewMonth = Date()
    @State private var selected = Date()
    @State private var hoverDay: String?
    @State private var grid: [String: Day] = [:]

    private static let pad: CGFloat = 16
    static let width: CGFloat = 344
    static let glanceH: CGFloat = 344
    static let monthH: CGFloat = 392
    static func size(stage: Int) -> CGSize { CGSize(width: width, height: glanceH + (stage == 2 ? monthH : 0)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let place = model.place, let day = model.today, let live = model.live {
                glance(day, live, place.zone, now: minute.now).frame(height: Self.glanceH, alignment: .top)
                month(place.zone).frame(height: Self.monthH, alignment: .top).opacity(pop.stage == 2 ? 1 : 0)
            } else {
                noPlace.frame(height: Self.glanceH, alignment: .top)
            }
        }
        .padding(.horizontal, Self.pad)
        .frame(width: Self.width, alignment: .topLeading)
        .onAppear { reset() }
        .onChange(of: pop.stage) { _, s in if s == 1 { reset() } else { load() } }
        .onChange(of: pop.card) { _, _ in reset() }
        .onChange(of: viewMonth) { _, _ in load() }
        .onChange(of: model.place) { _, _ in load() }
    }

    private func reset() { viewMonth = Date(); selected = Date(); load() }
    private func load() { if pop.stage == 2, let z = model.place?.zone { let (first, m) = gridStart(z); grid = model.grid(from: first, month: m) } }

    private var noPlace: some View {
        VStack(alignment: .leading, spacing: 8) {
            eyebrow("PANCHANG", right: "")
            Text("No place set").font(Pal.font(14, .bold)).foregroundStyle(Pal.text1)
            Text("The panchang is reckoned for the place in riskell's config.json: set location.lat and location.lon (the weather uses the same).")
                .font(Pal.font(11)).foregroundStyle(Pal.text3).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: text

    private func label(_ s: String, _ size: CGFloat = 9, color: Color = Pal.text4, tracking: CGFloat = 1.4, weight: Font.Weight = .bold) -> some View {
        Text(s).font(Pal.font(size, weight)).tracking(tracking).foregroundStyle(color).lineLimit(1)
    }

    private func eyebrow(_ left: String, right: String) -> some View {
        HStack(spacing: 8) {
            label(left, 10, color: Pal.amberDim, tracking: 2.6).fixedSize()
            Rectangle().fill(Pal.amberGhost).frame(height: 1)
            label(right, 9, color: Pal.text4, tracking: 1.6).fixedSize()
        }.frame(height: 14).padding(.top, Self.pad)
    }

    private func fact(_ code: String, _ value: String) -> some View {
        HStack(spacing: 0) {
            label(code, 9, color: Pal.amberDim, tracking: 1.4).frame(width: 44, alignment: .leading)
            Text(value).font(Pal.font(12)).foregroundStyle(Pal.text1).lineLimit(1)
            Spacer(minLength: 0)
        }.frame(height: 16)
    }

    /// clock time in the place's zone, in the Mac's 12 or 24 hour style; a moment on another day than `ref` carries its weekday
    private static func time(_ d: Date?, _ zone: TimeZone, ref: Date? = nil) -> String {
        guard let d else { return "--:--" }
        let other = ref.map { !Panchang.calendar(zone).isDate($0, inSameDayAs: d) } ?? false
        return format(other ? "EEEjmm" : "jmm", zone).string(from: d)
    }

    /// A formatter for a template (localized: the Mac's order and 12 or 24 hours) or a fixed format, in `zone`; made once and kept, because
    /// the card is redrawn on every hover in the month.
    private static var formatters: [String: DateFormatter] = [:]
    static func format(_ template: String, _ zone: TimeZone, fixed: Bool = false) -> DateFormatter {
        let k = "\(template)|\(fixed)|\(zone.identifier)"
        if let f = formatters[k] { return f }
        let f = DateFormatter()
        f.timeZone = zone
        if fixed { f.dateFormat = template } else { f.setLocalizedDateFormatFromTemplate(template) }
        formatters[k] = f
        return f
    }

    private static func span(_ i: DateInterval?, _ zone: TimeZone) -> String {
        guard let i else { return "--" }
        return time(i.start, zone) + "–" + time(i.end, zone)
    }

    /// "3H 12M", "45M"
    private static func duration(_ s: TimeInterval) -> String {
        let m = Int((s / 60).rounded()), h = m / 60
        return h == 0 ? "\(m)M" : m % 60 == 0 ? "\(h)H" : "\(h)H \(m % 60)M"
    }

    // MARK: glance

    private func glance(_ day: Day, _ live: Live, _ zone: TimeZone, now: Date) -> some View {
        let t = live.tithi.index
        return VStack(alignment: .leading, spacing: 8) {
            eyebrow("PANCHANG", right: "VS \(day.samvat) · \(Names.month[day.month].uppercased())\(day.adhika ? " · ADHIKA" : "")")

            HStack(alignment: .center, spacing: 12) {
                Image(systemName: PanchangFace.phaseSymbol(t)).font(Pal.font(30, .regular)).symbolRenderingMode(.monochrome)
                    .foregroundStyle(Pal.text2).frame(width: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(Names.tithi(t)).font(Pal.font(22, .bold)).foregroundStyle(Pal.text1).lineLimit(1)
                    label("\(t < 15 ? "SHUKLA" : "KRISHNA") PAKSHA · \(t % 15 + 1) OF 15", 10, color: Pal.accent, tracking: 1.4)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    label("TILL", 9, color: Pal.text4, tracking: 1.4, weight: .regular)
                    Text(Self.time(live.tithi.end, zone, ref: now)).font(Pal.font(15, .bold)).foregroundStyle(Pal.text1).lineLimit(1)
                }
            }.frame(height: 50)

            label(day.festivals.isEmpty ? "" : "◈ " + day.festivals.joined(separator: " · ").uppercased(), 11, color: Pal.accent, tracking: 1.2)
                .frame(height: 14)

            VStack(spacing: 3) {
                GeometryReader { g in
                    Capsule().fill(Pal.groove)
                    Capsule().fill(Pal.accent).frame(width: g.size.width * live.tithi.progress(now))
                }.frame(height: 3)
                HStack {
                    label("ELAPSED \(Int((live.tithi.progress(now) * 100).rounded()))%", 9, tracking: 1.2, weight: .regular)
                    Spacer()
                    label("NEXT · \(Names.tithi((t + 1) % 30).uppercased())", 9, color: Pal.amberDim, tracking: 1.2, weight: .regular)
                }
            }

            VStack(spacing: 1) {
                fact("NAK", "\(Names.nakshatra[live.nakshatra.index]) · till \(Self.time(live.nakshatra.end, zone, ref: now))")
                fact("YOG", "\(Names.yoga[live.yoga.index]) · till \(Self.time(live.yoga.end, zone, ref: now))")
                fact("KRN", "\(Names.karana[live.karana.index]) · till \(Self.time(live.karana.end, zone, ref: now))")
                fact("SUN", "↑ \(Self.time(day.sunrise, zone))  ↓ \(Self.time(day.sunset, zone))"
                     + (day.sunrise.flatMap { r in day.sunset.map { " · " + Self.duration($0.timeIntervalSince(r)) } } ?? ""))
                fact("MOON", "↑ \(Self.time(day.moonrise, zone))  ↓ \(Self.time(day.moonset, zone)) · \(Self.illumination(live, now))% lit")
            }

            VStack(alignment: .leading, spacing: 2) {
                let state = Self.muhurta(day, now)
                label("NOW · " + state.text, 9, color: state.warn ? Pal.warn : Pal.accent, tracking: 1.2)
                label("RAHU \(Self.span(day.rahu, zone)) · ABHIJIT \(Self.span(day.abhijit, zone))", 9, color: Pal.text3, tracking: 0.3, weight: .regular)
            }

            Spacer(minLength: 0)
            Rectangle().fill(Pal.amberGhost).frame(height: 1)
            Button { PopState.shared.setStage(pop.stage == 1 ? 2 : 1) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        label("NEXT ASHTAMI · \(Self.countdown(live.ashtami.start, now))", 12, color: Pal.text1, tracking: 1)
                        label(nextFestivalLine(zone), 9, color: model.nextFestival == nil ? Pal.text4 : Pal.accent, tracking: 1.2)
                    }
                    Spacer()
                    label(pop.stage == 2 ? "MONTH ▴" : "MONTH ▾", 10, color: Pal.amberDim, tracking: 1.4)
                }.frame(height: 34).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.bottom, 14)
        }
    }

    private func nextFestivalLine(_ zone: TimeZone) -> String {
        guard let f = model.nextFestival else { return "NO FESTIVAL IN TWO MONTHS" }
        return "NEXT ◈ " + f.festivals.joined(separator: " / ").uppercased() + " · " + Self.format("d MMM", zone, fixed: true).string(from: f.start).uppercased()
    }

    /// how much of the Moon is lit: from the elongation, read off the tithi's progress
    static func illumination(_ live: Live, _ now: Date) -> Int {
        let e = (Double(live.tithi.index) + live.tithi.progress(now)) * 12 * .pi / 180
        return Int(((1 - cos(e)) / 2 * 100).rounded())
    }

    /// "IN 3D 4H", "IN 5H 12M", "IN 40M"
    static func countdown(_ to: Date, _ now: Date) -> String {
        let m = max(0, Int(to.timeIntervalSince(now) / 60)), d = m / 1440, h = m % 1440 / 60
        return d > 0 ? "IN \(d)D \(h)H" : h > 0 ? "IN \(h)H \(m % 60)M" : "IN \(m % 60)M"
    }

    /// The window of the day that holds `now`: Rahu Kalam, Yamaganda and Gulika are warnings; otherwise Brahma or Abhijit Muhurta, or how
    /// much daylight is left, or how long until sunrise.
    static func muhurta(_ day: Day, _ now: Date) -> (text: String, warn: Bool) {
        let windows: [(DateInterval?, String, Bool)] = [(day.rahu, "RAHU KALAM", true), (day.yama, "YAMAGANDA", true), (day.gulika, "GULIKA KALAM", true),
                                                        (day.brahma, "BRAHMA MUHURTA", false), (day.abhijit, "ABHIJIT MUHURTA", false)]
        for (w, name, warn) in windows { if let w, w.contains(now), now < w.end { return ("\(name) · \(duration(w.end.timeIntervalSince(now))) LEFT", warn) } }
        guard let r = day.sunrise, let s = day.sunset else { return ("NO SUNRISE TODAY", false) }
        if now >= r && now < s { return ("DAYLIGHT · \(duration(s.timeIntervalSince(now))) LEFT", false) }
        let next = now < r ? r : r.addingTimeInterval(86400)
        return ("NIGHT · SUNRISE IN \(duration(next.timeIntervalSince(now)))", false)
    }

    // MARK: month

    private static var weekCal: Calendar = { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; c.minimumDaysInFirstWeek = 4; return c }()

    private func cal(_ zone: TimeZone) -> Calendar { var c = Self.weekCal; c.timeZone = zone; return c }

    /// the grid's first day (the Monday on or before the 1st) and the month's key
    private func gridStart(_ zone: TimeZone) -> (Date, String) {
        let c = cal(zone)
        let first = c.date(from: c.dateComponents([.year, .month], from: viewMonth))!
        let lead = (c.component(.weekday, from: first) + 5) % 7
        return (c.date(byAdding: .day, value: -lead, to: first)!, String(Panchang.key(first, c).prefix(7)))
    }

    private func month(_ zone: TimeZone) -> some View {
        let c = cal(zone)
        let first = c.date(from: c.dateComponents([.year, .month], from: viewMonth))!
        let (start, _) = gridStart(zone)
        let today = Date()
        let nowMonth = c.isDate(first, equalTo: today, toGranularity: .month)
        let f = Self.format("MMMM yyyy", zone, fixed: true)
        return VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Pal.amberGhost).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(f.string(from: first).uppercased()).font(Pal.font(14, .bold)).tracking(1.2).foregroundStyle(Pal.text1)
                Spacer()
                nav("‹") { step(-1, c) }
                nav("TODAY", enabled: !nowMonth || !c.isDate(selected, inSameDayAs: today)) { viewMonth = today; selected = today }
                nav("›") { step(1, c) }
            }
            HStack(spacing: 0) {
                ForEach(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"], id: \.self) { d in
                    label(d, 9, color: Pal.text4, tracking: 1.2).frame(maxWidth: .infinity)
                }
            }
            VStack(spacing: 2) {
                ForEach(0..<6, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { col in
                            cell(c.date(byAdding: .day, value: r * 7 + col, to: start)!, in: first, today: today, c)
                        }
                    }
                }
            }
            selectedLines(zone, c)
        }
    }

    private func nav(_ s: String, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label(s, s == "TODAY" ? 9 : 14, color: enabled ? Pal.text3 : Pal.text4.opacity(0.4), tracking: 1.2)
                .padding(.horizontal, 6).frame(height: 22).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!enabled)
    }

    private func step(_ n: Int, _ c: Calendar) { viewMonth = c.date(byAdding: .month, value: n, to: viewMonth) ?? viewMonth }

    private func cell(_ d: Date, in first: Date, today: Date, _ c: Calendar) -> some View {
        let key = Panchang.key(d, c), day = grid[key]
        let inMonth = c.isDate(d, equalTo: first, toGranularity: .month)
        let isToday = c.isDate(d, inSameDayAs: today), isSel = c.isDate(d, inSameDayAs: selected)
        let named = day?.festivals.contains { !Festivals.routine.contains($0) } ?? false
        let shape = RoundedRectangle(cornerRadius: 7)
        return VStack(spacing: 1) {
            Text(String(c.component(.day, from: d)))
                .font(Pal.font(13, isToday ? .bold : .regular))
                .foregroundStyle(isToday ? Pal.accent : !inMonth ? Pal.text4.opacity(0.5) : Pal.text1)
            Text(day.map { PanchangFace.code($0.tithi.index) } ?? " ")
                .font(Pal.font(8, .regular)).tracking(0.4)
                .foregroundStyle(day.map { $0.tithi.index == 14 || $0.tithi.index == 29 } ?? false ? Pal.amberDim : Pal.text4)
                .opacity(inMonth ? 1 : 0.5)
            Capsule().fill(named ? Pal.accent : day?.festivals.isEmpty == false ? Pal.amberDim : .clear).frame(width: 9, height: 2)
        }
        .frame(maxWidth: .infinity).frame(height: 42)
        .background(shape.fill(isSel ? Pal.selected : hoverDay == key ? Pal.hoverFill : .clear))
        .overlay(shape.stroke(isSel ? Pal.selectedLine : isToday ? Pal.accent.opacity(0.35) : .clear, lineWidth: 1))
        .contentShape(Rectangle())
        .onHover { h in if h { hoverDay = key } else if hoverDay == key { hoverDay = nil } }
        .onTapGesture { selected = d; if !inMonth { viewMonth = d } }
        .animation(.easeOut(duration: 0.12), value: hoverDay == key)
        .animation(.easeOut(duration: 0.12), value: isSel)
    }

    /// the chosen day (or the hovered one): its tithi and month, then its festivals or its nakshatra and sunrise
    private func selectedLines(_ zone: TimeZone, _ c: Calendar) -> some View {
        let key = hoverDay ?? Panchang.key(selected, c), day = grid[key]
        let f = Self.format("EEE d", zone, fixed: true)
        let date = day?.start ?? selected
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                label(f.string(from: date).uppercased(), 12, color: Pal.text1, tracking: 1.2)
                if let day {
                    label("\(Names.tithi(day.tithi.index).uppercased()) · \(day.shukla ? "SHUKLA" : "KRISHNA")", 9, color: Pal.accent, tracking: 1.2)
                    Spacer()
                    label("\(Names.month[day.month].uppercased())\(day.adhika ? " (ADHIKA)" : "")", 9, color: Pal.text4, tracking: 1.2, weight: .regular)
                }
            }
            if let day {
                if day.festivals.isEmpty {
                    label("\(Names.nakshatra[day.nakshatra.index].uppercased()) · ↑ \(Self.time(day.sunrise, zone))  ↓ \(Self.time(day.sunset, zone))",
                          9, color: Pal.text3, tracking: 1, weight: .regular)
                } else {
                    label("◈ " + day.festivals.joined(separator: " · ").uppercased(), 9, color: Pal.accent, tracking: 1.1)
                }
            }
        }.padding(.top, 4)
    }
}
