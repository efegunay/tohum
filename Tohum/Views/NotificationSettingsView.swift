import SwiftUI
import SwiftData

/// Bildirim ayarları: akşam özeti ve bildirimdeki düğmelerin açıklaması.
struct NotificationSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(EveningNudge.enabledKey) private var eveningNudge = false
    @AppStorage(EveningNudge.minuteKey) private var eveningMinute = EveningNudge.defaultMinute
    @State private var denied = false

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(from: DateComponents(hour: eveningMinute / 60, minute: eveningMinute % 60)) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            eveningMinute = (parts.hour ?? 21) * 60 + (parts.minute ?? 0)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Akşam özeti", isOn: $eveningNudge)
                        .accessibilityIdentifier("eveningNudge")
                    if eveningNudge {
                        DatePicker("Saat", selection: time, displayedComponents: .hourAndMinute)
                            .accessibilityIdentifier("eveningNudgeTime")
                    }
                } footer: {
                    Text("Gün bitmeden kalan alışkanlıkları tek bildirimde hatırlatır ve bozulmak üzere olan seriyi söyler. Hepsini yaptıysan bildirim gelmez.")
                }

                Section {
                    Label("Tamamladım", systemImage: "checkmark.circle")
                    Label("Bugünü atla", systemImage: "forward.end")
                } header: {
                    Text("Bildirimden işaretle")
                } footer: {
                    Text("Alışkanlık hatırlatmasına basılı tutunca bu iki düğme çıkar; uygulamayı açmadan işaretleyebilirsin. Hatırlatma saatini alışkanlığın kendi ayarından seçersin.")
                }
            }
            .navigationTitle("Bildirimler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .onChange(of: eveningNudge) { _, isOn in
                Task {
                    if isOn, !(await ReminderScheduler.requestAuthorization()) {
                        eveningNudge = false
                        denied = true
                    }
                    await EveningNudge.refresh(habits: HabitActions.activeHabits(in: context))
                }
            }
            .onChange(of: eveningMinute) { _, _ in
                Task { await EveningNudge.refresh(habits: HabitActions.activeHabits(in: context)) }
            }
            .alert("Bildirim izni kapalı", isPresented: $denied) {
                Button("Tamam") {}
            } message: {
                Text("Akşam özeti için Ayarlar'dan Tohum'a bildirim izni verebilirsin.")
            }
        }
    }
}

#Preview {
    NotificationSettingsView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
