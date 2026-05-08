import Foundation

public enum TagHelper {
    private static let tagPattern: NSRegularExpression = {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: "#[^\\s#]+")
    }()

    public static func extract(from notes: String?) -> [String] {
        guard let notes, !notes.isEmpty else { return [] }
        let range = NSRange(notes.startIndex..<notes.endIndex, in: notes)
        var seen = Set<String>()
        var result: [String] = []
        tagPattern.enumerateMatches(in: notes, range: range) { match, _, _ in
            guard let match, let swiftRange = Range(match.range, in: notes) else { return }
            let tag = String(notes[swiftRange].dropFirst())
            if seen.insert(tag).inserted {
                result.append(tag)
            }
        }
        return result
    }

    public static func strip(from notes: String?) -> String? {
        guard let notes, !notes.isEmpty else { return nil }
        let range = NSRange(notes.startIndex..<notes.endIndex, in: notes)
        let stripped = tagPattern.stringByReplacingMatches(
            in: notes,
            range: range,
            withTemplate: ""
        )
        let trimmed = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func inject(tags: [String]?, into notes: String?) -> String? {
        guard let tags else { return notes }
        let base = strip(from: notes)
        let cleaned = sanitize(tags)
        guard !cleaned.isEmpty else { return base }
        let tagLine = cleaned.map { "#\($0)" }.joined(separator: " ")
        if let base {
            return "\(base)\n\n\(tagLine)"
        }
        return tagLine
    }

    private static func sanitize(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in tags {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let withoutLeadingHash = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
            guard !withoutLeadingHash.isEmpty else { continue }
            guard !withoutLeadingHash.contains(where: { $0.isWhitespace || $0 == "#" }) else { continue }
            if seen.insert(withoutLeadingHash).inserted {
                result.append(withoutLeadingHash)
            }
        }
        return result
    }
}
