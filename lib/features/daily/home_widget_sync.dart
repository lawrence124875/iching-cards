import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../app/services.dart';
import '../../core/daily/daily_hexagram.dart';
import '../../core/iching/hexagram_table.dart';
import '../../l10n/l10n.dart';

/// 今日一卦桌面小工具（Android 0.14.0：scripts/android_widget/QiWidget.kt；iOS 17+ 0.14.1：ios_extra/QianguaWidget）。
/// 把今天的卦（或「還沒翻」）與介面語言的文字交給小工具；小工具自己比對日期，隔天自動變回「翻開今天的卦」。
/// 今日提示＝當天那組解讀的「可以怎麼做」（與今日一卦頁同一組）。
class HomeWidgetSync {
  static const _channel = MethodChannel('qiangua/widget');

  /// 只有正式啟動（main.dart）才開；單元測試沒有原生端，不打通道。
  static bool enabled = false;

  static bool get _supported => enabled && !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// 更新小工具；任何錯誤都吞掉（小工具不能影響 App）。
  static Future<void> push(Services s) async {
    if (!_supported) return;
    try {
      final l = L10n.current;
      final now = DateTime.now();
      final hex = await s.dailyHexagram.today(now);
      var lines = '', name = '', tip = '';
      if (hex != null) {
        final info = HexagramTable.byNumber(hex);
        lines = info.lines.map((y) => y ? '1' : '0').join();
        name = l.hexFullName(info);
        final readings = (await s.content.hexagram(hex))?.readings ?? const [];
        if (readings.isNotEmpty) tip = readings[DailyHexagramStore.readingIndex(now, readings.length)].action;
      }
      String two(int n) => n.toString().padLeft(2, '0');
      await _channel.invokeMethod<bool>('update', {
        'day': '${now.year}-${two(now.month)}-${two(now.day)}',
        'lines': lines,
        'name': name,
        'tip': tip,
        'title': l.dailyTitle,
        'prompt': l.dailyFlip,
      });
    } catch (_) {}
  }

  /// 從小工具打開 App（冷啟動）：回傳要開的 payload（`daily`），沒有就 null。
  static Future<String?> takeLaunch() async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<String>('takeLaunch');
    } catch (_) {
      return null;
    }
  }

  /// App 執行中點小工具：原生端呼叫 `open`。
  static void listen(void Function(String payload) onOpen) {
    if (!_supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open' && call.arguments is String) onOpen(call.arguments as String);
      return null;
    });
  }
}
