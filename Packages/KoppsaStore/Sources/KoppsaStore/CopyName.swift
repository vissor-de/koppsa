import Foundation
import KoppsaEngine

/// The name Duplicate gives (audit 1): "Name copy", then "Name copy 2", "Name copy 3" when those are taken. A source
/// already named "X copy" or "X copy N" gives "X copy N+1" (never "X copy copy"). The base is clipped so the name
/// stays within `limit` characters.
public enum CopyName {
    public static func make(_ source: String, taken: Set<String>, limit: Int) -> String {
        let (base, last) = split(source)
        func name(_ n: Int) -> String {
            let suffix = n == 1 ? " copy" : " copy \(n)"
            let room = max(0, limit - suffix.count)
            return NameClip.clip(base, limit: room) + suffix
        }
        var n = last.map { $0 + 1 } ?? 1
        while taken.contains(name(n)) { n += 1 }
        return name(n)
    }

    /// "X copy" is ("X", 1), "X copy 7" is ("X", 7), anything else (name, nil).
    static func split(_ name: String) -> (base: String, number: Int?) {
        if name.hasSuffix(" copy"), name.count > 5 { return (String(name.dropLast(5)), 1) }
        guard let range = name.range(of: #" copy (\d+)$"#, options: .regularExpression),
              range.lowerBound > name.startIndex else { return (name, nil) }
        let digits = name[range].split(separator: " ").last.flatMap { Int($0) }
        guard let digits, digits >= 2 else { return (name, nil) }
        return (String(name[..<range.lowerBound]), digits)
    }
}
