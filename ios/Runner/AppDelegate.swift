import AudioToolbox
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var ringtoneTimer: Timer?
  private var soundChannelRegistered = false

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
