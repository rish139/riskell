import Foundation

/// The screens, in flow order. `welcome` is not counted in the step indicator.
enum Stage: Int, CaseIterable {
    case welcome, wm, bars, theme, weather, usage, gestures, scale, review, diff, install, finish

    /// The step number shown as "n / 8" (1 to 8), or nil for screens outside the count.
    var step: Int? {
        switch self {
        case .wm: return 1
        case .bars: return 2
        case .theme: return 3
        case .weather: return 4
        case .usage: return 5
        case .gestures: return 6
        case .scale: return 7
        case .review, .diff: return 8
        default: return nil
        }
    }
}

/// Every answer the user can give. Defaults come from the existing config.json, so a second run keeps what was chosen.
struct Choices {
    var wm = 0
    var preset: Preset = .classic
    var barMode: BarMode = .preset
    var cards: CardStyle = .flush
    var theme = 0
    var weather: Place?
    /// The three usage sources. All start off; the two opt-ins are turned on only by an explicit choice (or flag), never by --yes.
    var claude = false
    var claudeLimits = false
    var opencodeOn = false
    /// OpenCode's source: false reads its Go API key (`usage.opencode: true`), true the browser cookie of a workspace (the object form).
    var opencodeCookie = false
    var workspace = ""
    var profiles = Choices.defaultProfiles
    var gesturesRiskell = false
    var gesturesFix = false
    var scale: Double?
    var replaceLayout = false
    /// AeroSpace only: "riskell" writes the outer gaps into aerospace.toml, "manual" only tells the values.
    var aerospaceGaps = "riskell"

    static let wmIDs = ["auto", "omniwm", "yabai", "aerospace", "command", "none"]
    static let wmLabels = ["Auto", "OmniWM", "yabai", "AeroSpace", "Custom commands", "None"]
    static let wmNotes = [
        "follows what is running",
        "rail and gap reservation",
        "experimental, tiles with yabai",
        "experimental, tiles with AeroSpace",
        "your own scripts, see docs/WM-COMMAND.md",
        "no workspaces; bars float over windows",
    ]

    /// Starts from the existing config: what was chosen last time is what is selected now.
    static func from(_ existing: [String: Any]?, themes: [SchemeData]) -> Choices {
        var c = Choices()
        guard let e = existing else {
            c.theme = themes.firstIndex(where: { $0.isDefault }) ?? 0
            return c
        }
        if let wm = e["wm"] as? String, let i = wmIDs.firstIndex(of: wm) { c.wm = i }
        if let t = e["theme"] as? String, let i = themes.firstIndex(where: { $0.id == t }) {
            c.theme = i
        } else {
            c.theme = themes.firstIndex(where: { $0.isDefault }) ?? 0
        }
        if let s = e["scale"] as? Double { c.scale = s }
        c.gesturesRiskell = (e["gestures"] as? String) == "riskell"
        if let a = e["aerospace"] as? [String: Any], (a["gaps"] as? String) == "manual" { c.aerospaceGaps = "manual" }
        if let loc = e["location"] as? [String: Any], let lat = loc["lat"] as? Double, let lon = loc["lon"] as? Double {
            c.weather = Place(name: (loc["name"] as? String) ?? "\(lat), \(lon)", region: "", lat: lat, lon: lon)
        }
        if let usage = e["usage"] as? [String: Any] {
            c.claude = (usage["claude"] as? Bool) ?? false
            c.claudeLimits = c.claude && ((usage["claudeLimits"] as? Bool) ?? false)
            // OpenCode already in the file was an explicit choice, so it stays on, with the source it had.
            if usage["opencode"] as? Bool == true {
                c.opencodeOn = true
            } else if let oc = usage["opencode"] as? [String: Any] {
                c.workspace = (oc["workspace"] as? String) ?? ""
                c.opencodeOn = !c.workspace.isEmpty
                c.opencodeCookie = c.opencodeOn
                c.profiles = (oc["profiles"] as? String) ?? c.profiles
            }
        }
        return c
    }

