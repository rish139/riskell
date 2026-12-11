import AppKit
import RiskellKit

/// The system's own "active Space changed" notification, read through SkyLight: no WM signal, no fork. Whether it beats the window
/// manager's own event on a 3-finger swipe is what `--trace` measures.
final class SpaceWatch {
    private let store: Store
    private let wm: WindowManager
    private var token: NSObjectProtocol?
    /// true when the active Space is a native full-screen one: the bars hide
    var onFullscreen: ((Bool) -> Void)?
    /// Whether the last active Space was a native full-screen one, and the step that runs once its animation is over.
    private var fullscreen = false
    private var settle: DispatchWorkItem?
    /// How long macOS takes to animate into or out of a native full-screen Space.
    static let transition = 0.8
    /// Whether this instance switches AeroSpace's focus-follows-mouse (`AeroMouse`): the running bar on AeroSpace, never a scratch instance.
    var switchesMouse = false

    init(store: Store, wm: WindowManager) { self.store = store; self.wm = wm }

    func start() {
        if let sid = Sky.activeSpace() { fullscreen = Sky.isFullscreen(sid); onFullscreen?(fullscreen) }
        if switchesMouse { AeroMouse.follow(fullscreen: fullscreen) }      // also puts back a line a riskell that crashed left paused
        token = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            let sid = Sky.activeSpace()
            tlog("NSWorkspace activeSpaceDidChange (sid \(sid.map(String.init) ?? "?"))")
            let old = self.store.focusedIndex
            if let sid, self.store.focusNow(sid: sid) { tlog("  -> capsule moved") }
            Touch.shared?.spaceChanged(from: old, to: self.store.focusedIndex)
            let fs = sid.map(Sky.isFullscreen) ?? self.fullscreen
            if sid != nil { self.onFullscreen?(fs) }
            // Into, out of or between full-screen Spaces, AeroSpace may still hold the window in its tree (it lets go on its own, later,
            // accessibility event), and every request to AeroSpace lays out the windows: one during the animation can cancel it. So the
            // refresh, and the focus-follows-mouse switch (a config reload), wait until the animation is over. A change while one is
            // waiting replaces it with its own, so the last Space decides. The Space's kind is read again then too: read at the start
            // of the animation it may not be settled yet, and a full-screen Space taken for a plain one would leave the bars over it.
            self.settle?.cancel()
            let waited = fs || self.fullscreen || self.settle != nil
            self.settle = nil
            self.fullscreen = fs
            if !waited { self.wm.requestRefresh() } else { tlog("  full-screen transition: refresh in \(Self.transition) s") }
            let w = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.settle = nil
                if let now = Sky.activeSpace().map(Sky.isFullscreen), now != self.fullscreen {
                    tlog("  full-screen after the animation: \(now)")
                    self.fullscreen = now
                    self.onFullscreen?(now)
                }
                guard waited || self.fullscreen else { return }
                if self.switchesMouse { AeroMouse.follow(fullscreen: self.fullscreen) }
                self.wm.requestRefresh()
            }
            if waited { self.settle = w }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.transition, execute: w)
        }
    }
}
