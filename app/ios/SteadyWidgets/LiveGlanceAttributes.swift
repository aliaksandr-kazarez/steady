import ActivityKit
import Foundation

/// The live glucose view's Live Activity, shared by the app (which starts,
/// updates and ends it: LiveGlanceActivity.swift) and the widget
/// extension (which draws it: LiveGlanceWidget.swift).
struct LiveGlanceAttributes: ActivityAttributes {
  typealias ContentState = LiveGlanceState

  /// When this activity was started; the app starts a fresh one when it
  /// comes to the front an hour or more later, so the system's eight-hour
  /// limit rarely ends it.
  var startedAt: Date
}
