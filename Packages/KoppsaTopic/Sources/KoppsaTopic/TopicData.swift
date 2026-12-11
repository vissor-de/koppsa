import Foundation

/// The three topic data files, decoded from Data (the packages never touch files).
public struct TopicData: Sendable, Hashable {
    public let vocabulary: [VocabularyEntry]
    public let industries: [IndustryEntry]
    public let naming: Naming

    public init(vocabulary: Data, industries: Data, naming: Data) throws {
        let decoder = JSONDecoder()
        self.vocabulary = try decoder.decode([VocabularyEntry].self, from: vocabulary)
        self.industries = try decoder.decode([IndustryEntry].self, from: industries)
        self.naming = try decoder.decode(Naming.self, from: naming)
    }

    /// Words ignored by the parser (doc 03, 6.1); no form may be one of them.
    public static let stopWords: Set<String> = ["for", "a", "an", "the", "with", "and", "of", "in", "at", "to", "on", "my", "our"]

    /// Doc 03, section 13.
    public static func validate(vocabulary: [VocabularyEntry], industries: [IndustryEntry], naming: Naming) -> [ValidationIssue] {
        var issues = [ValidationIssue]()

        func checkIDs(_ ids: [String], file: ValidationIssue.File) {
            var seen = Set<String>()
            for id in ids where !seen.insert(id).inserted {
                issues.append(.init(file: file, entryID: id, rule: .duplicateID, detail: id))
            }
        }
        checkIDs(vocabulary.map(\.id), file: .vocabulary)
        checkIDs(industries.map(\.id), file: .industries)

        // Forms: unique across both files, never a stop word.
        var owner = [String: String]()
        let allForms = vocabulary.flatMap { e in e.forms.map { (ValidationIssue.File.vocabulary, e.id, $0) } }
            + industries.flatMap { e in e.forms.map { (ValidationIssue.File.industries, e.id, $0) } }
        for (file, id, form) in allForms {
            if stopWords.contains(form) {
                issues.append(.init(file: file, entryID: id, rule: .stopWordForm, detail: form))
            }
            if let first = owner[form] {
                issues.append(.init(file: file, entryID: id, rule: .duplicateForm, detail: "\(form) (also in \(first))"))
            } else {
                owner[form] = id
            }
        }

        func checkAxes(_ axes: [Axis: AxisTarget], file: ValidationIssue.File, id: String) {
            for axis in Axis.allCases {
                guard let t = axes[axis] else { continue }
                let width = axis.scale.upperBound - axis.scale.lowerBound
                if !axis.scale.contains(t.ideal) || !(0...width).contains(t.tolerance) {
                    issues.append(.init(file: file, entryID: id, rule: .outsideScale, detail: axis.rawValue))
                }
                if !(0...1).contains(t.strength) {
                    issues.append(.init(file: file, entryID: id, rule: .strengthRange, detail: axis.rawValue))
                }
            }
        }
        func checkArcs(_ arcs: [HueArc], file: ValidationIssue.File, id: String) {
            for a in arcs where !(0...360).contains(a.from) || !(0...360).contains(a.to) || !(0...1).contains(a.weight) {
                issues.append(.init(file: file, entryID: id, rule: .hueArcRange, detail: "\(a.from)–\(a.to) (\(a.weight))"))
            }
        }

        let ids = Set(vocabulary.map(\.id))
        for e in vocabulary {
            checkAxes(e.axes, file: .vocabulary, id: e.id)
            checkArcs(e.hues, file: .vocabulary, id: e.id)
            for o in e.opposes where !ids.contains(o) {
                issues.append(.init(file: .vocabulary, entryID: e.id, rule: .unknownOpposes, detail: o))
            }
        }
        for e in industries {
            checkAxes(e.conventionalAxes, file: .industries, id: e.id)
            checkArcs(e.conventionalHues, file: .industries, id: e.id)
        }
        return issues
    }
}

public struct ValidationIssue: Sendable, Hashable, Codable, CustomStringConvertible {
    public enum File: String, Sendable, Hashable, Codable {
        case vocabulary = "vocabulary.json", industries = "industries.json", naming = "naming.json"
    }

    public enum Rule: String, Sendable, Hashable, Codable {
        case duplicateID, duplicateForm, stopWordForm, outsideScale, strengthRange, hueArcRange, unknownOpposes
    }

    public let file: File
    public let entryID: String
    public let rule: Rule
    public let detail: String

    public init(file: File, entryID: String, rule: Rule, detail: String) {
        self.file = file
        self.entryID = entryID
        self.rule = rule
        self.detail = detail
    }

    public var description: String { "\(file.rawValue) \(entryID): \(rule.rawValue) (\(detail))" }
}
