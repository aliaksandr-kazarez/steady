import Flutter
import HealthKit
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private lazy var healthWake = HealthWake { [weak self] messenger in
    self?.registerChannels(messenger: messenger)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // HealthKit's background delivery needs its observer set up at every
    // launch, including the ones it starts in the background.
    healthWake.start()
    return launched
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SteadyChannels") {
      registerChannels(messenger: registrar.messenger())
      healthWake.mainChannel = FlutterMethodChannel(
        name: HealthWake.channelName, binaryMessenger: registrar.messenger())
    }
  }

  /// The app's own channels, on the app's engine and on the short-lived
  /// background one.
  private func registerChannels(messenger: FlutterBinaryMessenger) {
    registerStorageChannel(messenger: messenger)
    registerGlanceChannel(messenger: messenger)
    registerAppChannel(messenger: messenger)
  }

  /// `steady/app` channel: `version()` answers the installed bundle's
  /// version and build number, which the release pipeline sets
  /// (app_version.dart).
  private func registerAppChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "steady/app", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "version" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let info = Bundle.main.infoDictionary ?? [:]
      result([
        "version": info["CFBundleShortVersionString"] as? String ?? "",
        "build": info["CFBundleVersion"] as? String ?? "",
      ])
    }
  }

  /// `steady/glance` channel: `publish(json)` keeps the widgets' snapshot
  /// (`GlanceSnapshot.toJson` in steady_core) in the keychain group shared
  /// with the SteadyWidgets extension (SharedGlanceStore.swift), then asks
  /// WidgetKit to redraw them.
  private func registerGlanceChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "steady/glance", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "publish", let json = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        try SharedGlanceStore.write(json)
        WidgetCenter.shared.reloadTimelines(ofKind: "SteadyGlucose")
        result(nil)
      } catch {
        result(FlutterError(code: "glance_store", message: "\(error)", details: nil))
      }
    }
  }

  /// `steady/storage` channel: `excludeFromBackup(path)` sets
  /// NSURLIsExcludedFromBackupKey on the glucose database directory.
  private func registerStorageChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "steady/storage", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "excludeFromBackup", let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      var url = URL(fileURLWithPath: path, isDirectory: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      do {
        try url.setResourceValues(values)
        result(nil)
      } catch {
        result(FlutterError(code: "exclude_failed", message: error.localizedDescription, details: nil))
      }
    }
  }
}

/// Keeps the widgets fresh while Steady is closed. HealthKit wakes the app
/// when new glucose is saved to Apple Health (background delivery); the
/// app then syncs once and writes a new snapshot for the widgets
/// (`WidgetRefresh` in steady_features, through `steady/background`).
///
/// If the app's own engine is running (open, or suspended in the
/// background), it is asked to refresh. If HealthKit launched the app in
/// the background, a short-lived engine with no screen runs the Dart entry
/// point `backgroundRefresh` (main.dart) and is torn down when it says
/// it is done, or after [timeLimit].
final class HealthWake {
  static let channelName = "steady/background"
  static let timeLimit: TimeInterval = 25

  /// The app engine's `steady/background` channel, once it exists.
  var mainChannel: FlutterMethodChannel?

  private let registerChannels: (FlutterBinaryMessenger) -> Void
  private let store = HKHealthStore()
  private var query: HKObserverQuery?
  private var headless: FlutterEngine?
  private var waiting: [() -> Void] = []

  init(registerChannels: @escaping (FlutterBinaryMessenger) -> Void) {
    self.registerChannels = registerChannels
  }

  func start() {
    guard query == nil, HKHealthStore.isHealthDataAvailable(),
      let glucose = HKObjectType.quantityType(forIdentifier: .bloodGlucose)
    else { return }
    let observer = HKObserverQuery(sampleType: glucose, predicate: nil) {
      [weak self] _, completion, error in
      guard error == nil, let self else {
        completion()
        return
      }
      DispatchQueue.main.async { self.refresh(completion) }
    }
    query = observer
    store.execute(observer)
    store.enableBackgroundDelivery(for: glucose, frequency: .immediate) { ok, error in
      if !ok { NSLog("Steady: no background delivery: \(String(describing: error))") }
    }
  }

  /// Refreshes the widgets, then calls [completion] once, at the latest
  /// after [timeLimit] (HealthKit gives a woken app about 30 seconds).
  private func refresh(_ completion: @escaping () -> Void) {
    var called = false
    let finish = {
      if called { return }
      called = true
      completion()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.timeLimit, execute: finish)
    if let channel = mainChannel {
      // While the app's own Dart code is still starting the call is not
      // answered yet; its start-up sync writes a snapshot anyway.
      channel.invokeMethod("refresh", arguments: nil) { _ in finish() }
    } else if UIApplication.shared.applicationState == .background {
      runHeadless(finish)
    } else {
      // Launching into the foreground: the app engine syncs as it starts.
      finish()
    }
  }

  private func runHeadless(_ finish: @escaping () -> Void) {
    waiting.append(finish)
    if headless != nil { return }
    let engine = FlutterEngine(name: "steady-background", project: nil, allowHeadlessExecution: true)
    guard engine.run(withEntrypoint: "backgroundRefresh") else {
      endHeadless()
      return
    }
    GeneratedPluginRegistrant.register(with: engine)
    registerChannels(engine.binaryMessenger)
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      result(nil)
      if call.method == "done" { self?.endHeadless() }
    }
    headless = engine
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.timeLimit) { [weak self] in
      self?.endHeadless()
    }
  }

  private func endHeadless() {
    headless?.destroyContext()
    headless = nil
    let done = waiting
    waiting = []
    done.forEach { $0() }
  }
}
