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
                } header: {
                    Text("Dışa aktar")
                } footer: {
                    Text("Yedek; alışkanlıkları, işaretleri, günlük yazılarını ve odak oturumlarını içerir. Fotoğraf ve ses notları yedeğe girmez. CSV yalnızca işaretleri içerir ve tablo uygulamalarında açılır.")
                }

                Section {
                    Button {
                        importing = true
                    } label: {
                        Label("Yedekten geri yükle", systemImage: "arrow.down.doc")
                    }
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

    private func export(json: Bool) {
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

    private func restore(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let file = try Backup.decode(try Data(contentsOf: url))
            let result = Backup.restore(file, in: context)
            WidgetCenter.shared.reloadAllTimelines()
            if result.isEmpty {
                show(String(localized: "Yedekteki her şey zaten telefonda. Eklenecek yeni kayıt yok."))
            } else {
                show(String(localized: "Geri yüklendi: \(result.habits) alışkanlık, \(result.logs) işaret, \(result.journal) günlük kaydı, \(result.focus) odak oturumu."))
            }
        } catch let error as BackupError {
            show(error.localizedDescription)
        } catch {
            show(String(localized: "Dosya okunamadı."))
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
