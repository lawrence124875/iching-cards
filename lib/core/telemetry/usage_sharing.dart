import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 「分享匿名使用統計與當機報告」開關（REFERENCE §18.4）。關掉後 Analytics 與 Crashlytics 都停止蒐集。
///
/// 預設值依地區（Lawrence 2026-12-30）：
/// - 歐洲經濟區、英國、瑞士：預設關，使用者在設定打開後才開始蒐集。
/// - 其他地區：預設開，使用者可隨時關掉。
/// 地區由 Google UMP 判斷（[applyRegion]，不顯示任何表單）；廣告同意表單只問廣告，按「同意」不算同意統計。
/// 使用者自己切換過就一律照他的選擇，地區不再影響。確認地區前沿用上次查到的地區；從沒查到過＝關。
/// AndroidManifest 也把兩者預設成關（scripts/patch_android.sh），Dart 設定前不會先送出資料。
///
/// 實際開關 Firebase 由 [apply] 處理（main.dart 傳入 FirebaseTelemetry.setSharing），本類別不碰 Firebase。
class UsageSharing {
  UsageSharing({required UsageSharingState initial, required UsageSharingStore store, this.apply})
      : _state = initial,
        _store = store,
        enabled = ValueNotifier(initial.effective);

  final ValueNotifier<bool> enabled;
  UsageSharingState _state;
  final UsageSharingStore _store;
  final Future<void> Function(bool enabled)? apply;

  /// 使用者在設定切換。
  Future<void> set(bool value) async {
    _state = UsageSharingState(choice: value, regionDefault: _state.regionDefault);
    await _store.save(_state);
    if (enabled.value == value) return;
    enabled.value = value;
    await apply?.call(value);
  }

  /// 啟動後查地區：[needsConsent] 回傳 true＝需要先同意的地區、false＝不需要、null＝查不到（例如離線，維持現狀）。
  Future<void> applyRegion(Future<bool?> Function() needsConsent) async {
    bool? needs;
    try {
      needs = await needsConsent();
    } catch (e) {
      debugPrint('統計地區檢查略過：$e');
    }
    if (needs == null) return;
    // 查完才讀選擇，避免蓋掉使用者查詢期間剛切換的設定
    _state = UsageSharingState(choice: _state.choice, regionDefault: !needs);
    await _store.save(_state);
    final on = _state.effective;
    if (enabled.value == on) return;
    enabled.value = on;
    await apply?.call(on);
  }
}

@immutable
class UsageSharingState {
  const UsageSharingState({this.choice, this.regionDefault});

  /// 使用者自己切換過的值；null＝沒選過。
  final bool? choice;

  /// 上次查到的地區預設（true＝不需要先同意的地區）；null＝還沒查到過。
  final bool? regionDefault;

  bool get effective => choice ?? regionDefault ?? false;
}

abstract class UsageSharingStore {
  Future<UsageSharingState> load();
  Future<void> save(UsageSharingState state);
}

class MemoryUsageSharingStore implements UsageSharingStore {
  MemoryUsageSharingStore([this.value = const UsageSharingState()]);

  UsageSharingState value;

  @override
  Future<UsageSharingState> load() async => value;

  @override
  Future<void> save(UsageSharingState state) async => value = state;
}

/// 存在 App 文件資料夾的 `usage_sharing.json`：`enabled`＝使用者的選擇（0.16.0 以前只在使用者切換時寫入，
/// 所以舊檔案的值一定是使用者自己選的）、`region_default`＝上次查到的地區預設。
class FileUsageSharingStore implements UsageSharingStore {
  Future<File> _file() async => File('${(await getApplicationDocumentsDirectory()).path}/usage_sharing.json');

  @override
  Future<UsageSharingState> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return const UsageSharingState();
      final m = jsonDecode(await f.readAsString()) as Map;
      final choice = m['enabled'];
      final region = m['region_default'];
      return UsageSharingState(
        choice: choice is bool ? choice : null,
        regionDefault: region is bool ? region : null,
      );
    } catch (_) {
      return const UsageSharingState();
    }
  }

  @override
  Future<void> save(UsageSharingState state) async {
    try {
      await (await _file()).writeAsString(jsonEncode({
        if (state.choice != null) 'enabled': state.choice,
        if (state.regionDefault != null) 'region_default': state.regionDefault,
      }));
    } catch (_) {
      // 寫不進去：本次仍生效，下次啟動回到預設
    }
  }
}
