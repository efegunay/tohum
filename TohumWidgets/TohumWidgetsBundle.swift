import WidgetKit
import SwiftUI

@main
struct TohumWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        SingleHabitWidget()
        WeekWidget()
        FocusLiveActivity()
        HabitControl()
    }
}
