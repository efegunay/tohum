import SwiftUI

/// Sağlık ayarları: Tohum'un Sağlık'a ne yazacağı ve hedef bildirimi.
struct HealthSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(HealthWriter.focusKey) private var writesFocus = false
    @AppStorage(HealthWriter.moodKey) private var writesMood = false
    @AppStorage(QuickLog.healthKey) private var writesIntake = false
    @AppStorage(HealthGoalNotifier.defaultsKey) private var goalNotifications = false
    @AppStorage(HealthInsights.defaultsKey) private var insights = false
    @State private var showingDenied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if ModuleState.shared.isOn(.focus) {
                        Toggle("Odak sürelerini Sağlık'a yaz", isOn: $writesFocus)
                            .accessibilityIdentifier("healthWriteFocus")
                    }
                    Toggle("Ruh halini Sağlık'a yaz", isOn: $writesMood)
                        .accessibilityIdentifier("healthWriteMood")
                    Toggle("Su ve kafeini Sağlık'a yaz", isOn: $writesIntake)
                        .accessibilityIdentifier("healthWriteIntake")
                } header: {
                    Text("Sağlık'a yaz")
                } footer: {
                    Text("Açarsan Tohum, biten odak oturumlarını farkındalık dakikası olarak, günlükte seçtiğin ruh halini Ruh Hali kaydı olarak, hızlı eklediğin su ve kafeini de beslenme kaydı olarak Sağlık uygulamasına yazar. Başka hiçbir şey yazmaz, yalnızca kendi yazdığı kayıtları değiştirir ve verilerin telefonundan dışarı gönderilmez.")
                }
                Section {
                    Toggle("Sağlık içgörüleri", isOn: $insights)
                        .accessibilityIdentifier("healthInsights")
                } footer: {
                    Text("Açarsan İstatistik ekranında uyku, adım ve egzersiz verilerinle alışkanlıkların arasındaki ilişkiyi görürsün. Hesap telefonunda yapılır; bu veriler AI'a ya da başka bir yere gönderilmez.")
                }
                Section {
                    Toggle("Hedefe ulaşınca bildir", isOn: $goalNotifications)
                } footer: {
                    Text("Sağlık verisine bağlı bir alışkanlığın hedefi uygulama kapalıyken dolduğunda bildirim alırsın.")
                }
            }
            .navigationTitle("Sağlık")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .onChange(of: writesFocus) { _, on in
                guard on else { return }
                Task {
                    if !(await HealthWriter.requestFocusAccess()), HealthWriter.isAvailable {
                        writesFocus = false
                        showingDenied = true
                    }
                }
            }
            .onChange(of: writesMood) { _, on in
                guard on else { return }
                Task {
                    if !(await HealthWriter.requestMoodAccess()), HealthWriter.isAvailable {
                        writesMood = false
                        showingDenied = true
                    }
                }
            }
            .onChange(of: writesIntake) { _, on in
                guard on else { return }
                Task {
                    if !(await HealthWriter.requestIntakeAccess()), HealthWriter.isAvailable {
                        writesIntake = false
                        showingDenied = true
                    }
                }
            }
            .onChange(of: insights) { _, on in
                guard on else { return }
                Task { _ = await HealthSync.reader.requestAccess(to: HealthInsights.metrics) }
            }
            .onChange(of: goalNotifications) { _, on in
                guard on else { return }
                Task {
                    if !(await ReminderScheduler.requestAuthorization()) { goalNotifications = false }
                }
            }
            .alert("Sağlık izni kapalı", isPresented: $showingDenied) {
                Button("Tamam") {}
            } message: {
                Text("Yazma izni verilmedi. Sağlık uygulamasında Paylaşım bölümünden Tohum için izinleri açabilirsin.")
            }
        }
    }
}

#Preview {
    HealthSettingsView()
}
