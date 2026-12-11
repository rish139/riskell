// SPDX-License-Identifier: FSL-1.1-MIT
// Copyright 2026 Rishabh Tiwari

import Foundation
import SQLite3

/// OpenCode Go usage, opt-in with `usage.opencode`, from one of two sources (`OpenCodeSource`): the Go API's usage endpoint with the
/// API key OpenCode keeps in its auth.json (`OpenCodeUsage`), or the console's status page with the browser session cookie (`OpenCodeStatus`).

/// The Go API's usage endpoint, asked with the OpenCode Go API key: the three meters as percentages, no dollars.
enum OpenCodeUsage {
    static let url = URL(string: "https://opencode.ai/zen/go/v1/usage")!

    /// The reading from the endpoint's JSON: `usage.rolling`, `usage.weekly` and `usage.monthly`, each a `percent` and a `resetsAt`.
    /// nil when a meter is missing or its percent is not a number.
    static func parse(_ json: [String: Any], now: Double) -> OCUse? {
        guard let u = json["usage"] as? [String: Any] else { return nil }
        func win(_ key: String) -> UsageWin? {
            guard let o = u[key] as? [String: Any], let p = (o["percent"] as? NSNumber)?.doubleValue, p.isFinite else { return nil }
            return UsageWin(pct: Int(min(max(p.rounded(), 0), 100_000)), resets: UsageDate.epoch(o["resetsAt"]), limitSet: true)
        }
        guard let r = win("rolling"), let w = win("weekly"), let m = win("monthly") else { return nil }
        return OCUse(roll: r, week: w, month: m, fetched: now, stale: false)
    }
}

/// The OpenCode Go API key, from the auth.json OpenCode writes on `opencode auth login` (under `$XDG_DATA_HOME`, by default
/// ~/.local/share/opencode). Only the `opencode-go` entry is read; nothing else in the file is kept.
enum OpenCodeKey {
    static func authPath(environment: [String: String] = ProcessInfo.processInfo.environment, home: String = NSHomeDirectory()) -> String {
        let xdg = environment["XDG_DATA_HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil }
        return (xdg ?? home + "/.local/share") + "/opencode/auth.json"
    }

    /// The `key` of the `opencode-go` entry when it is an API key; nil when absent or empty.
    static func key(fromAuthJSON data: Data) -> String? {
        guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let e = j["opencode-go"] as? [String: Any], (e["type"] as? String) == "api",
              let k = e["key"] as? String, !k.isEmpty else { return nil }
        return k
    }

    static func read() -> String? { (try? Data(contentsOf: URL(fileURLWithPath: authPath()))).flatMap(key(fromAuthJSON:)) }
}

/// OpenCode Go usage from the console's own status page, read with the browser session cookie.
enum OpenCodeStatus {
    /// The reading from the status JSON: the three meters, in the console's own rounding (integer, half up, of 100 * used / limit;
    /// dollars are micro-cents / 1e8). nil for a product that is not a Go plan, or when a meter is missing or not a number.
    static func parse(_ json: [String: Any], now: Double) -> OCUse? {
        guard (json["product"] as? String)?.hasPrefix("go") == true,
              let m = (json["access"] as? [String: Any])?["meters"] as? [String: Any] else { return nil }
        func win(_ key: String) -> UsageWin? {
            guard let o = m[key] as? [String: Any],
                  let l = Double("\(o["limitMicroCents"] ?? "")"), let us = Double("\(o["usedMicroCents"] ?? "")"),
                  l.isFinite, us.isFinite else { return nil }
            let pct = l > 0 ? Int(min(max(((us * 200 + l) / (l * 2)).rounded(.down), 0), 100_000)) : 0
            return UsageWin(pct: pct, resets: UsageDate.epoch(o["resetsAt"]), used: us / 1e8, limit: l / 1e8, limitSet: true)
        }
        guard let r = win("fiveHour"), let w = win("week"), let mo = win("month") else { return nil }
        let access = json["access"] as? [String: Any]
        return OCUse(roll: r, week: w, month: mo, plan: (json["product"] as? String) ?? "go",
                     ending: (json["cancelAtPeriodEnd"] as? Bool) ?? false, endsAt: UsageDate.epoch(access?["endsAt"]),
                     fetched: now, stale: false)
    }
}

/// The console session cookie, from the newest browser profile (a Firefox-style `cookies.sqlite`) under the profiles folder.
/// The database is copied (with its WAL) into a private folder, read there, and the folder is removed on every exit.
enum BrowserCookie {
    static func value(named name: String, profiles: String) -> String? {
        let fm = FileManager.default
        let newest = ((try? fm.contentsOfDirectory(atPath: profiles)) ?? [])
            .map { profiles + "/" + $0 + "/cookies.sqlite" }
            .filter { fm.fileExists(atPath: $0) && UsageConfig.inside(UsageConfig.resolved($0), home: UsageConfig.resolved(NSHomeDirectory())) }
            .max { modified($0) < modified($1) }
        guard let db = newest else { return nil }
        return value(named: name, inDatabase: db)
    }

