import AudioToolbox
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var ringtoneTimer: Timer?
  private var soundChannelRegistered = false
  private var appChannelRegistered = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if !soundChannelRegistered {
      soundChannelRegistered = true
      let channel = FlutterMethodChannel(
        name: "com.crushcall.partner/sound",
        binaryMessenger: engineBridge.applicationRegistrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "startRingtone":
          self?.startRingtone()
          result(nil)
        case "stopRingtone":
          self?.stopRingtone()
          result(nil)
        case "playNotificationTone":
          AudioServicesPlaySystemSound(1007)
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    if !appChannelRegistered {
      appChannelRegistered = true
      let appChannel = FlutterMethodChannel(
        name: "com.crushcall.partner/app",
        binaryMessenger: engineBridge.applicationRegistrar.messenger()
      )
      appChannel.setMethodCallHandler { call, result in
        switch call.method {
        case "getAppVersion":
          let info = Bundle.main.infoDictionary
          let versionName = info?["CFBundleShortVersionString"] as? String ?? ""
          let buildString = info?["CFBundleVersion"] as? String ?? "0"
          result([
            "versionName": versionName,
            "buildNumber": Int(buildString) ?? 0,
          ])
        case "openUrl":
          let rawUrl = (call.arguments as? [String: Any])?["url"] as? String ?? ""
          let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            result(false)
            return
          }
          DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:]) { ok in
              result(ok)
            }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  private func startRingtone() {
    stopRingtone()
    AudioServicesPlaySystemSound(1005)
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    ringtoneTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
      AudioServicesPlaySystemSound(1005)
      AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
  }

  private func stopRingtone() {
    ringtoneTimer?.invalidate()
    ringtoneTimer = nil
  }
}
