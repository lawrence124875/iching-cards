import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iching_cards/core/cross/cross_reading.dart';
import 'package:iching_cards/core/iching/cast_result.dart';
import 'package:iching_cards/core/iching/focus_rule.dart';
import 'package:iching_cards/core/journal/journal_entry.dart';
import 'package:iching_cards/core/meihua/meihua_forecast.dart';
import 'package:iching_cards/core/topics/question_topic.dart';

/// 問事主題：鍵解析、卦記保存、趨勢、各語言模板齊全（CI 匯入內容後才檢查模板）。
void main() {
  test('tryParse 只認得既有鍵', () {
    expect(QuestionTopic.tryParse('love'), QuestionTopic.love);
    expect(QuestionTopic.tryParse('nope'), isNull);
    expect(QuestionTopic.tryParse(null), isNull);
    expect(QuestionTopic.health.hasDisclaimer, isTrue);
    expect(QuestionTopic.love.hasDisclaimer, isFalse);
  });

  test('卦記存讀主題；舊紀錄沒有主題為 null', () {
    final cast = CastResult(methodId: 'coins', lines: [for (final v in [7, 8, 9, 6, 7, 8]) LineValue.fromValue(v)]);
    final e = JournalEntry.fromCast(cast: cast, now: DateTime(2026, 12, 29), topic: 'career');
    final back = JournalEntry.tryFromJson(jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>)!;
    expect(back.topic, 'career');
    expect(back.copyWith(starred: true).topic, 'career');
    final old = Map<String, dynamic>.from(e.toJson())..remove('topic');
    expect(JournalEntry.tryFromJson(old)!.topic, isNull);
    expect(JournalEntry.tryFromJson({...e.toJson(), 'topic': 3})!.topic, isNull);
  });

  test('趨勢與雙卦交叉的易經端一致', () {
    final cast = CastResult(methodId: 'coins', lines: [for (final v in [7, 7, 7, 7, 7, 7]) LineValue.fromValue(v)]);
    final table = IchingTrendTable({1: {'judgment': 2}});
    expect(topicLevel(cast, const ZhuXiFocusRule(), table), TrendLevel.great);
    expect(topicLevel(cast, const ZhuXiFocusRule(), IchingTrendTable(const {})), TrendLevel.even);
  });

  final dir = Directory('assets/content');
  final files = dir.existsSync()
      ? [for (final d in dir.listSync().whereType<Directory>()) File('${d.path}/topic-templates.json')]
      : <File>[];
  test('各語言主題模板 6 主題 × 5 級都有文字（有匯入內容時）', () {
    final found = files.where((f) => f.existsSync()).toList();
    // 內容分支還沒合併時 CI 可能取 main（沒有模板）：只要有一語有模板，就要求 16 語齊全
    if (found.isNotEmpty) expect(found.length, greaterThanOrEqualTo(16), reason: '應有 16 語模板');
    for (final f in found) {
      final c = TopicContent(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>);
      for (final t in QuestionTopic.values) {
        for (final l in TrendLevel.values) {
          expect(c.lead(t, l), isNotEmpty, reason: '${f.path} lead ${t.name} ${l.name}');
          expect(c.advice(t, l), isNotEmpty, reason: '${f.path} advice ${t.name} ${l.name}');
        }
        expect(c.disclaimer(t).isNotEmpty, t.hasDisclaimer, reason: '${f.path} disclaimer ${t.name}');
      }
    }
  });
}