    /// What the AeroSpace gaps choice does, in one sentence.
    static func aerospaceGapsNote(_ gaps: String) -> String {
        gaps == "manual"
            ? "riskell does not touch aerospace.toml; it only tells you the outer gap values to set."
            : "riskell sets AeroSpace's outer gaps itself in aerospace.toml, keeping a one-time backup and never touching anything else in that file."
    }

    static let defaultProfiles = "~/Library/Application Support/zen/Profiles"

    /// The shape of an OpenCode workspace id: `wrk_` then 6 to 64 letters or digits.
    static func isWorkspaceID(_ s: String) -> Bool {
        guard s.hasPrefix("wrk_") else { return false }
        let body = s.dropFirst(4)
        return (6...64).contains(body.count) && body.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    var wmID: String { Choices.wmIDs[wm] }
    var isAerospace: Bool { wmID == "aerospace" }
    var themeData: SchemeData { schemeData[theme] }
}

enum StepStatus: Equatable { case pending, running, done, skipped, failed }

/// The install screen's model, updated from JobEvent messages on the main thread.
struct JobView {
    var names = stepNames
    var status: [StepStatus] = Array(repeating: .pending, count: stepNames.count)
    var details: [String] = Array(repeating: "", count: stepNames.count)
    var logLast: String = ""
    var failMessage: String?
    var failTail: [String] = []
    var summary: [String] = []
    var finished = false

    var progress: Double {
        let settled = status.filter { $0 == .done || $0 == .skipped }.count
        let running = status.contains(.running) ? 0.5 : 0
        return (Double(settled) + running) / Double(status.count)
    }

    mutating func apply(_ e: JobEvent) {
        switch e {
        case .stepStart(let i): status[i] = .running
        case .stepLog(_, let s): logLast = s
        case .stepDone(let i, let d): status[i] = .done; details[i] = d; logLast = ""
        case .stepSkipped(let i, let d): status[i] = .skipped; details[i] = d; logLast = ""
        case .failed(let i, let m, let tail): status[i] = .failed; failMessage = m; failTail = tail; details[i] = m
        case .finished(let lines): finished = true; summary = lines
        }
    }
}

enum BuildState: Equatable {
    case idle
    case running(String)
    case done(Double)
    case failed([String])
    case skipped(String)
}

enum WeatherRow {
    case place(Place), keep(Place), manual, skip
}

/// The opt-in usage sources whose consent panel is showing: the choice is made only when the user presses y.
enum UsageConsent {
    case limits, opencode
}

final class App {
    var facts: Facts
    let paths: Paths
    var repo: URL?
    var stage: Stage = .welcome
    var c: Choices
    var cursor = 0
    var notice: String?
    var noticeIsError = false
    var build: BuildState = .idle
    var builder: Builder?
    var noBuild = false
    var noLaunch = false
    var noPath = false
    /// --dry-run in the TUI: the Install action shows the plan and writes nothing.
    var dryRun = false
    var job: JobView?
    var jobPlan: Plan?
    var quit = false

    // weather
    var query = ""
    var manualText = ""
    var manual = false
    var geoSeq = 0
    var geoPending: Date?
    var geoSearching = false
    var geoOutcome: GeoOutcome?
    var places: [Place] = []

    // usage: the consent panel that is showing, if any
    var consent: UsageConsent?

    // motion: the spinner's frame, advanced on tick(), which the loop calls only while something is moving
    var tickCount = 0
    var conflicts: [String]?

    init(facts: Facts, paths: Paths, repo: URL?) {
        self.facts = facts
        self.paths = paths
        self.repo = repo
        self.c = Choices.from(facts.existing, themes: schemeData)
    }

    // MARK: rows

