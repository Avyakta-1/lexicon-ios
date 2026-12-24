import Foundation

public struct SavedWord: Identifiable, Hashable, Sendable, Codable {
    public let id: Int
    public let word: String
    public let ipaUS: String?
    public let ipaUK: String?
    public let primaryPOS: PartOfSpeech
    public let primaryDefinition: String
    public let note: String
    public let savedAt: Date
    public let collectionIDs: [UUID]

    public var summary: WordSummary {
        WordSummary(
            id: id,
            word: word,
            ipaUS: ipaUS,
            ipaUK: ipaUK,
            primaryPOS: primaryPOS,
            primaryDefinition: primaryDefinition,
            senseCount: 1,
            freqRank: nil
        )
    }
}

public struct WordCollection: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public let name: String
    public let symbolName: String
    public let createdAt: Date
    public var wordCount: Int
}

public struct HistoryItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let wordID: Int?
    public let query: String
    public let primaryPOS: PartOfSpeech?
    public let primaryDefinition: String?
    public let timestamp: Date
}

public enum VocabularyExportFormat: String, CaseIterable, Identifiable, Sendable {
    case csv = "CSV"
    case json = "JSON"
    case text = "Plain Text"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .csv: "csv"
        case .json: "json"
        case .text: "txt"
        }
    }
}

public struct VocabularyExportRecord: Codable, Sendable {
    public let word: String
    public let partOfSpeech: String
    public let ipaUS: String?
    public let ipaUK: String?
    public let definition: String
    public let note: String
    public let collections: [String]
    public let savedAt: Date
}
