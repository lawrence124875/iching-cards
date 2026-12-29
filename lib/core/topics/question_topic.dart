import 'dart:convert';

import 'package:flutter/services.dart';

import '../content/lessons.dart';
import '../cross/cross_reading.dart';
import '../iching/cast_result.dart';
import '../iching/focus_rule.dart';
import '../meihua/meihua_forecast.dart';

/// 問事主題（HANDOFF §2）：起卦前可選，解讀頁多一段「就此事而言」。
/// 鍵存進卦記（JournalEntry.topic），改名會讓舊紀錄讀不到，只能新增。
enum QuestionTopic {
  love,
  career,
  wealth,
  health,
  study,
  decision;

  static QuestionTopic? tryParse(Object? key) {
    for (final t in values) {
      if (t.name == key) return t;
    }
    return null;
  }

  /// 健康、財運另加免責說明（非醫療／投資建議）。
  bool get hasDisclaimer => this == health || this == wealth;
}

/// 主題文案（iching-content `<語言>/topics/templates.json` → assets/content/<語言>/topic-templates.json）：
/// `lead`（免費可看的一句）、`advice`（會員看的具體建議），皆為「主題 → 五級趨勢 → 文字」；`disclaimer`（health、wealth）。
class TopicContent {
  const TopicContent(this._j);

  final Map<String, dynamic> _j;

  String _at(String a, String b, [String? c]) {
    Object? v = (_j[a] as Map?)?[b];
    if (c != null) v = v is Map ? v[c] : null;
    return v is String ? v : '';
  }

  String lead(QuestionTopic t, TrendLevel l) => _at('lead', t.name, l.name);
  String advice(QuestionTopic t, TrendLevel l) => _at('advice', t.name, l.name);
  String disclaimer(QuestionTopic t) => t.hasDisclaimer ? _at('disclaimer', t.name) : '';
}

/// 主題段落的趨勢：沿用雙卦交叉的易經吉凶表與朱熹變爻規則（同一卦兩處說法一致）。
TrendLevel topicLevel(CastResult cast, FocusRule rule, IchingTrendTable table) =>
    UnifiedReading.iching(cast, table, rule: rule).level;

final topicSource = TopicSource();

class TopicSource {
  TopicSource({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final Map<String, TopicContent?> _cache = {};

  /// 依課程規則退回（簡中→繁中、其他→英文）；都讀不到回傳 null（解讀頁不顯示該段）。
  Future<TopicContent?> load(String folder) async {
    for (final f in LessonSource.foldersFor(folder)) {
      if (!_cache.containsKey(f)) {
        try {
          _cache[f] = TopicContent(
              jsonDecode(await _bundle.loadString('assets/content/$f/topic-templates.json')) as Map<String, dynamic>);
        } catch (_) {
          _cache[f] = null;
        }
      }
      if (_cache[f] != null) return _cache[f];
    }
    return null;
  }
}
