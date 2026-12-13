import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var sensorShutdownBackgroundTask: UIBackgroundTaskIdentifier = .invalid
  private var lifecycleChannel: FlutterMethodChannel?

  private func beginSensorShutdownBackgroundTask() {
    guard sensorShutdownBackgroundTask == .invalid else {
      return
    }

    sensorShutdownBackgroundTask = UIApplication.shared.beginBackgroundTask(
      withName: "SensorShutdown"
    ) { [weak self] in
      self?.endSensorShutdownBackgroundTask()
    }
  }

  private func endSensorShutdownBackgroundTask() {
    guard sensorShutdownBackgroundTask != .invalid else {
      return
    }

    UIApplication.shared.endBackgroundTask(sensorShutdownBackgroundTask)
    sensorShutdownBackgroundTask = .invalid
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SystemBackButton") {
      registrar.register(
        SystemBackButtonFactory(messenger: messenger),
        withId: SystemBackButtonFactory.viewType
      )
    }
    let openFolderChannel = FlutterMethodChannel(name: "edu.teco.open_folder", binaryMessenger: messenger)
    let systemSettingsChannel = FlutterMethodChannel(name: "edu.kit.teco.openWearable/system_settings", binaryMessenger: messenger)
    lifecycleChannel = FlutterMethodChannel(name: "edu.kit.teco.openWearable/lifecycle", binaryMessenger: messenger)

    openFolderChannel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
      if call.method == "openFolder", let args = call.arguments as? [String: Any], let path = args["path"] as? String {
        guard let url = URL(string: path) else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "Invalid folder path", details: nil))
          return
        }
        if UIApplication.shared.canOpenURL(url) {
          UIApplication.shared.open(url, options: [:], completionHandler: nil)
          result(nil)
        } else {
          result(FlutterError(code: "UNAVAILABLE", message: "Cannot open folder \(path)", details: nil))
        }
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    systemSettingsChannel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
      if call.method == "openBluetoothSettings" {
        guard let settingsUrl = URL(string: UIApplication.openSettingsURLString) else {
          result(false)
          return
        }

        if UIApplication.shared.canOpenURL(settingsUrl) {
          UIApplication.shared.open(settingsUrl, options: [:]) { success in
            result(success)
          }
        } else {
          result(false)
        }
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    lifecycleChannel?.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      guard let self = self else {
        result(false)
        return
      }

      if call.method == "beginBackgroundExecution" {
        self.beginSensorShutdownBackgroundTask()
        result(true)
      } else if call.method == "endBackgroundExecution" {
        self.endSensorShutdownBackgroundTask()
        result(true)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Hosts the system-generated back item without giving UIKit ownership of Flutter routes.
private final class SystemBackButtonFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "open_wearable/system_back_button"
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewID: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    SystemBackButton(
      frame: frame,
      channel: FlutterMethodChannel(
        name: "\(Self.viewType)/\(viewID)",
        binaryMessenger: messenger
      )
    )
  }
}

/// Uses UINavigationBar's real back item so UIKit supplies the chevron and glass.
private final class SystemBackButton: NSObject, FlutterPlatformView, UINavigationBarDelegate {
  private let bar: UINavigationBar
  private let channel: FlutterMethodChannel

  init(frame: CGRect, channel: FlutterMethodChannel) {
    bar = UINavigationBar(frame: frame)
    self.channel = channel
    super.init()

    let previous = UINavigationItem()
    previous.backButtonDisplayMode = .minimal
    bar.setItems([previous, UINavigationItem()], animated: false)
    bar.delegate = self
  }

  func view() -> UIView { bar }

  func navigationBar(_ navigationBar: UINavigationBar, shouldPop item: UINavigationItem) -> Bool {
    channel.invokeMethod("back", arguments: nil)
    return false
  }
}
