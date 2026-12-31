import Flutter
import Foundation
import WidgetKit

/// 今日一卦桌面小工具（iOS 17+）：Dart（lib/features/daily/home_widget_sync.dart）經 qiangua/widget 頻道
/// 把今天的卦寫進 App Group，小工具（QianguaWidget）讀取。與 Android 用同一個頻道與鍵名。
enum QianWidgetChannel {
  static let keys = ["day", "lines", "name", "tip", "title", "prompt"]

  static func register(_ registrar: FlutterPluginRegistrar?) {
    guard let registrar = registrar else { return }
    let ch = FlutterMethodChannel(name: "qiangua/widget", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      switch call.method {
      case "update":
        let args = call.arguments as? [String: Any] ?? [:]
        let d = UserDefaults(suiteName: QianGroup.id)
        for k in keys { d?.set(args[k] as? String ?? "", forKey: "qg_w_" + k) }
        QianShared.publish()  // 側載沒給 App Group 時改經鑰匙圈交給小工具
        if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
        result(true)
      case "takeLaunch":
        result(nil)  // iOS 點小工具只打開 App（首頁「今日」分頁就有今日一卦）
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
