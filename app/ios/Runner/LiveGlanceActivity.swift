import ActivityKit
import Foundation

/// Starts, updates and ends the live glucose view (a Live Activity drawn
/// by LiveGlanceWidget.swift in the widget extension). Its content is the
/// widgets' snapshot, so every `publish` on `steady/glance` updates it,
/// also during background wake-ups; Dart only asks to show it while the
/// app is in front (`LiveActivityKeeper` in steady_features).
enum LiveGlanceActivity {
  /// A running view older than this is replaced by a fresh one when the
  /// app asks to show it, so iOS's eight-hour limit restarts each time
  /// Steady is opened.
  static let renewAfter: TimeInterval = 60 * 60

  /// "available", "turnedOff" or "unsupported".
  static func support() -> String {
    guard #available(iOS 16.2, *) else { return "unsupported" }
    return ActivityAuthorizationInfo().areActivitiesEnabled ? "available" : "turnedOff"
  }

  /// Shows [json] (`GlanceSnapshot.toJson`), starting a view if none runs.
  static func show(_ json: String) async throws {
    guard #available(iOS 16.2, *) else { return }
    guard let glance = Glance.decode(Data(json.utf8)) else { throw LiveError.badSnapshot }
    let content = Self.content(glance)
    let running = Self.running()
    if let current = running.first,
      Date().timeIntervalSince(current.attributes.startedAt) < renewAfter
    {
      await current.update(content)
      for extra in running.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
      return
    }
    for old in running { await old.end(nil, dismissalPolicy: .immediate) }
    _ = try Activity.request(
      attributes: LiveGlanceAttributes(startedAt: Date()), content: content, pushType: nil)
  }

  /// Updates a running view with [json]; starts nothing.
  static func update(_ json: String) async {
    guard #available(iOS 16.2, *) else { return }
    let running = Self.running()
    guard !running.isEmpty, let glance = Glance.decode(Data(json.utf8)) else { return }
    let content = Self.content(glance)
    for activity in running { await activity.update(content) }
  }

  static func end() async {
    guard #available(iOS 16.2, *) else { return }
    for activity in Activity<LiveGlanceAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }

  @available(iOS 16.2, *)
  private static func running() -> [Activity<LiveGlanceAttributes>] {
    Activity<LiveGlanceAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
  }

  @available(iOS 16.2, *)
  private static func content(_ glance: Glance) -> ActivityContent<LiveGlanceState> {
    let state = LiveGlanceState(glance: glance)
    return ActivityContent(state: state, staleDate: state.staleAt)
  }

  enum LiveError: Error, CustomStringConvertible {
    case badSnapshot
    var description: String { "the snapshot does not decode" }
  }
}