    /// The rows the current screen's cursor moves over.
    var rowCount: Int {
        switch stage {
        case .wm: return Choices.wmIDs.count
        case .bars: return 5
        case .theme: return schemeData.count
        case .weather: return weatherRows.count
        case .usage: return c.opencodeOn ? (c.opencodeCookie ? 6 : 4) : 3
        case .gestures: return c.gesturesRiskell ? 3 : 2
        case .scale: return 2
        case .review: return (facts.layoutFound ? 1 : 0) + 3
        default: return 1
        }
    }

    var weatherRows: [WeatherRow] {
        var rows: [WeatherRow] = places.map { .place($0) }
        if places.isEmpty, let w = c.weather, query.isEmpty, !manual { rows.append(.keep(w)) }
        if isOffline { rows.append(.manual) }
        rows.append(.skip)
        return rows
    }

    private var isOffline: Bool {
        if case .offline? = geoOutcome { return true }
        return false
    }

    // MARK: flow

    func go(_ next: Stage, dir: Int = 1) {
        stage = next
        cursor = startCursor(next)
        notice = nil
        if next == .gestures, c.gesturesRiskell, conflicts == nil {
            conflicts = Detect.gestureConflicts()
        }
    }

    private func startCursor(_ s: Stage) -> Int {
        switch s {
        case .wm: return c.wm
        case .bars: return c.preset.rawValue
        case .theme: return c.theme
        case .scale: return c.scale == nil ? 0 : 1
        case .gestures: return c.gesturesRiskell ? 1 : 0
        case .review: return 0
        default: return 0
        }
    }

    func back() {
        switch stage {
        case .welcome: quit = true
        case .wm: go(.welcome, dir: -1)
        case .bars: go(.wm, dir: -1)
        case .theme: go(.bars, dir: -1)
        case .weather: go(.theme, dir: -1)
        case .usage: go(.weather, dir: -1)
        case .gestures: go(.usage, dir: -1)
        case .scale: go(.gestures, dir: -1)
        case .review: go(.scale, dir: -1)
        case .diff: go(.review, dir: -1)
        case .install:
            if job?.finished == true { return }
            if job?.failMessage != nil { go(.review, dir: -1) }
        case .finish: quit = true
        }
    }

    /// Leaving the welcome screen starts the build in the background, while the questions are answered.
    func startBuild() {
        guard let repo = repo else { build = .skipped("no repository found"); return }
        if noBuild { build = .skipped("skipped (--no-build)"); return }
        if Detect.buildIsFresh(repo) { build = .skipped("the binary is current"); return }
        let b = Builder()
        builder = b
        build = .running("")
        b.start(repo: repo) { line in Wake.post(.buildLine(line)) }
        DispatchQueue.global().async {
            b.wait()
            Wake.post(.buildDone(ok: b.ok, detail: b.ok ? String(format: "%.0f", b.seconds) : b.tail.joined(separator: "\n")))
        }
    }

    // MARK: plan

