import SwiftUI

struct RootView: View {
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
    }
}
