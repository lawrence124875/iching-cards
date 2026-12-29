import 'package:flutter_test/flutter_test.dart';
import 'package:iching_cards/core/iching/cast_result.dart';
import 'package:iching_cards/core/journal/journal_entry.dart';
import 'package:iching_cards/core/journal/year_review.dart';

void main() {
  JournalEntry e(DateTime at, List<LineValue> lines, {List<FollowUp> f = const []}) =>
      JournalEntry.fromCast(cast: CastResult(methodId: 'coins', lines: lines), now: at).copyWith(followUps: f);
  final qian = List.filled(6, LineValue.youngYang);
  final kun = List.filled(6, LineValue.youngYin);

  test('年度回顧：只算那一年、各月卦數、年度之卦、回顧筆記新到舊', () {
    final list = [
      e(DateTime(2025, 12, 30), qian),
      e(DateTime(2026, 11, 2), kun, f: [FollowUp(at: DateTime(2026, 11, 9), text: '先蓄積')]),
      e(DateTime(2026, 12, 1), qian),
      e(DateTime(2026, 12, 20), kun, f: [FollowUp(at: DateTime(2026, 12, 25), text: '  ')]),
      e(DateTime(2026, 12, 28), kun),
    ];
    final r = YearReview.of(list, 2026);
    expect(r.total, 4);
    expect(r.perMonth[10], 1);
    expect(r.perMonth[11], 3);
    expect(r.busiestMonth, 12);
    expect(r.yearHexagram, 2);
    expect(r.topHexagrams.first.count, 3);
    expect(r.reviewed, 2);
    expect(r.notes.map((n) => n.text), ['先蓄積']);
    expect(r.sparse, isTrue);
    expect(YearReview.years(list), [2026, 2025]);
  });

  test('沒有卦記時不出錯', () {
    final r = YearReview.of(const [], 2026);
    expect(r.total, 0);
    expect(r.yearHexagram, isNull);
    expect(r.busiestMonth, isNull);
  });

  test('1、2 月預設看去年（去年有卦記時）', () {
    final list = [e(DateTime(2026, 12, 1), qian)];
    expect(YearReview.defaultYear(list, DateTime(2027, 1, 15)), 2026);
    expect(YearReview.defaultYear(list, DateTime(2027, 3, 1)), 2027);
    expect(YearReview.defaultYear(const [], DateTime(2027, 1, 15)), 2027);
  });
}
