import SwiftUI
import SwiftData
import PhotosUI

/// Bir günün günlük kaydını yazma ve düzenleme ekranı.
struct JournalEditorView: View {
    let date: Date

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var mood: JournalMood?
    @State private var text = ""
    @State private var prompt = ""
    @State private var loaded = false
    @FocusState private var textFocused: Bool
    @State private var aiComment: String?
    @State private var aiError: String?
    @State private var aiLoading = false

    // Fotoğraf ve ses notları "Kaydet"e kadar yalnızca bu ekranda durur.
    @State private var drafts: [DraftAttachment] = []
    @State private var removedIDs: Set<UUID> = []
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var recorder = VoiceRecorder()
    @State private var player = VoicePlayer()
    @State private var micDenied = false
    @State private var previewing: DraftAttachment?
    @State private var dictation = Dictation()
    @State private var transcribingID: UUID?
    @State private var speechError: String?
    /// Cihazda tanıma yoksa onay sorulurken bekleyen iş.
    @State private var pendingSpeech: PendingSpeech?

    private enum PendingSpeech {
        case dictation
        case note(DraftAttachment)
    }

    static let maxPhotos = 6
    static let maxVoiceNotes = 4

    private var isEmpty: Bool {
        mood == nil && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var photos: [DraftAttachment] { drafts.filter { $0.kind == .photo } }
    private var voiceNotes: [DraftAttachment] { drafts.filter { $0.kind == .audio } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        ForEach(JournalMood.allCases) { option in
                            Button {
                                mood = (mood == option) ? nil : option
                            } label: {
                                Text(verbatim: option.emoji)
                                    .font(.title)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        mood == option ? Color.green.opacity(0.25) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: option.label))
                            .accessibilityAddTraits(mood == option ? .isSelected : [])
                        }
                    }
                } header: {
                    Text("Bugün nasılsın?")
                }

                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        // Klavyenin üstündeki "Bitti" düğmesi alanın sağ alt köşesine biniyor;
                        // son satır onun altında kalmasın diye yazıya alt boşluk bırakılır.
                        .contentMargins(.bottom, 44, for: .scrollContent)
                        .focused($textFocused)
                        .accessibilityIdentifier("journalText")
                        .accessibilityLabel(Text("Günlük yazısı"))
                    if ModuleState.shared.isOn(.voice) || dictation.isListening {
                        dictationRow
                    }
                } header: {
                    Text(verbatim: prompt)
                        .textCase(nil)
                }

                attachmentsSection

                if JournalAI.isEnabled || aiComment != nil {
                    Section {
                        if let aiComment {
                            Text(verbatim: aiComment)
                                .accessibilityIdentifier("aiComment")
                        }
                        if let aiError {
                            Label { Text(verbatim: aiError) } icon: {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                            }
                            .font(.footnote)
                        }
                        if JournalAI.isEnabled {
                            Button {
                                Task { await requestComment() }
                            } label: {
                                HStack {
                                    Label {
                                        aiComment == nil ? Text("AI yorumu al") : Text("Yorumu yenile")
                                    } icon: {
                                        Image(systemName: "sparkles")
                                    }
                                    if aiLoading {
                                        Spacer()
                                        ProgressView()
                                    }
                                }
                            }
                            .disabled(aiLoading || isEmpty)
                        }
                    } header: {
                        Text("AI yorumu")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(date, format: .dateTime.day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") {
                        if hasChanges { confirmingDiscard = true } else { discard() }
                    }
                    .confirmationDialog("Değişiklikler kaydedilmesin mi?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Değişiklikleri sil", role: .destructive) { discard() }
                        Button("Yazmaya devam et", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        finishDictation()
                        finishRecording()
                        player.stop()
                        commitAttachments()
                        JournalActions.save(
                            date: date, mood: mood, text: text, prompt: prompt,
                            keepEmpty: !drafts.isEmpty, in: context
                        )
                        // Kullanıcı açtıysa ruh hali Sağlık'a da yazılır.
                        let savedMood = mood, day = date
                        Task { await HealthWriter.recordMood(savedMood, day: day) }
                        dismiss()
                    }
                    .disabled(isEmpty && drafts.isEmpty && !hadEntry)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Bitti") { textFocused = false }
                }
            }
            .onAppear(perform: load)
            .interactiveDismissDisabled(hasChanges)
            .onChange(of: pickedPhotos) { _, items in
                guard !items.isEmpty else { return }
                pickedPhotos = []
                Task { await addPhotos(items) }
            }
            .alert("Mikrofon izni kapalı", isPresented: $micDenied) {
                Button("Tamam") {}
            } message: {
                Text("Ses notu kaydetmek için Ayarlar'dan Tohum'a mikrofon izni verebilirsin.")
            }
            .alert(
                "Konuşma tanıma",
                isPresented: Binding(get: { speechError != nil }, set: { if !$0 { speechError = nil } })
            ) {
                Button("Tamam") {}
            } message: {
                Text(verbatim: speechError ?? "")
            }
            .confirmationDialog(
                "Ses Apple'a gönderilsin mi?",
                isPresented: Binding(get: { pendingSpeech != nil }, set: { if !$0 { pendingSpeech = nil } }),
                titleVisibility: .visible
            ) {
                Button("Devam et") {
                    UserDefaults.standard.set(true, forKey: SpeechEngine.serverAllowedKey)
                    let pending = pendingSpeech
                    pendingSpeech = nil
                    switch pending {
                    case .dictation: startDictation()
                    case .note(let note): transcribe(note)
                    case nil: break
                    }
                }
                Button("Vazgeç", role: .cancel) { pendingSpeech = nil }
            } message: {
                Text("Bu dilde konuşma tanıma telefonda yapılamıyor. Devam edersen ses, yazıya çevrilmek için Apple'ın sunucularına gönderilir.")
            }
            .fullScreenCover(item: $previewing) { photo in
                PhotoPreview(image: photo.image) { previewing = nil }
            }
        }
    }

    // MARK: Fotoğraf ve ses

    private var attachmentsSection: some View {
        Section {
            if !photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(photos) { photo in
                            photoThumbnail(photo)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            ForEach(voiceNotes) { note in
                HStack(spacing: 12) {
                    Button {
                        player.toggle(id: note.id, data: note.data)
                    } label: {
                        Image(systemName: player.playingID == note.id ? "stop.circle.fill" : "play.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.playingID == note.id ? Text("Durdur") : Text("Ses notunu çal"))
                    Text("Ses notu")
                    Spacer()
                    Text(verbatim: VoiceNoteFormat.duration(note.duration))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if transcribingID == note.id {
                        ProgressView()
                    } else {
                        Button {
                            transcribe(note)
                        } label: {
                            Image(systemName: "text.quote").foregroundStyle(.green)
                        }
                        .buttonStyle(.plain)
                        .disabled(transcribingID != nil)
                        .accessibilityLabel(Text("Yazıya dök"))
                        .accessibilityIdentifier("voiceTranscribe")
                    }
                    Button {
                        remove(note)
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Ses notunu sil"))
                }
                // Satırın içindeki düğmeler (yazıya dök, sil) kendi kimlikleriyle erişilebilir kalsın.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("voiceNote")
            }
            if photos.count < Self.maxPhotos {
                PhotosPicker(
                    selection: $pickedPhotos,
                    maxSelectionCount: Self.maxPhotos - photos.count,
                    matching: .images
                ) {
                    Label("Fotoğraf ekle", systemImage: "photo")
                }
            }
            if recorder.isRecording {
                Button {
                    finishRecording()
                } label: {
                    Label {
                        Text("Kaydı bitir (\(VoiceNoteFormat.duration(recorder.elapsed)))")
                    } icon: {
                        Image(systemName: "stop.circle.fill").foregroundStyle(.red)
                    }
                }
                .accessibilityIdentifier("voiceStop")
            } else if ModuleState.shared.isOn(.voice), voiceNotes.count < Self.maxVoiceNotes {
                Button {
                    textFocused = false
                    player.stop()
                    finishDictation()
                    Task {
                        if !(await recorder.start()) { micDenied = true }
                    }
                } label: {
                    Label("Ses notu kaydet", systemImage: "mic")
                }
                .accessibilityIdentifier("voiceRecord")
            }
        } header: {
            if ModuleState.shared.isOn(.voice) || !voiceNotes.isEmpty {
                Text("Fotoğraf ve ses")
            } else {
                Text("Fotoğraf")
            }
        }
    }

    private func photoThumbnail(_ photo: DraftAttachment) -> some View {
        ZStack(alignment: .topTrailing) {
            Button {
                previewing = photo
            } label: {
                Group {
                    if let image = photo.image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Color.secondary.opacity(0.2)
                    }
                }
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Fotoğraf"))
            .accessibilityIdentifier("journalPhoto")
            Button {
                remove(photo)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.6))
            }
            .buttonStyle(.plain)
            .padding(4)
            .accessibilityLabel(Text("Fotoğrafı sil"))
        }
    }

    private func addPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard photos.count < Self.maxPhotos,
                  let raw = try? await item.loadTransferable(type: Data.self),
                  let data = JournalPhoto.prepared(raw) else { continue }
            drafts.append(DraftAttachment(kind: .photo, data: data))
        }
    }

    // MARK: Dikte ve döküm

    @ViewBuilder
    private var dictationRow: some View {
        if dictation.isListening {
            VStack(alignment: .leading, spacing: 6) {
                if !dictation.partial.isEmpty {
                    Text(verbatim: dictation.partial)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("dictationPartial")
                }
                Button {
                    finishDictation()
                } label: {
                    Label {
                        Text("Dikteyi bitir")
                    } icon: {
                        Image(systemName: "stop.circle.fill").foregroundStyle(.red)
                    }
                }
                .accessibilityIdentifier("dictateStop")
            }
        } else {
            Button {
                startDictation()
            } label: {
                Label("Konuşarak yaz", systemImage: "mic.badge.plus")
            }
            .disabled(recorder.isRecording)
            .accessibilityIdentifier("dictate")
        }
    }

    private func startDictation() {
        if SpeechEngine.needsServerConsent {
            pendingSpeech = .dictation
            return
        }
        textFocused = false
        player.stop()
        Task {
            do {
                try await dictation.start()
            } catch {
                speechError = error.localizedDescription
            }
        }
    }

    private func finishDictation() {
        guard dictation.isListening else { return }
        text = SpeechText.append(dictation.stop(), to: text)
    }

    /// Ses notunu yazıya döker ve günlük yazısının sonuna ekler; ses notu yerinde kalır.
    private func transcribe(_ note: DraftAttachment) {
        if SpeechEngine.needsServerConsent {
            pendingSpeech = .note(note)
            return
        }
        player.stop()
        transcribingID = note.id
        Task {
            defer { transcribingID = nil }
            do {
                let result = try await SpeechEngine.transcribe(note.data)
                if result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    speechError = String(localized: "Ses notunda anlaşılır bir konuşma bulunamadı.")
                } else {
                    text = SpeechText.append(result, to: text)
                }
            } catch {
                speechError = error.localizedDescription
            }
        }
    }

    private func finishRecording() {
        guard recorder.isRecording, let result = recorder.stop() else { return }
        drafts.append(DraftAttachment(kind: .audio, data: result.data, duration: result.duration))
    }

    private func remove(_ draft: DraftAttachment) {
        if player.playingID == draft.id { player.stop() }
        if draft.isSaved { removedIDs.insert(draft.id) }
        drafts.removeAll { $0.id == draft.id }
    }

    /// Ekrandaki ekleme ve silmeleri veritabanına işler.
    private func commitAttachments() {
        if !removedIDs.isEmpty {
            JournalActions.attachments(for: date, in: context)
                .filter { removedIDs.contains($0.id) }
                .forEach(context.delete)
        }
        for draft in drafts where !draft.isSaved {
            JournalActions.addAttachment(
                draft.kind, data: draft.data, duration: draft.duration,
                date: date, createdAt: draft.createdAt, in: context
            )
        }
    }

    @State private var hadEntry = false
    /// Açılıştaki yazı ve ruh hali; değişiklik varsa sayfa uyarısız kapanmaz.
    @State private var initialText = ""
    @State private var initialMood: JournalMood?
    @State private var confirmingDiscard = false

    private var hasChanges: Bool {
        loaded && (text != initialText || mood != initialMood || !removedIDs.isEmpty
            || drafts.contains { !$0.isSaved } || recorder.isRecording)
    }

    private func discard() {
        dictation.stop()
        recorder.cancel()
        player.stop()
        dismiss()
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let entry = JournalActions.entry(for: date, in: context) {
            hadEntry = true
            mood = JournalMood(rawValue: entry.mood)
            text = entry.text
            prompt = entry.prompt.isEmpty ? JournalPrompts.prompt(for: date) : entry.prompt
            aiComment = entry.aiComment
        } else {
            prompt = JournalPrompts.prompt(for: date)
        }
        initialText = text
        initialMood = mood
        drafts = JournalActions.attachments(for: date, in: context).compactMap { saved in
            saved.data.map {
                DraftAttachment(
                    id: saved.id, kind: saved.kind, data: $0, duration: saved.duration,
                    createdAt: saved.createdAt, isSaved: true
                )
            }
        }
    }
}

