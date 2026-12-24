import SwiftUI

@main
struct LexiconApp: App {
    @State private var settings = AppSettings()
    @State private var speech = SpeechService()
    @State private var vocabulary: UserVocabularyStore?
    @State private var database: DictionaryDatabase?
    @State private var startupError: String?

    init() {
        do {
            let db = try DictionaryDatabase()
            let vocab = try UserVocabularyStore()
            _database = State(initialValue: db)
            _vocabulary = State(initialValue: vocab)
        } catch {
            _startupError = State(initialValue: error.localizedDescription)
        }
    }

    var body: some Scene {
        WindowGroup {
            if let database, let vocabulary {
                RootTabView(database: database)
                    .environment(settings)
                    .environment(speech)
                    .environment(vocabulary)
                    .preferredColorScheme(settings.appearance.colorScheme)
                    .tint(LexiconTheme.accent)
            } else {
                ContentUnavailableView(
                    "Dictionary Unavailable",
                    systemImage: "exclamationmark.triangle",
                    description: Text(startupError ?? "Unable to initialize the local dictionary database.")
                )
            }
        }
    }
}
