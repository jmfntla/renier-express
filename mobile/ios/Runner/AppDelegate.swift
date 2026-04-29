import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let mapsApiKey = loadGoogleMapsApiKey() {
      GMSServices.provideAPIKey(mapsApiKey)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  private func loadGoogleMapsApiKey() -> String? {
    let envPath = Bundle.main.bundlePath + "/Frameworks/App.framework/flutter_assets/.env"
    guard let contents = try? String(contentsOfFile: envPath, encoding: .utf8) else {
      return nil
    }

    for rawLine in contents.components(separatedBy: .newlines) {
      let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
      if line.isEmpty || line.hasPrefix("#") || !line.hasPrefix("GOOGLE_MAPS_API_KEY=") {
        continue
      }

      let value = line
        .replacingOccurrences(of: "GOOGLE_MAPS_API_KEY=", with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      let normalized = value.lowercased()
      if !value.isEmpty && normalized != "maps-key" && !normalized.contains("placeholder") {
        return value
      }
    }

    return nil
  }
}