    func plan() -> Plan {
        let repoURL = repo ?? URL(fileURLWithPath: ".")
        var owned: [(String, Any?)] = []
        owned.append(("wm", c.wmID))
        // The installer owns aerospace.gaps only; any other key under aerospace stays as it was.
        if c.isAerospace {
            var aero = (facts.existing?["aerospace"] as? [String: Any]) ?? [:]
            aero["gaps"] = c.aerospaceGaps
            owned.append(("aerospace", aero))
        }
        owned.append(("theme", c.themeData.id))
        if let w = c.weather {
            let r = { (x: Double) in (x * 10000).rounded() / 10000 }
            owned.append(("location", ["name": w.name, "lat": r(w.lat), "lon": r(w.lon)] as [String: Any]))
        } else {
            owned.append(("location", nil))
        }
        // The installer owns usage.claude, usage.claudeLimits and usage.opencode; the other keys there (the token limits) stay as they were.
        var usage = (facts.existing?["usage"] as? [String: Any]) ?? [:]
        for key in ["claude", "claudeLimits", "opencode"] { usage.removeValue(forKey: key) }
        if c.claude { usage["claude"] = true }
        if c.claude && c.claudeLimits { usage["claudeLimits"] = true }
        if c.opencodeOn { usage["opencode"] = c.opencodeCookie ? ["workspace": c.workspace, "profiles": c.profiles] as [String: Any] : true }
        let usageValue: Any? = usage.isEmpty ? nil : usage
        owned.append(("usage", usageValue))
        owned.append(("gestures", c.gesturesRiskell ? "riskell" : "system"))
        owned.append(("scale", c.scale.map { $0 as Any }))
        var layoutText: String?
        var layoutLabel = "kept your layout.json"
        if !facts.layoutFound || c.replaceLayout {
            let layout = Presets.layout(c.preset, mode: c.barMode, cards: c.cards)
            layoutText = try? Presets.json(layout)
            layoutLabel = "\(c.preset.label) layout written"
        }
        return Plan(paths: paths, repo: repoURL, agentLabel: facts.agentLabel, owned: owned, layoutText: layoutText,
                    layoutLabel: layoutLabel, gesturesFix: c.gesturesRiskell && c.gesturesFix, noLaunch: noLaunch, noBuild: noBuild,
                    addPath: !noPath && !Detect.linkDir(paths).onPath)
    }

    func startInstall() {
        let p = plan()
        jobPlan = p
        job = JobView()
        stage = .install
        cursor = 0
        let b = builder
        DispatchQueue.global().async {
            Installer.run(p, builder: b) { Wake.post(.job($0)) }
        }
    }

    // MARK: input

    func key(_ k: Key) {
        if k == .interrupt { quit = true; return }
        notice = nil
        noticeIsError = false
        switch stage {
        case .welcome: welcomeKey(k)
        case .wm, .theme: listKey(k)
        case .bars: barsKey(k)
        case .weather: weatherKey(k)
        case .usage: usageKey(k)
        case .gestures: gesturesKey(k)
        case .scale: scaleKey(k)
        case .review: reviewKey(k)
        case .diff:
            if k == .esc || k == .enter { go(.review, dir: -1) }
        case .install: installKey(k)
        case .finish:
            if k == .enter || k == .char("q") || k == .esc { quit = true }
        }
    }

    private func moveCursor(_ k: Key) -> Bool {
        switch k {
        case .up: cursor = max(0, cursor - 1); return true
        case .down: cursor = min(rowCount - 1, cursor + 1); return true
        default: return false
        }
    }

    private func welcomeKey(_ k: Key) {
        switch k {
        case .enter:
            if facts.blocked {
                notice = "Swift is needed to build riskell: run xcode-select --install, then start setup again."
                noticeIsError = true
                return
            }
            startBuild()
            go(.wm)
        case .esc, .char("q"): quit = true
        default: break
        }
    }

    private func listKey(_ k: Key) {
        if moveCursor(k) {
            if stage == .wm { c.wm = cursor }
            if stage == .theme { c.theme = cursor }
            return
        }
        switch k {
        case .left, .right, .char(" "):
            if stage == .wm, c.isAerospace { c.aerospaceGaps = c.aerospaceGaps == "riskell" ? "manual" : "riskell" }
        case .enter:
            if stage == .wm { c.wm = cursor }
            if stage == .theme { c.theme = cursor }
            go(stage == .wm ? .bars : .weather)
        case .esc: back()
        case .char("q"): quit = true
        default: break
        }
    }

    private func barsKey(_ k: Key) {
        if moveCursor(k) {
            if cursor < 3 { c.preset = Preset(rawValue: cursor) ?? .classic }
            return
        }
        switch k {
        case .enter: go(.theme)
        case .esc: back()
        case .char("q"): quit = true
        case .left, .right, .char(" "):
            if cursor == 3 {
                c.cards = c.cards == .flush ? .chat : .flush
            } else if cursor == 4 {
                let step = k == .left ? 2 : 1
                c.barMode = BarMode(rawValue: (c.barMode.rawValue + step) % 3) ?? .preset
            }
        default: break
        }
    }

