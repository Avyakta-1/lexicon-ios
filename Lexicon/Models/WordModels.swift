import Foundation

/// Compact part-of-speech representation matching Open English WordNet codes.
public enum PartOfSpeech: String, Codable, Sendable, CaseIterable, Identifiable {
    case noun = "n"
    case verb = "v"
    case adjective = "a"
    case adverb = "r"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .noun: "Noun"
        case .verb: "Verb"
        case .adjective: "Adjective"
        case .adverb: "Adverb"
        }
    }

    public var shortLabel: String {
        switch self {
        case .noun: "n."
        case .verb: "v."
        case .adjective: "adj."
        case .adverb: "adv."
        }
    }

    public var sortOrder: Int {
        switch self {
        case .noun: 0
        case .verb: 1
        case .adjective: 2
        case .adverb: 3
        }
    }

    public static func from(code: String) -> PartOfSpeech {
        PartOfSpeech(rawValue: code) ?? .noun
    }
}

/// Lightweight summary used in search results, lists, and discovery rows.
public struct WordSummary: Identifiable, Hashable, Sendable, Codable {
    public let id: Int
    public let word: String
    public let ipaUS: String?
    public let ipaUK: String?
    public let primaryPOS: PartOfSpeech
    public let primaryDefinition: String
    public let senseCount: Int
    public let freqRank: Int?
    public let matchReason: MatchReason?

    public init(
        id: Int,
        word: String,
        ipaUS: String?,
        ipaUK: String?,
        primaryPOS: PartOfSpeech,
        primaryDefinition: String,
        senseCount: Int,
        freqRank: Int?,
        matchReason: MatchReason? = nil
    ) {
        self.id = id
        self.word = word
        self.ipaUS = ipaUS
        self.ipaUK = ipaUK
        self.primaryPOS = primaryPOS
        self.primaryDefinition = primaryDefinition
        self.senseCount = senseCount
        self.freqRank = freqRank
        self.matchReason = matchReason
    }

    public func preferredIPA(for accent: PronunciationAccent) -> String? {
        switch accent {
        case .us: ipaUS ?? ipaUK
        case .uk: ipaUK ?? ipaUS
        }
    }
}

public enum MatchReason: Hashable, Sendable, Codable {
    case exact
    case inflection(String)
    case prefix
    case contains
    case definition
    case suggestion(distance: Int)

    public var label: String? {
        switch self {
        case .exact: nil
        case .inflection(let form): "Form: \(form)"
        case .prefix: nil
        case .contains: "Contains match"
        case .definition: "Definition match"
        case .suggestion: "Did you mean?"
        }
    }
}

public struct RelatedWord: Hashable, Sendable, Codable, Identifiable {
    public var id: String { "\(relation)-\(word)" }
    public let word: String
    public let relation: String
}

public struct EtymologyStep: Hashable, Sendable, Codable, Identifiable {
    public var id: String { "\(code)-\(term)" }
    public let lang: String
    public let code: String
    public let term: String
}

public struct EtymologyOrigin: Hashable, Sendable, Codable, Identifiable {
    public var id: String { "\(code)-\(term)" }
    public let lang: String
    public let code: String
    public let term: String
    public let chain: [EtymologyStep]?

    public var formattedLineage: String {
        var parts = ["\(lang) “\(term)”"]
        if let chain {
            for step in chain {
                parts.append("\(step.lang) “\(step.term)”")
            }
        }
        return parts.joined(separator: "  ←  ")
    }
}

public struct SenseEntry: Identifiable, Hashable, Sendable, Codable {
    public let id: Int
    public let synsetID: String
    public let pos: PartOfSpeech
    public let order: Int
    public let definition: String
    public let examples: [String]
    public let synonyms: [String]
    public let antonyms: [String]
    public let related: [RelatedWord]
    public let topic: String?
}

public struct SenseGroup: Identifiable, Hashable, Sendable {
    public var id: PartOfSpeech { pos }
    public let pos: PartOfSpeech
    public let senses: [SenseEntry]
}

/// Complete dictionary entry backed directly by bundled open licensed data.
public struct WordEntry: Identifiable, Hashable, Sendable, Codable {
    public let id: Int
    public let word: String
    public let ipaUS: String?
    public let ipaUK: String?
    public let forms: [String]
    public let etymologies: [EtymologyOrigin]
    public let freqRank: Int?
    public let senses: [SenseEntry]

