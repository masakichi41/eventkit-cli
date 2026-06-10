import Foundation

/// Case-insensitive exact-title matching over reminder lists / calendars.
///
/// Errors carry machine-readable candidates (`candidateIds` / `candidateTitles`
/// as parallel arrays in `details`) so an AI agent can recover in a single step
/// without re-running a discovery command.
public enum TitleMatcher {
    public struct Candidate: Equatable {
        public let id: String
        public let title: String

        public init(id: String, title: String) {
            self.id = id
            self.title = title
        }
    }

    /// Resolves exactly one candidate. Zero matches throw NOT_FOUND with all
    /// candidates attached; two or more throw INVALID_ARGUMENT with the
    /// ambiguous subset attached. Intended for write destinations.
    public static func matchOne(
        title: String,
        among candidates: [Candidate],
        entityLabel: String,
        idFieldName: String
    ) throws -> Candidate {
        let matches = allMatches(title: title, among: candidates)
        switch matches.count {
        case 1:
            return matches[0]
        case 0:
            throw AppError.notFound(
                message: "\(entityLabel) named '\(title)' was not found",
                details: candidateDetails(candidates),
                hint: "Pick an id from details.candidateIds (titles are in details.candidateTitles), or fix the spelling."
            )
        default:
            throw AppError.invalidArgument(
                message: "Multiple \(entityLabel.lowercased())s are named '\(title)'; disambiguate by id",
                details: candidateDetails(matches),
                hint: "Pass \(idFieldName) with one of details.candidateIds instead of the title."
            )
        }
    }

    /// Resolves every candidate whose title matches. Zero matches throw
    /// NOT_FOUND with all candidates attached. Intended for read filters,
    /// where matching several same-named lists/calendars is desirable.
    public static func matchAll(
        title: String,
        among candidates: [Candidate],
        entityLabel: String
    ) throws -> [Candidate] {
        let matches = allMatches(title: title, among: candidates)
        guard !matches.isEmpty else {
            throw AppError.notFound(
                message: "\(entityLabel) named '\(title)' was not found",
                details: candidateDetails(candidates),
                hint: "Pick an id from details.candidateIds (titles are in details.candidateTitles), or fix the spelling."
            )
        }
        return matches
    }

    private static func allMatches(title: String, among candidates: [Candidate]) -> [Candidate] {
        let target = normalized(title)
        return candidates.filter { normalized($0.title) == target }
    }

    private static func normalized(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive], locale: nil)
    }

    private static func candidateDetails(_ candidates: [Candidate]) -> ErrorDetails {
        ErrorDetails([
            "candidateIds": .stringArray(candidates.map(\.id)),
            "candidateTitles": .stringArray(candidates.map(\.title)),
        ])
    }
}