    private static func modified(_ path: String) -> Date {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date) ?? .distantPast
    }

    private static func value(named name: String, inDatabase db: String) -> String? {
        let fm = FileManager.default
        // a new folder made by mkdtemp (mode 0700), inside the system temporary folder; removed when this function returns, however it returns
        var template = Array((NSTemporaryDirectory() + "riskell-usage-XXXXXX").utf8CString)
        guard template.withUnsafeMutableBufferPointer({ mkdtemp($0.baseAddress) }) != nil else { return nil }
        let dir = String(cString: template)
        defer { try? fm.removeItem(atPath: dir) }
        let copy = dir + "/cookies.sqlite"
        guard (try? fm.copyItem(atPath: db, toPath: copy)) != nil else { return nil }
        if fm.fileExists(atPath: db + "-wal") { try? fm.copyItem(atPath: db + "-wal", toPath: copy + "-wal") }
        for p in [copy, copy + "-wal"] where fm.fileExists(atPath: p) {
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: p)
        }

        var h: OpaquePointer?
        guard sqlite3_open_v2(copy, &h, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { sqlite3_close(h); return nil }
        defer { sqlite3_close(h) }
        var st: OpaquePointer?
        let sql = "SELECT value FROM moz_cookies WHERE name=? AND host IN ('opencode.ai','.opencode.ai') AND value<>'' ORDER BY expiry DESC LIMIT 1"
        guard sqlite3_prepare_v2(h, sql, -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, name, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        guard sqlite3_step(st) == SQLITE_ROW, let c = sqlite3_column_text(st, 0) else { return nil }
        return String(cString: c)
    }
}

/// Asks the source that is configured. Every failure is only named (`UsageProblem`), with nothing about the key, the cookie or the response
/// kept or shown.
enum OpenCodeClient {
    static let statusURL = URL(string: "https://opencode.ai/console/api/go/status")!

    /// Calls `done` on a background thread with the reading, or with why there is none.
    static func fetch(_ source: OpenCodeSource, done: @escaping (OCUse?, UsageProblem?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            var req: URLRequest
            let parse: ([String: Any], Double) -> OCUse?
            switch source {
            case .key:
                guard let key = OpenCodeKey.read() else { done(nil, .noCredential); return }
                req = URLRequest(url: OpenCodeUsage.url)
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                parse = OpenCodeUsage.parse
            case .browser(let workspace, let profiles):
                guard let session = BrowserCookie.value(named: "__Host-console_session", profiles: profiles) else { done(nil, .noCredential); return }
                req = URLRequest(url: statusURL)
                req.setValue("__Host-console_session=\(session)", forHTTPHeaderField: "Cookie")
                req.setValue(workspace, forHTTPHeaderField: "x-org-id")
                req.setValue("Mozilla/5.0 (Macintosh) riskell", forHTTPHeaderField: "User-Agent")
                parse = OpenCodeStatus.parse
            }
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            UsageHTTP.get(req, timeout: 15) { status, data, retryAfter in
                if let p = UsageProblem.from(status: status, retryAfter: retryAfter) { done(nil, p); return }
                guard let data, let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let r = parse(j, Date().timeIntervalSince1970) else { done(nil, .failed); return }
                done(r, nil)
            }
        }
    }
}
