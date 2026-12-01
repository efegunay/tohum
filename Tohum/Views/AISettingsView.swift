import SwiftUI

/// AI yorumunu kimin yazacağını ve (gerekiyorsa) API anahtarını ayarlama ekranı.
struct AISettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AISettings.providerKey) private var providerRaw = AIProviderKind.off.rawValue
    @AppStorage(AISettings.anthropicModelKey) private var anthropicModel = ""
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
                case .anthropic:
                    Section {
                        SecureField("API anahtarı", text: $keyDraft)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("apiKeyField")
                        if hasSavedKey {
                            Label("Anahtar bu cihazda kayıtlı.", systemImage: "key.fill")
                                .foregroundStyle(.green)
                            Button("Anahtarı sil", role: .destructive) {
                                keychain.delete(account: AIProviderKind.anthropic.rawValue)
                                hasSavedKey = false
                                keyDraft = ""
                            }
                        }
                        Button("Anahtarı kaydet") {
                            hasSavedKey = keychain.save(keyDraft, account: AIProviderKind.anthropic.rawValue)
                            keyDraft = ""
                        }
                        .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    } header: {
                        Text("Anthropic API anahtarı")
                    } footer: {
                        Text("Anahtarın yalnızca bu telefonun Anahtar Zinciri'nde saklanır. Yorum istediğinde yazın, ruh halin ve bugünkü alışkanlıklarının adları telefonundan doğrudan Anthropic'e gönderilir; arada bizim bir sunucumuz yoktur. Kullanım ücreti kendi Anthropic hesabına yansır.")
                    }
                    Section {
                        TextField(AISettings.defaultAnthropicModel, text: $anthropicModel)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Model")
                    } footer: {
                        Text("Boş bırakırsan \(AISettings.defaultAnthropicModel) kullanılır.")
                    }
                }
            }
            .navigationTitle("AI ayarları")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .onAppear {
                hasSavedKey = keychain.read(account: AIProviderKind.anthropic.rawValue) != nil
            }
        }
    }
}

#Preview {
    AISettingsView()
}
