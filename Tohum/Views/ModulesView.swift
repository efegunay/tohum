import SwiftUI

/// Ek özellikleri açıp kapatma ekranı. Kapalı bir modülün düğmeleri uygulamada görünmez;
/// verisi silinmez, modül yeniden açılınca kaldığı yerden devam eder.
struct ModulesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(AppModule.allCases) { module in
                        Toggle(isOn: binding(for: module)) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: module.title)
                                    Text(verbatim: module.detail)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: module.symbol)
                            }
                        }
                        .accessibilityIdentifier("module-\(module.rawValue)")
                    }
                } footer: {
                    Text("Tohum sade başlar; istediğin özelliği buradan açarsın. Bir modülü kapatınca verilerin silinmez. AI günlüğü açtıktan sonra sağlayıcıyı Günlük ekranındaki AI ayarlarından seçersin. Siri komutları Kısayollar uygulamasında görünmeye devam eder, ama modül kapalıyken çalışmaz.")
                }
            }
            .navigationTitle("Modüller")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
        }
    }

    private func binding(for module: AppModule) -> Binding<Bool> {
        Binding {
            ModuleState.shared.isOn(module)
        } set: { on in
            AppModules.set(module, on)
        }
    }
}

#Preview {
    ModulesView()
}
