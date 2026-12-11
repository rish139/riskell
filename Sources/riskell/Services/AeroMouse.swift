import AppKit
import RiskellKit
import RiskellWM

extension AppConfig {
    /// `aerospace.pauseFocusFollowsMouse` in config.json (default true): whether riskell may switch AeroSpace's focus-follows-mouse off
    /// while a native full-screen Space is up (`AeroMouse`). Read from the raw file, like `aerospaceGapsMode`.
    static var aerospacePausesMouse: Bool {
        guard let d = try? Data(contentsOf: url),
              let raw = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let section = raw["aerospace"] as? [String: Any],
              let on = section["pauseFocusFollowsMouse"] as? Bool else { return true }
        return on
    }
}

/// AeroSpace's focus-follows-mouse, switched off while a native full-screen Space is up. AeroSpace looks for the window under the pointer
/// only among the floating and tiled windows of the monitor's workspace; a native full-screen window is in neither, so the first mouse move
/// focuses the tiled window behind it and macOS leaves the full-screen Space (AeroSpace issue 2142, still so in 0.22.1-Beta). AeroSpace has no
/// command to switch it at run time, so riskell rewrites the one line in aerospace.toml and reloads the config: on entering
/// `focus-follows-mouse.enabled = true` becomes `= false` with `marker` after it, and on leaving the marked line goes back to `true`.
/// The marker is the only state, so a riskell that quit or crashed in between puts the line back at its next launch.
/// Nothing is touched when the file has focus-follows-mouse off or absent, when `aerospace.pauseFocusFollowsMouse` is false, or when the
/// running AeroSpace is `fixedIn` or newer.
enum AeroMouse {
    /// The first AeroSpace release whose focus-follows-mouse leaves a native full-screen window alone; nil while none does.
    /// `scripts/aerospace-mouse-watch` reports when upstream changes; set this then, and riskell stops pausing on that version and later.
    static let fixedIn: String? = nil
    static let marker = "  # riskell: off while a native full-screen Space is up"

    /// Off on a full-screen Space, back on elsewhere. Writes and reloads only when the line has to change.
    static func follow(fullscreen: Bool) {
        if fullscreen { if wanted() { rewrite(pause: true, wait: false) } } else { rewrite(pause: false, wait: false) }
    }

    /// Puts a paused line back and waits for the reload (at quit).
    static func restore() { rewrite(pause: false, wait: true) }

    private static func wanted() -> Bool {
        guard AppConfig.aerospacePausesMouse else { return false }
        guard let fixed = fixedIn, let running = Compat.aerospaceNow() else { return true }
        return running.compare(fixed, options: .numeric) == .orderedAscending
    }

    private static func rewrite(pause: Bool, wait: Bool) {
        guard let path = AeroGaps.file(), let text = try? String(contentsOfFile: path, encoding: .utf8),
              let new = RiskellWM.AeroSpace.focusFollowsMouse(in: text, pause: pause, marker: marker) else { return }
        do { try new.write(toFile: path, atomically: true, encoding: .utf8) }
        catch { print("aerospace: could not write \(path): \(error.localizedDescription)"); fflush(stdout); return }
        print("aerospace: focus-follows-mouse \(pause ? "paused for a full-screen Space" : "back on")"); fflush(stdout)
        AeroGaps.reload(wait: wait)
    }
}
