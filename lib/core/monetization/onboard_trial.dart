import 'dart:async';

import '../events/event_bus.dart';
import 'cast_quota.dart';

/// 新使用者免費試用提示（0.15.0）：事件匯流排的旁觀者，決定「該不該跳出一次試用面板」。
/// - 只給新使用者：收到 [FirstCast]（這支手機第一次起卦）才開始；升級上來、以前起過卦的人永遠不會看到。
/// - 第一次起卦後看到解讀（[ReadingShown]），回到首頁時才顯示（不蓋在插頁或解讀頁上）。
/// - 一輩子只顯示一次（[claim] 時先存檔）；已看過付費牆（[PaywallShown]）或已是會員就不再顯示。
/// 存在 onboard_trial.json：只有幾個布林值，不含任何內容。
class OnboardTrial {
  OnboardTrial({required EventBus events, QuotaStorage? storage}) : _storage = storage ?? MemoryQuotaStorage() {
    _sub = events.on<AppEvent>().listen(_onEvent);
  }

  final QuotaStorage _storage;
  late final StreamSubscription<AppEvent> _sub;
  Future<void> _queue = Future.value();

  /// 純函式，可測試：狀態是否已到「該顯示」。
  static bool due(Map<String, Object?> state) =>
      state['armed'] == true && state['read'] == true && state['done'] != true;

  void _onEvent(AppEvent e) {
    final update = switch (e) {
      FirstCast _ => {'armed': true},
      ReadingShown _ => {'read': true},
      PaywallShown _ => {'done': true},
      _ => null,
    };
    if (update != null) unawaited(_serial(() => _apply(update)));
  }

  /// 讀寫一律排隊，避免事件與 [claim] 互相覆蓋。
  Future<T> _serial<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _apply(Map<String, Object?> update) async {
    final data = await _storage.read();
    if (data['done'] == true) return;
    // 解讀只在起過第一卦之後才算（升級的使用者沒有 FirstCast，就永遠不會到期）
    if (update.containsKey('read') && data['armed'] != true) return;
    await _storage.write({...data, ...update});
  }

  /// 現在該不該顯示（不改狀態）。
  Future<bool> pending() => _serial(() async => due(await _storage.read()));

  /// 準備顯示：還到期就先記下「已顯示」並回傳 true（之後永遠不再顯示）；同時呼叫兩次只有一次成功。
  Future<bool> claim() => _serial(() async {
        final data = await _storage.read();
        if (!due(data)) return false;
        await _storage.write({...data, 'done': true});
        return true;
      });

  /// 不再顯示（例：已是會員）。
  Future<void> skip() => _serial(() => _apply({'done': true}));

  /// 等目前排隊的紀錄寫完（測試用）。
  Future<void> flush() => _queue;

  void dispose() => _sub.cancel();
}
