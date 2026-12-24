import SwiftUI

struct CreateCollectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var name = ""
    @State private var selectedSymbol = "folder"

    private let symbols = [
        "folder", "book", "graduationcap", "lightbulb", "star",
        "pencil.line", "quote.bubble", "briefcase", "globe", "heart"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Collection Name") {
                    TextField("e.g., Literature, GRE Prep, Rhetoric", text: $name)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 14) {
                        ForEach(symbols, id: \.self) { symbol in
                            Button {
                                Haptics.selection(enabled: settings.hapticsEnabled)
                                selectedSymbol = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.title3)
                                    .foregroundStyle(selectedSymbol == symbol ? Color.white : LexiconTheme.accent)
                                    .frame(width: 46, height: 46)
                                    .background(
                                        Circle()
                                            .fill(selectedSymbol == symbol ? LexiconTheme.accent : LexiconTheme.accent.opacity(0.10))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle("New Collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        vocabulary.createCollection(name: name, symbolName: selectedSymbol)
                        Haptics.success(enabled: settings.hapticsEnabled)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct AssignCollectionsSheet: View {
    let word: WordSummary
    @Environment(\.dismiss) private var dismiss
    @Environment(UserVocabularyStore.self) private var vocabulary
    @State private var showCreate = false

    var body: some View {
        NavigationStack {
            List {
                if vocabulary.collections.isEmpty {
                    ContentUnavailableView(
                        "No Collections",
                        systemImage: "folder",
                        description: Text("Create a collection to group “\(word.word)”.")
                    )
                } else {
                    ForEach(vocabulary.collections) { col in
                        let isMember = vocabulary.savedWord(id: word.id)?.collectionIDs.contains(col.id) ?? false
                        Button {
                            vocabulary.setMembership(word: word, in: col.id, isMember: !isMember)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: col.symbolName)
                                    .foregroundStyle(LexiconTheme.accent)
                                    .frame(width: 24)
                                Text(col.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if isMember {
                                    Image(systemName: "checkmark")
                                        .fontWeight(.semibold)
                                        .foregroundStyle(LexiconTheme.accent)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Collections")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showCreate = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New collection")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showCreate) {
                CreateCollectionSheet()
            }
        }
    }
}

struct NoteEditorSheet: View {
    let wordID: Int
    let word: String
    @Environment(\.dismiss) private var dismiss
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var noteText = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Personal note for “\(word)”")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.top, 12)

                TextEditor(text: $noteText)
                    .font(.body)
                    .padding(10)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal)

                Spacer()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        vocabulary.updateNote(for: wordID, note: noteText.trimmingCharacters(in: .whitespacesAndNewlines))
                        Haptics.success(enabled: settings.hapticsEnabled)
                        dismiss()
                    }
                }
            }
            .onAppear {
                noteText = vocabulary.savedWord(id: wordID)?.note ?? ""
            }
        }
    }
}

struct ExportVocabularySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(UserVocabularyStore.self) private var vocabulary
    @State private var format: VocabularyExportFormat = .csv

    private var exportContent: String {
        vocabulary.exportVocabulary(format: format)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Format") {
                    Picker("Export Format", selection: $format) {
                        ForEach(VocabularyExportFormat.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Preview (\(vocabulary.savedWords.count) words)") {
                    ScrollView {
                        Text(exportContent.prefix(1200))
                            .font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 220)
                }

                Section {
                    ShareLink(
                        item: exportContent,
                        subject: Text("Lexicon Vocabulary Export"),
                        message: Text("Exported \(vocabulary.savedWords.count) words from Lexicon.")
                    ) {
                        Label("Share / Save \(format.rawValue)", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }

                    Button {
                        UIPasteboard.general.string = exportContent
                    } label: {
                        Label("Copy to Clipboard", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .navigationTitle("Export Vocabulary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
