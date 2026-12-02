import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import WidgetKit

/// Dışa aktarma ve yedek: veriler kullanıcınındır, istediği zaman alıp götürebilir.
struct DataView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var document: BackupDocument?
    @State private var exportType: UTType = .json
    @State private var exportName = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var message: String?
    @State private var showingMessage = false
    @AppStorage(AutoBackup.enabledKey) private var autoBackup = false
    @State private var lastBackup = AutoBackup.lastRun
    @State private var restoring = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        export(json: true)
                    } label: {
                        Label("Yedek al (JSON)", systemImage: "externaldrive")
                    }
                    .accessibilityIdentifier("exportJSON")
                    Button {
                        export(json: false)
                    } label: {
                        Label("Tablo olarak dışa aktar (CSV)", systemImage: "tablecells")
                    }
                    .accessibilityIdentifier("exportCSV")
                    Button {
                        exportPDF()
                    } label: {
                        Label("Günlüğü PDF olarak dışa aktar", systemImage: "doc.richtext")
                    }
                    .accessibilityIdentifier("exportPDF")
                } header: {
                    Text("Dışa aktar")
                } footer: {
                    Text("Yedek; alışkanlıkları, işaretleri, günlük yazılarını ve odak oturumlarını içerir. Fotoğraf ve ses notları yedeğe girmez. CSV yalnızca işaretleri içerir ve tablo uygulamalarında açılır. PDF, günlük yazılarını okunur bir belge olarak verir.")
                }

                Section {
                    Toggle("Otomatik haftalık yedek", isOn: autoBackupBinding)
                        .accessibilityIdentifier("autoBackupToggle")
                    if let lastBackup {
                        LabeledContent("Son yedek") {
                            Text(lastBackup, format: .dateTime.day().month().year().hour().minute())
                        }
                        .accessibilityIdentifier("autoBackupLast")
                    }
                    Button {
                        backupNow()
                    } label: {
                        Label("Şimdi yedekle", systemImage: "arrow.clockwise")
                    }
                    .accessibilityIdentifier("autoBackupNow")
                } header: {
                    Text("Otomatik yedek")
                } footer: {
                    if JournalLock.shared.isEnabled {
                        Text("Açarsan Tohum haftada bir, uygulamayı açtığında Dosyalar uygulamasındaki Tohum klasörüne bir yedek yazar ve son dört yedeği tutar. Günlük kilitli olduğu için günlük yazıları bu yedeklere girmez; onlar için yukarıdaki \"Yedek al\" düğmesini kullan.")
                    } else {
                        Text("Açarsan Tohum haftada bir, uygulamayı açtığında Dosyalar uygulamasındaki Tohum klasörüne bir yedek yazar ve son dört yedeği tutar. Dosyalar şifrelenmez; içinde günlük yazıların da olur.")
                    }
                }

                Section {
                    Button {
                        importing = true
                    } label: {
                        HStack {
                            Label("Yedekten geri yükle", systemImage: "arrow.down.doc")
                            if restoring {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(restoring)
                    .accessibilityIdentifier("importBackup")
                } header: {
                    Text("Geri yükle")
                } footer: {
                    Text("Geri yükleme hiçbir şeyi silmez: yedekte olup telefonda olmayan kayıtlar eklenir, var olanlara dokunulmaz.")
                }
            }
            .navigationTitle("Veriler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .fileExporter(
                isPresented: $exporting,
                document: document,
                contentType: exportType,
                defaultFilename: exportName
            ) { result in
                if case .failure(let error) = result {
                    show(error.localizedDescription)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url): restore(from: url)
                case .failure(let error): show(error.localizedDescription)
                }
            }
            .alert("Veriler", isPresented: $showingMessage) {
                Button("Tamam") {}
            } message: {
                Text(verbatim: message ?? "")
            }
        }
    }

    private func backupNow() {
        Task {
            guard await confirmIdentity() else { return }
            do {
                try AutoBackup.runNow(in: context)
                lastBackup = AutoBackup.lastRun
            } catch {
                show(error.localizedDescription)
            }
        }
    }

    /// Otomatik yedeği açmak da kilitliyken kimlik ister.
    private var autoBackupBinding: Binding<Bool> {
        Binding(get: { autoBackup }, set: { on in
            guard on else { autoBackup = false; return }
            Task { if await confirmIdentity() { autoBackup = true } }
        })
    }

    /// Günlük kilitliyse, günlüğü içeren dosyalar kimlik doğrulanmadan dışarı verilmez.
    private func confirmIdentity() async -> Bool {
        guard JournalLock.shared.isEnabled else { return true }
        return await JournalLock.authenticate(reason: String(localized: "Günlüğünü dışa aktarmak için"))
    }

    private func exportPDF() {
        Task {
            guard await confirmIdentity() else { return }
            let entries = ((try? context.fetch(FetchDescriptor<JournalEntry>())) ?? []).map {
                JournalPDF.Entry(date: $0.date, mood: $0.mood, prompt: $0.prompt, text: $0.text)
            }
            document = BackupDocument(data: JournalPDF.render(entries: entries))
            exportType = .pdf
            exportName = Backup.fileName(extension: "pdf")
            exporting = true
        }
    }

    private func export(json: Bool) {
        if json {
            Task {
                guard await confirmIdentity() else { return }
                write(json: true)
            }
        } else {
            write(json: false)
        }
    }

    private func write(json: Bool) {
        let file = Backup.make(in: context)
        do {
            if json {
                document = BackupDocument(data: try Backup.encode(file))
                exportType = .json
                exportName = Backup.fileName(extension: "json")
            } else {
                document = BackupDocument(data: Data(Backup.csv(file).utf8))
                exportType = .commaSeparatedText
                exportName = Backup.fileName(extension: "csv")
            }
            exporting = true
        } catch {
            show(error.localizedDescription)
        }
    }

    /// Büyük yedekler dakikalar sürebilir: ayrı bir bağlamda, ekranı dondurmadan yüklenir
    /// ve her alışkanlıktan sonra kaydedilir (yarıda kalırsa o ana kadarkiler kalır).
    private func restore(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file: BackupFile
        do {
            file = try Backup.decode(try Data(contentsOf: url))
        } catch let error as BackupError {
            show(error.localizedDescription)
            return
        } catch {
            show(String(localized: "Dosya okunamadı."))
            return
        }
        restoring = true
        let container = context.container
        Task.detached(priority: .userInitiated) {
            let background = ModelContext(container)
            background.autosaveEnabled = false
            let result = Backup.restore(file, in: background, saveEachHabit: true)
            await MainActor.run {
                restoring = false
                WidgetCenter.shared.reloadAllTimelines()
                ReminderScheduler.resync(in: context)
                if result.isEmpty {
                    show(String(localized: "Yedekteki her şey zaten telefonda. Eklenecek yeni kayıt yok."))
                } else {
                    show(String(localized: "Geri yüklendi: \(result.habits) alışkanlık, \(result.logs) işaret, \(result.journal) günlük kaydı, \(result.focus) odak oturumu."))
                }
            }
        }
    }

    private func show(_ text: String) {
        message = text
        showingMessage = true
    }
}

#Preview {
    DataView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
