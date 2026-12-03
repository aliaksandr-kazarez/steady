import ActivityKit
import SwiftUI
import WidgetKit

/// The live glucose view on the Lock Screen and in the Dynamic Island.
/// The app starts it from Settings and updates it with every widget
/// snapshot (LiveGlanceActivity.swift); the age counts up and the view
/// greys out once stale without the app running.
@available(iOSApplicationExtension 16.2, *)
struct LiveGlanceWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LiveGlanceAttributes.self) { context in
      LiveLockScreen(state: context.state, stale: context.isStale)
    } dynamicIsland: { context in
      let state = context.state
      let stale = context.isStale
      return DynamicIsland {
        DynamicIslandExpandedRegion(.bottom) {
          VStack(spacing: 8) {
            LiveExpandedTop(state: state, stale: stale)
            LiveExpandedCurve(state: state, stale: stale)
          }
          .padding(.horizontal, 4)
        }
      } compactLeading: {
        LiveCompactValue(state: state, stale: stale)
      } compactTrailing: {
        LiveCompactTrend(state: state, stale: stale)
      } minimal: {
        LiveCompactValue(state: state, stale: stale)
      }
      .keylineTint(SteadyPalette(.dark).forBand(stale ? nil : state.bandValue))
    }
  }
}

/// The banner on the Lock Screen, in the system's light or dark look.
@available(iOSApplicationExtension 16.2, *)
private struct LiveLockScreen: View {
  let state: LiveGlanceState
  let stale: Bool
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let palette = SteadyPalette(scheme)
    LiveLockView(state: state, stale: stale, palette: palette)
      .activityBackgroundTint(palette.background.opacity(0.72))
      .activitySystemActionForegroundColor(palette.labelPrimary)
  }
}
