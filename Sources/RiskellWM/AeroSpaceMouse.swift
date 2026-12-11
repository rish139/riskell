import Foundation

extension AeroSpace {
    /// aerospace.toml with focus-follows-mouse paused (`pause` true: `true` becomes `false` with `marker` after it) or put back (`pause`
    /// false: a line that ends in `marker` becomes `true` again, its own comment kept). The key is `focus-follows-mouse.enabled` at the
    /// top level, or `enabled` inside a `[focus-follows-mouse]` table. Every other line stays byte-identical. nil when nothing changes:
    /// the key is absent, already as wanted, or off by the user's own choice (a `false` without the marker is never turned on).
    public static func focusFollowsMouse(in text: String, pause: Bool, marker: String) -> String? {
        var table = "", changed = false
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("[") { table = t; return line }
            let pattern = table == "[focus-follows-mouse]" ? #/^(\s*enabled\s*=\s*)(true|false)(.*)$/#
                : table.isEmpty ? #/^(\s*focus-follows-mouse\.enabled\s*=\s*)(true|false)(.*)$/# : nil
            guard let pattern, let m = line.firstMatch(of: pattern) else { return line }
            let (head, on, tail) = (m.1, m.2 == "true", m.3)
            if pause, on, !tail.hasSuffix(marker) { changed = true; return Substring("\(head)false\(tail)\(marker)") }
            if !pause, !on, tail.hasSuffix(marker) { changed = true; return Substring("\(head)true\(tail.dropLast(marker.count))") }
            return line
        }
        return changed ? lines.joined(separator: "\n") : nil
    }
}
