import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @State private var showingIntro = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Bugün", systemImage: "checkmark.circle") {
                TodayView()
            }
            Tab("Günlük", systemImage: "book") {
                JournalView()
            }
            Tab("İstatistik", systemImage: "chart.bar") {
                StatsView()
            }
        }
        // iPad'de sekmeler kenar çubuğuna dönüşebilir; iPhone'da alttaki sekme çubuğu aynen kalır.
        .tabViewStyle(.sidebarAdaptable)
        .task {
            AutoBackup.runIfDue(in: context)
            guard IntroView.shouldShow else { return }
            // Tanıtım yeni başlayanlar içindir: güncellemeyle gelen, verisi olan kullanıcıya gösterilmez.
            let habitCount = (try? context.fetchCount(FetchDescriptor<Habit>())) ?? 0
            if habitCount == 0 || IntroView.isForced {
                showingIntro = true
            } else {
                UserDefaults.standard.set(true, forKey: IntroView.defaultsKey)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // Arka plana geçince günlük yeniden kilitlenir; öne gelince haftalık yedeğin vakti geldiyse alınır.
            if phase == .background { JournalLock.shared.lock() }
            if phase == .active { AutoBackup.runIfDue(in: context) }
            // Uygulamaya girerken ve çıkarken akşam özeti güncel duruma göre yeniden kurulur.
            Task { await EveningNudge.refresh(habits: HabitActions.activeHabits(in: context)) }
        }
        .fullScreenCover(isPresented: $showingIntro) {
            IntroView {
                UserDefaults.standard.set(true, forKey: IntroView.defaultsKey)
                showingIntro = false
            }
        }
    }
}
