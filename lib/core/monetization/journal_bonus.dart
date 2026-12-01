import 'cast_quota.dart';

/// 免費版卦記看廣告多存的名額（2026-12-01 Lawrence 定案：上限 10 則，滿了可看廣告多存 1 則，每天最多 [FreeLimits.journalRewardedPerDay] 次）。
/// 換到的名額永久累加（存下的那則不會因隔天而失去名額）；只存在本機 `journal_bonus.json`，不進備份，重裝歸零。
class JournalBonus {
  JournalBonus({QuotaStorage? storage, DateTime Function()? clock})
      : _storage = storage ?? MemoryQuotaStorage(),
        _clock = clock ?? DateTime.now;

  final QuotaStorage _storage;
  final DateTime Function() _clock;

  String _day = '';
  int _today = 0; // 今天看廣告換到的次數
  int _total = 0; // 累計多出的名額
  bool _loaded = false;

  String _date() {
    final n = _clock();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  Future<void> _ensure() async {
    if (!_loaded) {
      final m = await _storage.read();
      _day = m['day'] as String? ?? '';
      _today = (m['today'] as num?)?.toInt() ?? 0;
      _total = (m['total'] as num?)?.toInt() ?? 0;
      _loaded = true;
    }
    final d = _date();
    if (_day != d) {
      _day = d;
      _today = 0;
    }
  }

  /// 累計多出的名額（加在 journalMax 上）。
  Future<int> extra() async {
    await _ensure();
    return _total;
  }

  /// 今天還能不能看廣告換名額。
  Future<bool> canEarn(int perDay) async {
    await _ensure();
    return _today < perDay;
  }

  /// 看完廣告（或廣告載入失敗，比照起卦照樣給）：多 1 個名額。
  Future<void> grant() async {
    await _ensure();
    _today++;
    _total++;
    await _storage.write({'day': _day, 'today': _today, 'total': _total});
  }
}