    private func weatherKey(_ k: Key) {
        let rows = weatherRows
        if k == .up || k == .down { _ = moveCursor(k); return }
        switch k {
        case .char(let s) where !s.isEmpty && s != "\n":
            if manual { manualText += s } else { query += s; geoChanged() }
            cursor = 0
        case .backspace:
            if manual { if !manualText.isEmpty { manualText.removeLast() } } else if !query.isEmpty { query.removeLast(); geoChanged() }
        case .enter:
            if manual {
                guard let (lat, lon) = Geocode.parseCoordinates(manualText) else {
                    notice = "type two numbers, latitude then longitude, like 53.55, 10.00"
                    noticeIsError = true
                    return
                }
                c.weather = Place(name: "\(lat), \(lon)", region: "", lat: lat, lon: lon)
                manual = false
                go(.usage)
                return
            }
            guard cursor < rows.count else { return }
            switch rows[cursor] {
            case .place(let p), .keep(let p): c.weather = p; go(.usage)
            case .manual: manual = true; manualText = ""
            case .skip: c.weather = nil; go(.usage)
            }
        case .esc:
            if manual { manual = false } else { back() }
        default: break
        }
    }

    /// The text changed: the lookup waits 400 ms for the typing to stop, then runs once (see `tick`).
    private func geoChanged() {
        geoSeq += 1
        geoOutcome = nil
        places = []
        geoPending = query.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Date().addingTimeInterval(0.4)
        geoSearching = false
    }

    private func usageKey(_ k: Key) {
        if let pending = consent {
            // Only y accepts. Any other key leaves the source off.
            consent = nil
            if k == .char("y") || k == .char("Y") {
                switch pending {
                case .limits: c.claudeLimits = true
                case .opencode: c.opencodeOn = true; cursor = 3
                }
            } else {
                notice = "left off"
            }
            return
        }
        // The workspace and profiles fields take typing (rows 4 and 5, when OpenCode reads the browser cookie).
        if c.opencodeOn, c.opencodeCookie, cursor == 4 || cursor == 5 {
            switch k {
            case .char(let s) where !s.isEmpty && s != "\n":
                if cursor == 4 { c.workspace += s } else { c.profiles += s }
                return
            case .backspace:
                if cursor == 4 { if !c.workspace.isEmpty { c.workspace.removeLast() } }
                else if !c.profiles.isEmpty { c.profiles.removeLast() }
                return
            default: break
            }
        }
        if moveCursor(k) { return }
        switch k {
        case .enter:
            if c.opencodeOn && c.opencodeCookie {
                let ws = c.workspace.trimmingCharacters(in: .whitespaces)
                if ws.isEmpty {
                    notice = "type the workspace id (wrk_...), or use the API key"
                    noticeIsError = true
                    return
                }
                if !Choices.isWorkspaceID(ws) {
                    notice = "the workspace id is wrk_ then 6 to 64 letters or digits"
                    noticeIsError = true
                    return
                }
                c.workspace = ws
            }
            go(.gestures)
        case .esc: back()
        case .char(" "), .left, .right: toggleUsage()
        case .char("q"): quit = true
        default: break
        }
    }

    /// Space on a usage row. Turning an opt-in on opens its consent panel; turning it off needs no question.
    private func toggleUsage() {
        switch cursor {
        case 0:
            c.claude.toggle()
            if !c.claude { c.claudeLimits = false }
        case 1:
            guard c.claude else {
                notice = "turn on Claude Code usage first"
                noticeIsError = true
                return
            }
            if c.claudeLimits { c.claudeLimits = false } else { consent = .limits }
        case 2:
            if c.opencodeOn { c.opencodeOn = false } else { consent = .opencode }
        case 3:
            c.opencodeCookie.toggle()
        default: break
        }
    }

