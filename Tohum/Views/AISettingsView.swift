import SwiftUI

/// AI yorumunu kimin yazacağını ve (gerekiyorsa) API anahtarını ayarlama ekranı.
struct AISettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AISettings.providerKey) private var providerRaw = AIProviderKind.off.rawValue
    @State private var modelDraft = ""
    @State private var keyDraft = ""
    @State private var hasSavedKey = false

    private let keychain = KeychainStore()

    private var provider: AIProviderKind {
        AIProviderKind(rawValue: providerRaw) ?? .off
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Yorumu kim yazsın?", selection: $providerRaw) {
                        ForEach(AIProviderKind.allCases) { kind in
                            Text(verbatim: kind.title).tag(kind.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Yorumu kim yazsın?")
                } footer: {
                    Text("AI yorumu isteğe bağlıdır. Sen \"AI yorumu al\" düğmesine basmadıkça hiçbir yazı hiçbir yere gönderilmez.")
                }

                switch provider {
                case .off:
                    EmptyView()
                case .onDevice:
                    Section {
                        if let reason = OnDeviceCommenter.unavailableReason {
                            Label { Text(verbatim: reason) } icon: {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                            }
                        } else {
                            Label("Cihaz üstü model hazır.", systemImage: "checkmark.circle")
                                .foregroundStyle(.green)
                        }
                    } footer: {
                        Text("Yazın telefonundan çıkmaz. Anahtar ya da hesap gerekmez.")
                    }
                case .anthropic, .openAI, .google:
                    cloudSections(for: provider)
                }
            }
            .keyboardDismissable()
            .navigationTitle("AI ayarları")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .onAppear { reload() }
            .onChange(of: providerRaw) { _, _ in reload() }
        }
    }

    /// Seçili sağlayıcının kayıtlı anahtar durumunu ve model adını yükler.
    private func reload() {
        keyDraft = ""
        hasSavedKey = provider.sendsDataOffDevice && keychain.read(account: provider.rawValue) != nil
        modelDraft = UserDefaults.standard.string(forKey: provider.modelKey) ?? ""
    }

    @ViewBuilder
    private func cloudSections(for provider: AIProviderKind) -> some View {
        let company = provider.company ?? ""
        Section {
            if let url = provider.keyPageURL {
                // Anahtarı nereden alacağını aramak zorunda kalmasın: sağlayıcının anahtar sayfası açılır.
                Link(destination: url) {
                    Label("\(company) sitesinden anahtar al", systemImage: "arrow.up.right.square")
                }
                .accessibilityIdentifier("getKeyLink")
            }
            HStack {
                SecureField("API anahtarı", text: $keyDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("apiKeyField")
                // Kopyalanan anahtarı tek dokunuşla alır; pano yalnızca bu düğmeye basılınca okunur.
                PasteButton(payloadType: String.self) { strings in
                    keyDraft = strings.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
            }
            if hasSavedKey {
                Label("Anahtar bu cihazda kayıtlı.", systemImage: "key.fill")
                    .foregroundStyle(.green)
                Button("Anahtarı sil", role: .destructive) {
                    keychain.delete(account: provider.rawValue)
                    hasSavedKey = false
                    keyDraft = ""
                }
            }
            Button("Anahtarı kaydet") {
                hasSavedKey = keychain.save(keyDraft, account: provider.rawValue)
                keyDraft = ""
            }
            .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } header: {
            Text("\(company) API anahtarı")
        } footer: {
            Text("Anahtarın yalnızca bu telefonun Anahtar Zinciri'nde saklanır. Yalnızca bir düğmeye bastığında, telefonundan doğrudan \(company) sunucularına gönderilir: günlük yorumunda o günün yazısı, ruh halin ve bugünkü alışkanlıklarının adları; haftalık özette son yedi günün yazıları, ruh halleri ve alışkanlıkların kaç gün yapıldığı; alışkanlık önerisinde alışkanlıklarının adları. Sağlık verisine bağlı alışkanlıklar ve Sağlık verileri gönderilmez. Arada bizim bir sunucumuz yoktur. Kullanım ücreti kendi \(company) hesabına yansır.")
        }
        Section {
            TextField(provider.defaultModel, text: $modelDraft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: modelDraft) { _, value in
                    UserDefaults.standard.set(value, forKey: provider.modelKey)
                }
        } header: {
            Text("Model")
        } footer: {
            Text("Boş bırakırsan \(provider.defaultModel) kullanılır.")
        }
    }
}

#Preview {
    AISettingsView()
}
