import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // アプリを開いている間も、ペースの外れや区間の切り替えの通知を表示するため（flutter_local_notifications の要件）
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // iOS 27 SDK でビルドしたアプリは UIScene ライフサイクルを採用しないと起動時に UIKit に止められる。
  // UIScene 採用後は Flutter エンジンの生成がシーン作成時まで遅れるため、プラグインはここで登録する。
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
