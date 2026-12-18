import SwiftUI

struct SpringBoxNote: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var body: String
    var updatedAt: Date
}

struct NotesAppView: View {
    @EnvironmentObject var sb: SpringBoardState

    @State private var notes: [SpringBoxNote] = []
    @State private var selectedNote: SpringBoxNote? = nil

    private var notesFileURL: URL {
        ContainerManager.shared.preferencesURL.appendingPathComponent("notes.json")
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(notes) { note in
                    Button {
                        selectedNote = note
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(note.title.isEmpty ? "Untitled Note" : note.title)
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text(note.body.isEmpty ? "No additional text" : note.body)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .onDelete { idxSet in
                    notes.remove(atOffsets: idxSet)
                    saveNotes()
                }
            }
            .navigationTitle("Notes")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        let n = SpringBoxNote(id: UUID().uuidString, title: "New Note", body: "", updatedAt: Date())
                        notes.insert(n, at: 0)
                        saveNotes()
                        selectedNote = n
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    Button {
                        sb.activeApp = nil
                    } label: {
                        Image(systemName: "house.fill")
                    }
                }
            }
            .sheet(item: $selectedNote) { note in
                NoteEditorSheet(note: note) { updated in
                    if let idx = notes.firstIndex(where: { $0.id == updated.id }) {
                        notes[idx] = updated
                        saveNotes()
                    }
                }
            }
            .onAppear { loadNotes() }
        }
    }

    private func loadNotes() {
        if let data = try? Data(contentsOf: notesFileURL),
           let decoded = try? JSONDecoder().decode([SpringBoxNote].self, from: data) {
            notes = decoded
        } else {
            notes = [
                SpringBoxNote(
                    id: "welcome",
                    title: "Welcome to SpringBox",
                    body: "Your sandboxed /var/jb container is ready. Open Sileo to install tweaks and real .deb Snowboard icon themes!",
                    updatedAt: Date()
                )
            ]
            saveNotes()
        }
    }

    private func saveNotes() {
        if let data = try? JSONEncoder().encode(notes) {
            try? data.write(to: notesFileURL, options: .atomic)
        }
    }
}

struct NoteEditorSheet: View {
    @Environment(\.dismiss) var dismiss
    @State var note: SpringBoxNote
    let onSave: (SpringBoxNote) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TextField("Title", text: $note.title)
                    .font(.title2.bold())
                    .padding(.horizontal)
                    .padding(.top, 12)
                Divider()
                TextEditor(text: $note.body)
                    .padding(.horizontal, 12)
            }
            .navigationTitle("Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        note.updatedAt = Date()
                        onSave(note)
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}
