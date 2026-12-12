import Flutter
import UIKit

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NeinGagAppIcon") {
      AppIconChannel.register(messenger: registrar.messenger())
    }
  }
}

/// Lets the Settings page switch the home-screen icon.
///
/// "auto" is the primary AppIcon set, which has light (red), dark (midnight)
/// and tinted appearances, so iOS 18+ follows the system appearance. The
/// others are alternate icon sets listed in the Runner target's
/// ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES build setting.
enum AppIconChannel {
  private static let alternates: [String: String] = [
    "red": "AppIcon-Red",
    "midnight": "AppIcon-Midnight",
    "cream": "AppIcon-Cream",
    "black": "AppIcon-Black",
  ]

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "neingag/app_icon", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let app = UIApplication.shared
      switch call.method {
      case "isSupported":
        result(app.supportsAlternateIcons)
      case "get":
        let name = app.alternateIconName
        result(alternates.first(where: { $0.value == name })?.key ?? "auto")
      case "set":
        let icon = (call.arguments as? [String: Any])?["icon"] as? String ?? "auto"
        guard icon == "auto" || alternates[icon] != nil else {
          result(FlutterError(code: "bad_icon", message: "Unknown app icon: \(icon)", details: nil))
          return
        }
        let name = icon == "auto" ? nil : alternates[icon]
        if app.alternateIconName == name {
          result(true)
          return
        }
        app.setAlternateIconName(name) { error in
          if let error = error {
            result(FlutterError(code: "set_failed", message: error.localizedDescription, details: nil))
          } else {
            result(true)
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
