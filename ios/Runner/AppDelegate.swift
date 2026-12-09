import Flutter
import UIKit
import AppTrackingTransparency

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var trackingChannel: FlutterMethodChannel?
  private var pendingTrackingResult: FlutterResult?
  private var trackingObserver: NSObjectProtocol?

  private func trackingStatus() -> String {
    switch ATTrackingManager.trackingAuthorizationStatus {
    case .authorized: return "authorized"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "unknown"
    }
  }

  private func requestTrackingWhenActive() {
    guard pendingTrackingResult != nil,
          UIApplication.shared.applicationState == .active else { return }
    if let observer = trackingObserver {
      NotificationCenter.default.removeObserver(observer)
      trackingObserver = nil
    }
    // UMP has already completed. Never present over another system dialog.
    if ATTrackingManager.trackingAuthorizationStatus != .notDetermined {
      let result = pendingTrackingResult
      pendingTrackingResult = nil
      result?(trackingStatus())
      return
    }
    ATTrackingManager.requestTrackingAuthorization { [weak self] _ in
      DispatchQueue.main.async {
        guard let self = self else { return }
        let result = self.pendingTrackingResult
        self.pendingTrackingResult = nil
        result?(self.trackingStatus())
      }
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "YerlestirTracking") else { return }
    let channel = FlutterMethodChannel(name: "yerlestir/tracking", binaryMessenger: registrar.messenger())
    trackingChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "status": result(self.trackingStatus())
      case "request":
        guard self.pendingTrackingResult == nil else {
          result(FlutterError(code: "ATT_BUSY", message: "ATT request pending", details: nil))
          return
        }
        self.pendingTrackingResult = result
        self.trackingObserver = NotificationCenter.default.addObserver(
          forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.requestTrackingWhenActive() }
        self.requestTrackingWhenActive()
      default: result(FlutterMethodNotImplemented)
      }
    }
  }
}
