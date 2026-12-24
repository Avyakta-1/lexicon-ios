import SwiftUI

struct SettingsView: View {
    let database: DictionaryDatabase
    @Environment(AppSettings.self) private var settings
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(SpeechService.self) private var speech

    @State private var metadata: DatabaseMetadata?
    @State private var showExportSheet = false
    @State private var showResetAlert = false
    @State private var showClearHistoryAlert = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                // Appearance & Reading
                Section("Appearance & Typography") {
                    Picker("Theme", selection: $settings.appearance) {
                        ForEach(AppAppearance.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    Toggle("Serif Headwords (New York)", isOn: $settings.useSerifHeadwords)
                    Toggle("Expand Examples by Default", isOn: $settings.showExamplesExpanded)
                }

                // Pronunciation
                Section {
                    Picker("Preferred Accent", selection: $settings.accent) {
                        ForEach(PronunciationAccent.allCases) { accent in
                            Text(accent.label).tag(accent)
                        }
                    }
                    .onChange(of: settings.accent) { _, _ in
                        // Reset explicit voice when switching accents so auto picks the best voice for the new accent
                        settings.preferredVoiceID = ""
                    }

                    let voices = speech.availableVoices(for: settings.accent)
                    Picker("Voice", selection: $settings.preferredVoiceID) {
                        Text("Best Available (\(speech.activeVoiceSummary(for: settings.accent, preferredID: "")))")
                            .tag("")
                        ForEach(voices) { voice in
                            Text(voice.displayTitle).tag(voice.id)
                        }
                    }

                    Picker("Speaking Speed", selection: $settings.speechRatePreset) {
                        ForEach(SpeechRatePreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }

                    Button {
                        Haptics.light(enabled: settings.hapticsEnabled)
                        speech.speak(
                            "serendipity",
                            accent: settings.accent,
                            preferredVoiceID: settings.preferredVoiceID,
                            rate: settings.speechRatePreset
                        )
                    } label: {
                        Label("Preview Pronunciation (“serendipity”)", systemImage: "speaker.wave.2")
                    }
                } header: {
                    Text("Pronunciation")
                } footer: {
                    Text("Uses Apple's on-device speech engine (robotic legacy & novelty voices are automatically filtered out). For even more natural studio-like offline voices, download Enhanced or Premium voices in iOS Settings → Accessibility → Read & Speak → Voices.")
                }

                // Learning & Feedback
                Section("Learning & Interaction") {
                    Stepper("Daily Goal: \(settings.dailyGoal) words", value: $settings.dailyGoal, in: 5...50, step: 5)
                    Toggle("Haptic Feedback", isOn: $settings.hapticsEnabled)
                    Toggle("Save Search History", isOn: $settings.saveSearchHistory)
                }

                // Personal Data
                Section("Personal Data") {
                    Button {
                        showExportSheet = true
                    } label: {
                        Label("Export Vocabulary", systemImage: "square.and.arrow.up")
                    }
                    .disabled(vocabulary.savedWords.isEmpty)

                    Button(role: .destructive) {
                        showClearHistoryAlert = true
                    } label: {
                        Label("Clear Search & View History", systemImage: "clock.arrow.circlepath")
                    }

                    Button(role: .destructive) {
                        showResetAlert = true
                    } label: {
                        Label("Reset Learning Progress", systemImage: "arrow.counterclockwise")
                    }
                }

                // Offline Database Stats
                Section {
                    if let meta = metadata {
                        statRow("Headwords", meta.wordCount.formatted())
                        statRow("Definitions / Senses", meta.senseCount.formatted())
                        statRow("IPA Transcriptions (US / UK)", "\(meta.ipaUSCount.formatted()) / \(meta.ipaUKCount.formatted())")
                        statRow("Etymology Lineages", meta.etymologyCount.formatted())
                        statRow("Words with Examples", meta.exampleWordCount.formatted())
                        statRow("Local Database Size", ByteCountFormatter.string(fromByteCount: meta.fileSizeBytes, countStyle: .file))
                    } else {
                        ProgressView()
                    }
                } header: {
                    Text("Offline Dictionary")
                }

                // Privacy Guarantee
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(LexiconTheme.accent)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("100% On-Device Privacy")
                                .font(.subheadline.weight(.semibold))
                            Text("Lexicon contains no ads, no tracking, no analytics SDKs, and no network calls for dictionary lookups. Your searches and saved vocabulary never leave this iPhone.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Privacy")
                }

                // Attribution & About
                Section("About") {
                    NavigationLink {
                        LicensesView()
                    } label: {
                        Label("Data Sources & Licenses", systemImage: "doc.text")
                    }
                    statRow("Version", "1.0.0")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showExportSheet) {
                ExportVocabularySheet()
            }
            .alert("Clear History?", isPresented: $showClearHistoryAlert) {
                Button("Clear", role: .destructive) {
                    vocabulary.clearSearchHistory()
                    vocabulary.clearViewedHistory()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes your on-device search and recently viewed word history.")
            }
            .alert("Reset Learning Progress?", isPresented: $showResetAlert) {
                Button("Reset", role: .destructive) {
                    vocabulary.resetLearningProgress()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your saved words and collections will remain, but spaced repetition intervals and streaks will reset.")
            }
            .task {
                if metadata == nil {
                    metadata = await database.metadata()
                }
            }
        }
    }

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
