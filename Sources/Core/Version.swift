// Version numbers like 1.2.0 or 1.2.1-beta.1 (the part after "-" marks a pre-release).

import Foundation

enum Version {
    /// True if `a` is a newer version than `b`. A pre-release is older than its final release
    /// (1.3.0-beta.1 < 1.3.0) and newer than anything before that (1.3.0-beta.1 > 1.2.9).
    static func isNewer(_ a: String, than b: String) -> Bool {
        let (ac, ap) = split(a), (bc, bp) = split(b)
        if ac != bc { return ac.lexicographicallyPrecedes(bc) ? false : true }
        switch (ap, bp) {
        case (nil, nil): return false
        case (nil, _): return true
        case (_, nil): return false
        case let (x?, y?): return x.lexicographicallyPrecedes(y) ? false : x != y
        }
    }

    /// "beta", "alpha" … for a pre-release version, nil for a final one.
    static func channel(_ v: String) -> String? {
        guard let dash = v.firstIndex(of: "-") else { return nil }
        let word = v[v.index(after: dash)...].split(separator: ".").first.map(String.init) ?? "beta"
        return word.isEmpty ? "beta" : word
    }

    private static func split(_ v: String) -> ([Int], [Int]?) {
        let trimmed = v.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let parts = trimmed.split(separator: "-", maxSplits: 1).map(String.init)
        let nums: (String) -> [Int] = { $0.split(whereSeparator: { $0 == "." }).map { Int($0) ?? 0 } }
        var core = nums(parts[0])
        while core.count < 3 { core.append(0) }
        return (core, parts.count > 1 ? preRank(parts[1]) : nil)
    }

    /// alpha < beta < rc, then the number: "beta.2" -> [1, 2].
    private static func preRank(_ s: String) -> [Int] {
        let bits = s.split(separator: ".").map(String.init)
        let rank = ["alpha": 0, "beta": 1, "rc": 2][bits.first ?? ""] ?? 1
        return [rank] + bits.dropFirst().map { Int($0) ?? 0 }
    }
}
