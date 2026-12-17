import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var launchActionChannel: FlutterMethodChannel?
  private var pendingLaunchAction: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeAppDataFromSystemBackup()
    if let shortcutItem = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
      _ = handleShortcutItem(shortcutItem)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "com.glow.app/launch_action",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "getInitialAction" {
        let action = self?.pendingLaunchAction
        self?.pendingLaunchAction = nil
        result(action)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    launchActionChannel = channel
  }

  override func application(
    _ application: UIApplication,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    completionHandler(handleShortcutItem(shortcutItem))
  }

  @discardableResult
  func handleShortcutItem(_ shortcutItem: UIApplicationShortcutItem) -> Bool {
    let action: String?
    switch shortcutItem.type {
    case "com.glow.app.snap_meal":
      action = "snap_meal"
    case "com.glow.app.quick_record":
      action = "quick_record"
    default:
      action = nil
    }
    guard let mapped = action else { return false }
    if let channel = launchActionChannel {
      channel.invokeMethod("onAction", arguments: mapped)
    } else {
      pendingLaunchAction = mapped
    }
    return true
  }

  /// 把 App 的 Documents 目录排除在 iCloud / iTunes 备份之外。
  ///
  /// 为什么：Glow 的产品承诺是「所有数据留在本机、不上传任何服务器」。
  /// iOS 默认会把 Documents 整体纳入 iCloud 备份（数据库与照片都在这），
  /// 等于把数据交给云端，和承诺字面冲突。
  ///
  /// 数据库（sqflite 的 glow_health.db）和照片（app_flutter/images/）
  /// 都落在 Documents 下，所以这里排除 Documents 一个目录就覆盖了全部。
  ///
  /// 代价与 App 内的补偿：换机或丢机时记录不会自动跟着走，
  /// 用户需要自己导出 ZIP 备份（设置 → 导出数据）；
  /// 设置页的「从旧手机导入」把这一点写在了界面上。
  ///
  /// 幂等：属标已经设置时重复设置没有副作用。失败只打日志，
  /// 不能因为备份属标写不进去就拦着 App 启动。
  private func excludeAppDataFromSystemBackup() {
    guard let documents = FileManager.default.urls(
      for: .documentDirectory,
      in: .userDomainMask
    ).first else {
      return
    }
    var url = documents
    do {
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try url.setResourceValues(values)
    } catch {
      NSLog("Glow: failed to exclude Documents from backup: \(error)")
    }
  }
}
