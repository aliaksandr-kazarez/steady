import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SteadyStorage") {
      registerStorageChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SteadyGlance") {
      registerGlanceChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SteadyApp") {
      registerAppChannel(messenger: registrar.messenger())
    }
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