    public var summary: WordSummary {
        WordSummary(
            id: id,
            word: word,
            ipaUS: ipaUS,
            ipaUK: ipaUK,
            primaryPOS: senses.first?.pos ?? .noun,
            primaryDefinition: senses.first?.definition ?? "",
            senseCount: senses.count,
            freqRank: freqRank
        )
    }

    public var groupedSenses: [SenseGroup] {
        let dict = Dictionary(grouping: senses, by: \.pos)
        return PartOfSpeech.allCases.compactMap { pos in
            guard let items = dict[pos], !items.isEmpty else { return nil }
            return SenseGroup(pos: pos, senses: items)
        }
    }

    public var allSynonyms: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for s in senses {
            for syn in s.synonyms where seen.insert(syn.lowercased()).inserted {
                result.append(syn)
            }
        }
        return result
    }

    public var allAntonyms: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for s in senses {
            for ant in s.antonyms where seen.insert(ant.lowercased()).inserted {
                result.append(ant)
            }
        }
        return result
    }

    public var allRelated: [RelatedWord] {
        var seen = Set<String>()
        var result: [RelatedWord] = []
        for s in senses {
            for rel in s.related where seen.insert(rel.word.lowercased()).inserted {
                result.append(rel)
            }
        }
        return result
    }

    public func preferredIPA(for accent: PronunciationAccent) -> String? {
        switch accent {
        case .us: ipaUS ?? ipaUK
        case .uk: ipaUK ?? ipaUS
        }
    }
}

public enum SearchScope: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case definitions = "Definitions"
    case contains = "Contains"

    public var id: String { rawValue }
}

public struct SearchResponse: Sendable {
    public let query: String
    public let results: [WordSummary]
    public let suggestions: [WordSummary]
    public let elapsedMilliseconds: Double

    public static let empty = SearchResponse(query: "", results: [], suggestions: [], elapsedMilliseconds: 0)
}

public struct DatabaseMetadata: Sendable {
    public let wordCount: Int
    public let senseCount: Int
    public let ipaUSCount: Int
    public let ipaUKCount: Int
    public let etymologyCount: Int
    public let exampleWordCount: Int
    public let wotdPoolCount: Int
    public let builtAt: String
    public let fileSizeBytes: Int64
}

public enum PronunciationAccent: String, CaseIterable, Identifiable, Sendable, Codable {
    case us = "US"
    case uk = "UK"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .us: "American English (US)"
        case .uk: "British English (UK)"
        }
    }

    public var speechLocale: String {
        switch self {
        case .us: "en-US"
        case .uk: "en-GB"
        }
    }
}

/// Curated offline exploration categories backed by real WordNet domain topics.
public struct ExploreTopic: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let systemImage: String
    public let dbTopics: [String]

    public static let curated: [ExploreTopic] = [
        ExploreTopic(
            id: "cognition",
            title: "Mind & Thought",
            subtitle: "Ideas, perception & reasoning",
            systemImage: "brain.head.profile",
            dbTopics: ["cognition", "perception"]
        ),
        ExploreTopic(
            id: "emotion",
            title: "Feelings",
            subtitle: "Nuanced emotions & states",
            systemImage: "heart.text.square",
            dbTopics: ["feeling", "emotion"]
        ),
        ExploreTopic(
            id: "communication",
            title: "Expression",
            subtitle: "Language, rhetoric & writing",
            systemImage: "text.bubble",
            dbTopics: ["communication"]
        ),
        ExploreTopic(
            id: "nature",
            title: "Nature",
            subtitle: "Phenomena, flora & earth",
            systemImage: "leaf",
            dbTopics: ["phenomenon", "plant", "object"]
        ),
        ExploreTopic(
            id: "arts",
            title: "Arts & Craft",
            subtitle: "Creation, design & skill",
            systemImage: "paintpalette",
            dbTopics: ["creation", "artifact", "act"]
        ),
        ExploreTopic(
            id: "time",
            title: "Time & Change",
            subtitle: "Intervals, rhythm & era",
            systemImage: "clock",
            dbTopics: ["time", "change", "temporal"]
        )
    ]
}
