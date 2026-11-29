import SwiftUI
import WidgetKit

@main
struct RepTimerWidgetBundle: WidgetBundle {
    var body: some Widget {
        RepTimerLiveActivity()
        DailyCaloriesWidget()
        CalorieHistoryWidget()
    }
}