    private func gesturesKey(_ k: Key) {
        if moveCursor(k) {
            if cursor < 2 { c.gesturesRiskell = cursor == 1 }
            if c.gesturesRiskell, conflicts == nil { conflicts = Detect.gestureConflicts() }
            return
        }
        switch k {
        case .enter:
            if cursor < 2 { c.gesturesRiskell = cursor == 1 }
            go(.scale)
        case .char(" "):
            if cursor == 2 { c.gesturesFix.toggle() }
        case .esc: back()
        case .char("q"): quit = true
        default: break
        }
    }

    private func scaleKey(_ k: Key) {
        if moveCursor(k) {
            c.scale = cursor == 1 ? (c.scale ?? 1.0) : nil
            return
        }
        switch k {
        case .left, .right:
            guard cursor == 1 else { return }
            let s = (c.scale ?? 1.0) + (k == .right ? 0.05 : -0.05)
            c.scale = min(2.0, max(0.5, (s * 100).rounded() / 100))
        case .enter: go(.review)
        case .esc: back()
        case .char("q"): quit = true
        default: break
        }
    }

    private func reviewKey(_ k: Key) {
        let layoutRow = facts.layoutFound ? 0 : -1
        if moveCursor(k) { return }
        if cursor == layoutRow, k == .char(" ") || k == .left || k == .right {
            c.replaceLayout.toggle()
            return
        }
        let action = cursor - (facts.layoutFound ? 1 : 0)
        switch k {
        case .enter:
            switch action {
            case 0:
                if dryRun { go(.diff) } else { startInstall() }
            case 1: go(.diff)
            case 2: back()
            default: break
            }
        case .esc: back()
        case .char("q"): quit = true
        default: break
        }
    }

    private func installKey(_ k: Key) {
        guard let j = job else { return }
        if j.finished {
            if k == .enter || k == .char("q") { go(.finish) }
            return
        }
        if j.failMessage != nil {
            if k == .enter {
                job = JobView()
                if let p = jobPlan {
                    let b = builder
                    DispatchQueue.global().async { Installer.run(p, builder: b) { Wake.post(.job($0)) } }
                }
            } else if k == .esc || k == .char("q") {
                if k == .char("q") { quit = true } else { go(.review, dir: -1) }
            }
        }
    }

    // MARK: messages from background work

    func handle(_ m: Message) {
        switch m {
        case .key(let k): key(k)
        case .resize: break
        case .buildLine(let s):
            if case .running = build { build = .running(s) }
        case .buildDone(let ok, let detail):
            if ok { build = .done(Double(detail) ?? 0) } else { build = .failed(detail.split(separator: "\n").map(String.init)) }
        case .geo(let seq, let outcome):
            guard seq == geoSeq else { return }
            geoSearching = false
            geoOutcome = outcome
            if case .found(let list) = outcome { places = list }
            cursor = 0
        case .job(let e):
            job?.apply(e)
            if case .finished = e { go(.finish) }
        }
    }

    // MARK: time

    /// Something is moving: the loop wakes every 40 ms (reveals) or 100 ms (spinner, progress), otherwise it blocks.
    var timeoutMs: Int32? {
        isBusy ? 100 : nil
    }

    var isBusy: Bool {
        if case .running = build { return true }
        if geoPending != nil || geoSearching { return true }
        if let j = job, !j.finished, j.failMessage == nil { return true }
        return false
    }

    func tick() {
        tickCount += 1
        if let due = geoPending, Date() >= due {
            geoPending = nil
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                geoSearching = true
                let seq = geoSeq, q = query
                DispatchQueue.global().async { Wake.post(.geo(seq: seq, outcome: Geocode.search(q))) }
            }
        }
    }
}
