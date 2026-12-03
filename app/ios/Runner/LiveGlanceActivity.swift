import ActivityKit
import Foundation
import UIKit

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

  /// Shows [json] (`GlanceSnapshot.toJson`), starting a view if none runs,
  /// and answers what it did for the diagnostics log.
  ///
  /// iOS starts a view only while the app is in front. When the app runs
  /// in the background (iOS can launch it there for new readings), a
  /// running view is only updated, never replaced, and none is started:
  /// ending the old one first would leave none at all. A replacement is
  /// started before the old view ends, for the same reason.
  @MainActor
  static func show(_ json: String) async throws -> String {
    guard #available(iOS 16.2, *) else { return "not on this iOS" }
    guard let glance = Glance.decode(Data(json.utf8)) else { throw LiveError.badSnapshot }
    let content = Self.content(glance)
    let running = Self.running()
    let inFront = UIApplication.shared.applicationState != .background
    let others = Self.describeOthers(except: running)
    if let current = running.first,
      !inFront || Date().timeIntervalSince(current.attributes.startedAt) < renewAfter
    {
      await current.update(content)
      for extra in running.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
      var did = "updated the view started at \(Self.clock(current.attributes.startedAt))"
      if running.count > 1 { did += ", ended \(running.count - 1) extra" }
      return did + others
    }
    guard inFront else { return "in the background with no view running, started none" + others }
    let fresh = try Activity.request(
      attributes: LiveGlanceAttributes(startedAt: Date()), content: content, pushType: nil)
    for old in running where old.id != fresh.id {
      await old.end(nil, dismissalPolicy: .immediate)
    }
    return (running.isEmpty ? "started" : "renewed (ended \(running.count))") + others
  }

  /// "; also listed: ended" for views iOS ended (8 h limit, or
  /// dismissed by the person) that are not [running].
  @available(iOS 16.2, *)
  private static func describeOthers(except running: [Activity<LiveGlanceAttributes>]) -> String {
    let ids = Set(running.map(\.id))
    let others = Activity<LiveGlanceAttributes>.activities.filter { !ids.contains($0.id) }
    guard !others.isEmpty else { return "" }
    let states = others.map { "\($0.activityState)" }.joined(separator: ", ")
    return "; also listed: \(states)"
  }

  private static func clock(_ date: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.string(from: date)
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
