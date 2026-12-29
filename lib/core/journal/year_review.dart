import 'journal_entry.dart';

/// 年度卦記回顧的數字（純計算，方便測試；畫面在 features/journal/year_review_page.dart）。
/// 只算傳進來的卦記：免費版由呼叫端先過濾成看得到的（最近 FreeLimits.journalDays 天）。
class YearReview {
  YearReview._({
    required this.year,
    required this.total,
    required this.perMonth,
    required this.topHexagrams,
    required this.byCategory,
    required this.reviewed,
    required this.notes,
  });

  final int year;
  final int total;

  /// 1～12 月各幾則（索引 0＝1 月）。
  final List<int> perMonth;

  /// 本卦出現次數，多到少（同次數依較晚出現的在前），最多 5 個。命理卡片沒有卦，不算。
  final List<({int hexagram, int count})> topHexagrams;

  /// 各起卦方式（JournalEntry.category）幾則。
  final Map<String, int> byCategory;

  /// 寫過回顧的卦記數。
  final int reviewed;

  /// 這一年寫下的回顧，新到舊，最多 5 則；hexagram 為該卦記的本卦（命理卡片為 null）。
  final List<({DateTime at, String text, int? hexagram})> notes;

  /// 年度之卦：出現最多次的本卦。
  int? get yearHexagram => topHexagrams.isEmpty ? null : topHexagrams.first.hexagram;

  /// 起卦最多的月份（1～12）；沒有卦記為 null，同數取較早的月份。
  int? get busiestMonth {
    if (total == 0) return null;
    var best = 0;
    for (var i = 1; i < 12; i++) {
      if (perMonth[i] > perMonth[best]) best = i;
    }
    return best + 1;
  }

  /// 紀錄還少（畫面上提示「會隨著累積更完整」）。
  bool get sparse => total < 5;

  /// 有卦記的年份，新到舊。
  static List<int> years(Iterable<JournalEntry> entries) =>
      ({for (final e in entries) e.createdAt.year}.toList()..sort((a, b) => b.compareTo(a)));

  /// 預設顯示哪一年：1、2 月（農曆新年前後）且去年有卦記時看去年，否則今年。
  static int defaultYear(Iterable<JournalEntry> entries, DateTime now) {
    final ys = years(entries);
    if (now.month <= 2 && ys.contains(now.year - 1)) return now.year - 1;
    return now.year;
  }

  factory YearReview.of(Iterable<JournalEntry> entries, int year) {
    final list = [for (final e in entries) if (e.createdAt.year == year) e]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final months = List<int>.filled(12, 0);
    final hex = <int, int>{};
    final last = <int, DateTime>{};
    final cat = <String, int>{};
    final notes = <({DateTime at, String text, int? hexagram})>[];
    var reviewed = 0;
    for (final e in list) {
      months[e.createdAt.month - 1]++;
      cat[e.category] = (cat[e.category] ?? 0) + 1;
      if (!e.isCard) {
        final h = e.cast.primary;
        hex[h] = (hex[h] ?? 0) + 1;
        last[h] = e.createdAt;
      }
      if (e.followUps.isNotEmpty) reviewed++;
      for (final f in e.followUps) {
        if (f.text.trim().isEmpty) continue;
        notes.add((at: f.at, text: f.text.trim(), hexagram: e.isCard ? null : e.cast.primary));
      }
    }
    final top = [for (final x in hex.entries) (hexagram: x.key, count: x.value)]
      ..sort((a, b) => b.count != a.count ? b.count.compareTo(a.count) : last[b.hexagram]!.compareTo(last[a.hexagram]!));
    notes.sort((a, b) => b.at.compareTo(a.at));
    return YearReview._(
      year: year,
      total: list.length,
      perMonth: List.unmodifiable(months),
      topHexagrams: top.take(5).toList(),
      byCategory: cat,
      reviewed: reviewed,
      notes: notes.take(5).toList(),
    );
  }
}