extension JournalEditorView {
    /// Yazıyı önce kaydeder, sonra seçili AI'dan yorum ister ve yorumu kayda yazar.
    @MainActor
    fileprivate func requestComment() async {
        textFocused = false
        aiError = nil
        guard let entry = JournalActions.save(
            date: date, mood: mood, text: text, prompt: prompt, keepEmpty: !drafts.isEmpty, in: context
        ) else { return }
        hadEntry = true
        // Sağlık verisiyle işaretlenen alışkanlıkların durumu Sağlık'tan türer; AI'a gönderilmez.
        let habits = Calendar.current.isDateInToday(date) ? HabitActions.activeHabits(in: context).filter(\.isAIShareable) : []
        let input = JournalAIInput(
            text: entry.text,
            moodLabel: mood?.label,
            question: prompt,
            doneHabits: habits.filter { HabitActions.isDone($0) }.map(\.name),
            pendingHabits: habits.filter { !HabitActions.isDone($0) }.map(\.name)
        )
        aiLoading = true
        defer { aiLoading = false }
        do {
            let comment = try await JournalAI.commenter().comment(on: input)
            entry.aiComment = comment
            try? context.save()
            aiComment = comment
        } catch {
            aiError = error.localizedDescription
        }
    }
}

/// Düzenleme ekranındaki bir fotoğraf ya da ses notu.
struct DraftAttachment: Identifiable {
    var id = UUID()
    var kind: JournalAttachmentKind
    var data: Data
    var duration: Double = 0
    var createdAt = Date()
    /// Veritabanında zaten var mı (yoksa "Kaydet"te eklenir)?
    var isSaved = false
    /// Küçük resim her çizimde yeniden çözülmesin diye bir kez hazırlanır.
    let image: UIImage?

    init(id: UUID = UUID(), kind: JournalAttachmentKind, data: Data, duration: Double = 0,
         createdAt: Date = Date(), isSaved: Bool = false) {
        self.id = id
        self.kind = kind
        self.data = data
        self.duration = duration
        self.createdAt = createdAt
        self.isSaved = isSaved
        self.image = kind == .photo ? UIImage(data: data) : nil
    }
}

private struct PhotoPreview: View {
    let image: UIImage?
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.2), in: Circle())
            }
            .padding()
            .accessibilityLabel(Text("Kapat"))
        }
    }
}

#Preview {
    JournalEditorView(date: Date())
        .modelContainer(try! SharedStore.inMemoryContainer())
}
