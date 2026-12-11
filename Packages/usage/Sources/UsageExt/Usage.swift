// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import Foundation
import Combine
import RiskellKit

/// The usage providers, each switched on in config.json (see `UsageConfig`). One instance for the whole run: the atom starts it while its bar
/// shows and stops it while hidden, and the readings, the parsed logs and when each provider may be asked next stay across. So a bar that
/// hides and shows again (a full-screen Space, a menu) asks nothing new: each provider is asked at most every `UsageAge.poll` seconds, and
/// after a 429 not before the time the service gave.
/// Claude: the local logs (`ClaudeLogs`), or the account's real limits (`ClaudeLimits`) when `claudeLimits` is on; a failed limits
/// request keeps the last real percentages for 6 hours, then falls back to the local reading. OpenCode Go: its API key or the browser
/// session (`OpenCodeClient`). Readings are cached (only their numbers); a reading is dimmed by its age, not by one failed request.
final class UsageService {
    static let shared = UsageService()

    private var env: Env?
    private let state = UsageState.shared
    private var providers: AnyCancellable?
    private var loaded = false
    /// The earliest time each provider may be asked again, epoch seconds. Main thread only.
    private var next: [String: Double] = [:]
    /// The log files parsed so far, by path. Touched only on `work`.
    private var files: [String: ClaudeLogs.Cached] = [:]
    private let work = DispatchQueue(label: "riskell.usage.logs", qos: .utility)
    private let limits = ClaudeLimitsClient()

    private func url(_ name: String) -> URL? { env?.cache.appendingPathComponent(name) }
    private var localURL: URL? { url("usage-claude-local-v1.json") }
    private var limitsURL: URL? { url("usage-claude-limits-v1.json") }
    private var opencodeURL: URL? { url("usage-opencode-v1.json") }

    /// At the first start of the run, loads the cached readings of the providers that are on (when younger than `UsageAge.drop`). Then
    /// asks each provider that is due, now and every poll. Returns the closure that stops it: the poll, and the watch on config.json.
    func start(env: Env) -> () -> Void {
        self.env = env
        if !loaded {
            loaded = true
            if UsageConfig.claudeOn(env.config) {
                state.set(claude: aged(load(ClaudeUse.self, UsageConfig.claudeLimitsOn(env.config) ? limitsURL : localURL)))
            }
            if UsageConfig.opencode(env.config) != nil { state.set(opencode: aged(load(OCUse.self, opencodeURL))) }
        }
        let stopPoll = env.repeating(.seconds(UsageAge.poll)) { [weak self] in self?.refresh() }
        providers = env.config.$json
            .map { ($0["usage"] as? [String: Any]) ?? [:] }
            .removeDuplicates { NSDictionary(dictionary: $0).isEqual(to: $1) }
            .dropFirst()
            .sink { [weak self] _ in self?.reconfigure() }
        return { [self] in stopPoll(); providers?.cancel(); providers = nil }
    }

    /// The `usage` section changed in config.json: drop the readings that are now off, and ask again at once what is on.
    private func reconfigure() {
        guard let env else { return }
        if !UsageConfig.claudeOn(env.config) { state.set(claude: nil); state.set(claudeProblem: nil) }
        if UsageConfig.opencode(env.config) == nil { state.set(opencode: nil); state.set(opencodeProblem: nil) }
        next = [:]
        refresh()
    }

    /// Asks each provider that is on and due. Nothing runs for a provider that is off.
    func refresh() {
        guard let env else { return }
        if UsageConfig.claudeOn(env.config), due("claude") { refreshClaude(env) }
        if let oc = UsageConfig.opencode(env.config), due("opencode") { refreshOpenCode(oc) }
    }

    /// True when `provider` may be asked now; then the next poll is booked (a few seconds early, so the timer's own firing finds it due).
    private func due(_ provider: String) -> Bool {
        let now = Date().timeIntervalSince1970
        guard now >= next[provider] ?? 0 else { return false }
        next[provider] = now + UsageAge.poll - 10
        return true
    }

    /// A 429 moves the provider's next request to the time the service gave.
    private func note(_ p: UsageProblem?, for provider: String) {
        if case .limited(let until)? = p { next[provider] = max(next[provider] ?? 0, until) }
    }

    /// The local logs on the background queue. With `claudeLimits` on, the real limits are requested next.
    private func refreshClaude(_ env: Env) {
        let limitsOn = UsageConfig.claudeLimitsOn(env.config)
        let fiveLimit = env.config.number("usage.fiveHourTokens"), sevenLimit = env.config.number("usage.sevenDayTokens")
        work.async { [weak self] in
            guard let self else { return }
            let now = Date().timeIntervalSince1970
            let items = ClaudeLogs.scan(roots: ClaudeLogs.roots(), now: now, cache: &self.files)
            let local = ClaudeLogs.summarize(events: ClaudeLogs.dedupe(items), now: now, fiveLimit: fiveLimit, sevenLimit: sevenLimit)
            guard limitsOn else {
                DispatchQueue.main.async {
                    guard UsageConfig.claudeOn(env.config), !UsageConfig.claudeLimitsOn(env.config) else { return }
                    self.state.set(claude: local)
                    self.state.set(claudeProblem: nil)
                    self.save(local, to: self.localURL)
                }
                return
            }
            self.limits.fetch { r, problem in
                DispatchQueue.main.async {
                    guard UsageConfig.claudeLimitsOn(env.config) else { return }
                    self.state.set(claudeProblem: problem)
                    self.note(problem, for: "claude")
                    if let r {
                        self.state.set(claude: r)
                        self.save(r, to: self.limitsURL)
                    } else if let kept = self.state.claude, kept.limited, Date().timeIntervalSince1970 - kept.fetched < 6 * 3600 {
                        // the last real percentages, while under 6 hours old: the local summary has none, so it would show tokens on the bar
                        self.state.set(claude: self.aged(kept))
                    } else {
                        var s = local
                        s.stale = true
                        self.state.set(claude: s)
                    }
                }
            }
        }
    }

    private func refreshOpenCode(_ source: OpenCodeSource) {
        OpenCodeClient.fetch(source) { [weak self] r, problem in
            DispatchQueue.main.async {
                guard let self, let env = self.env, UsageConfig.opencode(env.config) == source else { return }
                self.state.set(opencodeProblem: problem)
                self.note(problem, for: "opencode")
                if let r {
                    self.state.set(opencode: r)
                    self.save(r, to: self.opencodeURL)
                } else {
                    self.state.set(opencode: self.aged(self.state.opencode))
                }
            }
        }
    }

    /// A reading as its age makes it: dimmed past `UsageAge.dim`, gone past `UsageAge.drop`.
    private func aged(_ u: ClaudeUse?) -> ClaudeUse? {
        guard var u else { return nil }
        let age = Date().timeIntervalSince1970 - u.fetched
        if age > UsageAge.drop { return nil }
        u.stale = age > UsageAge.dim
        return u
    }

    private func aged(_ u: OCUse?) -> OCUse? {
        guard var u else { return nil }
        let age = Date().timeIntervalSince1970 - u.fetched
        if age > UsageAge.drop { return nil }
        u.stale = age > UsageAge.dim
        return u
    }

    private func load<T: Decodable>(_ type: T.Type, _ url: URL?) -> T? {
        url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func save<T: Encodable>(_ v: T, to url: URL?) {
        if let url, let d = try? JSONEncoder().encode(v) { try? d.write(to: url, options: .atomic) }
    }
}
