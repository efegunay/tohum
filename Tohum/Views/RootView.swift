import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @State private var showingIntro = false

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
        .task {
            guard IntroView.shouldShow else { return }
            // Tanıtım yeni başlayanlar içindir: güncellemeyle gelen, verisi olan kullanıcıya gösterilmez.
            let habitCount = (try? context.fetchCount(FetchDescriptor<Habit>())) ?? 0
            if habitCount == 0 || IntroView.isForced {
                showingIntro = true
            } else {
                UserDefaults.standard.set(true, forKey: IntroView.defaultsKey)
            }
        }
        .fullScreenCover(isPresented: $showingIntro) {
            IntroView {
                UserDefaults.standard.set(true, forKey: IntroView.defaultsKey)
                showingIntro = false
            }
        }
    }
}
