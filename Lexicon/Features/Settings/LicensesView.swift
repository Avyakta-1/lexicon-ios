import SwiftUI

struct LicensesView: View {
    private let sources: [(title: String, license: String, detail: String, file: String)] = [
        (
            "Open English WordNet 2026",
            "CC BY 4.0 / Princeton WordNet License",
            "Core English headwords, parts of speech, definitions, example sentences, synonyms, antonyms, inflections, related concepts, and selected US/GB IPA pronunciations. Derived from Princeton University WordNet.",
            "oewn-LICENSE"
        ),
        (
            "US English IPA (ipa-dict / cmudict-ipa)",
            "MIT License",
            "General American phonemic IPA transcriptions from open-dict-data/ipa-dict (based on cmudict-ipa with syllabify stress markers). GPL-licensed datasets were intentionally excluded.",
            "ipa-dict-LICENSE"
        ),
        (
            "FrequencyWords (en_50k)",
            "CC BY-SA 4.0 (content) / MIT (code)",
            "English word frequency rankings by Hermit Dave used for search relevance ordering and Word of the Day curation.",
            "frequency-words-LICENSE"
        ),
        (
            "Etymological WordNet (2013-02-08)",
            "CC BY-SA 3.0",
            "Multilingual etymology and word-origin lineages compiled by Gerard de Melo from English Wiktionary contributions.",
            "etymwn-LICENSE"
        )
    ]

    var body: some View {
        List {
            Section {
                Text("Lexicon bundles open, redistributable linguistic datasets directly inside the app so it works completely offline. No linguistic content is fabricated.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ForEach(sources, id: \.title) { src in
                Section(src.title) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(src.license)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LexiconTheme.accent)
                        Text(src.detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)

                    NavigationLink("View License Notice") {
                        LicenseTextView(title: src.title, resourceName: src.file)
                    }
                }
            }
        }
        .navigationTitle("Sources & Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LicenseTextView: View {
    let title: String
    let resourceName: String

    private var text: String {
        if let url = Bundle.main.url(forResource: resourceName, withExtension: "txt", subdirectory: "Licenses"),
           let content = try? String(contentsOf: url, encoding: .utf8) {
            return content
        }
        return "License notice file bundled at Licenses/\(resourceName).txt."
    }

    var body: some View {
        ScrollView {
            Text(text)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
