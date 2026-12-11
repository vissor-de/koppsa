import Foundation

/// Audit 1, S28: every name Koppsa makes (a palette from a door or an image file, a duplicate, a wallpaper, a
/// project) has at most 40 characters. A longer one is cut at the last word boundary that keeps at least half of
/// the room, else at 40 characters, and loses any trailing space or punctuation. Characters are counted as the user
/// sees them, so an emoji is never split.
public enum NameClip {
    public static let limit = 40

    public static func clip(_ raw: String, limit: Int = limit) -> String {
        let name = collapse(raw)
        guard name.count > limit else { return name }
        let cut = name.prefix(limit)
        var kept = Substring(cut)
        let nextIsSpace = name.dropFirst(limit).first?.isWhitespace ?? true
        if !nextIsSpace, let space = cut.lastIndex(where: \.isWhitespace),
           cut.distance(from: cut.startIndex, to: space) >= limit / 2 {
            kept = cut[..<space]
        }
        let tidy = trimEnd(String(kept))
        return tidy.isEmpty ? String(cut).trimmingCharacters(in: .whitespaces) : tidy
    }

    /// A palette named after an image file: no extension, `_` and `-` read as spaces, then clipped. A file name
    /// that leaves nothing gives "Image".
    public static func fromFileName(_ fileName: String, limit: Int = limit) -> String {
        let stem = (fileName as NSString).deletingPathExtension
        let spaced = stem.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        let name = clip(spaced, limit: limit)
        return name.isEmpty ? "Image" : name
    }

    /// Ends and runs of whitespace (line breaks included) become single spaces.
    static func collapse(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// No trailing space or punctuation.
    static func trimEnd(_ s: String) -> String {
        var s = Substring(s)
        while let last = s.last, last.isWhitespace || last.isPunctuation { s = s.dropLast() }
        return String(s)
    }
}
