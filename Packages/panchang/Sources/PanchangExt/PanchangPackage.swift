// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import SwiftUI
import RiskellKit

/// What the package exports: one atom, the panchang.
public enum PanchangPackage: RiskellPackage {
    public static var atoms: [any CustomAtom.Type] { [PanchangAtom.self] }
}

/// The Hindu almanac for the place in config.json, computed on this Mac from the positions of the Sun and the Moon (no network, no files):
/// the tithi now on the bar, and a card with the day's panchang that grows into the month with its festivals. It wakes once a minute while it
/// is on a showing bar, and computes only when a limb ends or the date turns.
public struct PanchangAtom: CustomAtom {
    public static let meta = AtomMeta(id: "panchang", name: "Panchang", priority: 3, maxWidth: 200)
    public init() {}
    public func horizontal(_ env: Env) -> some View { PanchangFace(vertical: false) }
    public func vertical(_ env: Env) -> some View { PanchangFace(vertical: true) }
    public var card: Card? { Card(id: "panchang", size: { PanchangCard.size(stage: $0) }) { PanchangCard() } }
    public func activate(_ env: Env) -> (() -> Void)? {
        env.repeating(.seconds(60)) { PanchangModel.shared.tick(env.config) }
    }
}

/// PANCHANG: the Moon's phase and the tithi now, over its paksha and number ("SHUKLA 8"), or over today's festival in the accent when there
/// is one (the monthly observances, such as Ekadashi or Purnima, are the tithi itself and do not count). On a strip: the phase over a short
/// code ("S8", "K14", "PUR", "AMA"), with an accent dot on a festival day. Hover opens the card; a click opens it with the month.
struct PanchangFace: View {
    @ObservedObject private var model = PanchangModel.shared
    @State private var hot = false
    let vertical: Bool

    var body: some View {
        Group {
            if let live = model.live {
                let t = live.tithi.index, fest = model.today?.festivals.first { !Festivals.routine.contains($0) }
                if vertical {
                    VStack(spacing: 3) {
                        phase(t, fest != nil)
                        Text(Self.code(t)).font(Pal.font(12, .bold)).foregroundStyle(hot ? Pal.accent : Pal.text1).fixedSize()
                        Circle().fill(fest != nil ? Pal.accent : .clear).frame(width: 4, height: 4)
                    }
                    .frame(width: 40).padding(.vertical, 4)
                } else {
                    HStack(spacing: T.gap) {
                        phase(t, fest != nil)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Names.tithi(t)).font(Pal.font(12, .bold)).foregroundStyle(hot ? Pal.accent : Pal.text1).lineLimit(1)
                            Cap(text: (fest ?? "\(t < 15 ? "SHUKLA" : "KRISHNA") \(t % 15 + 1)").uppercased(), hot: hot, tone: fest != nil ? Pal.accent : nil)
                                .lineLimit(1)
                        }
                        .fixedSize()
                    }
                    .frame(height: G.pill)
                }
            } else if vertical {
                Text("--").font(T.value).foregroundStyle(Pal.text3).frame(width: 40)
            } else {
                Text("Panchang --").font(Pal.font(12)).foregroundStyle(Pal.text3).frame(height: G.pill)
            }
        }
        .animation(.easeOut(duration: 0.15), value: hot)
        .popout("panchang", edge: .below, hot: $hot, click: true)
    }

    private func phase(_ t: Int, _ fest: Bool) -> some View {
        Image(systemName: Self.phaseSymbol(t)).font(Pal.font(15, .semibold)).symbolRenderingMode(.monochrome)
            .foregroundStyle(fest ? Pal.accent : hot ? Pal.text1 : Pal.text2)
            .scaleEffect(hot ? 1.12 : 1).frame(width: 20, height: 18)
    }

    /// "S8", "K14"; Purnima and Amavasya by name
    static func code(_ t: Int) -> String { t == 14 ? "PUR" : t == 29 ? "AMA" : "\(t < 15 ? "S" : "K")\(t % 15 + 1)" }

    /// The SF Symbol for the Moon's phase in tithi `t`: the elongation at its middle, in eighths of the circle.
    static func phaseSymbol(_ t: Int) -> String {
        let names = ["new.moon", "waxing.crescent", "first.quarter", "waxing.gibbous", "full.moon", "waning.gibbous", "last.quarter", "waning.crescent"]
        return "moonphase." + names[Int((Double(t) + 0.5) * 12 / 45 + 0.5) % 8]
    }
}
