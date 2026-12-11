import Foundation
import KoppsaEngine

/// A curated palette offered as a topic candidate (doc 03, 9.1), labelled with its collection.
public struct LibraryCandidate: Sendable, Hashable, Codable {
    public let palette: Palette
    public let collection: String

    public init(palette: Palette, collection: String) {
        self.palette = palette
        self.collection = collection
    }
}

/// Where library candidates come from. KoppsaTopic does not depend on KoppsaLibrary; the app passes the library's
/// implementation in (doc 08, 3).
public protocol LibraryCandidateSource: Sendable {
    func candidates(for target: MoodTarget, limit: Int) -> [LibraryCandidate]
}

/// No library: used until build step E2.
public struct NoLibrary: LibraryCandidateSource {
    public init() {}

    public func candidates(for target: MoodTarget, limit: Int) -> [LibraryCandidate] { [] }
}
