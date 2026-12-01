import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Bugün", systemImage: "checkmark.circle") {
                TodayView()
            }
            Tab("İstatistik", systemImage: "chart.bar") {
                StatsView()
            }
        }
    }
}
