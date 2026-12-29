import 'package:flutter/material.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../core/iching/cast_result.dart';
import '../core/journal/journal_filter.dart';
import '../core/journal/journal_entry.dart';
import '../core/journal/journal_reminders.dart';
import '../core/events/event_bus.dart';
import '../core/monetization/ad_service.dart';
import '../l10n/l10n.dart';
import '../shared/premium/paywall_page.dart';
import '../shared/widgets/reminder_picker.dart';

/// 「記下這一卦」：填寫（或修改）想問的事、選擇幾天後提醒回顧。
/// 存檔成功回傳該筆紀錄，取消回傳 null。
Future<JournalEntry?> showSaveReadingSheet(
  BuildContext context, {
  required CastResult cast,
  required String question,
  required int? readingIndex,
  CrossRecord? cross,
  EasternRecord? eastern,
  bool daily = false,
  String? topic,
}) async {
  if (!await journalHasRoom(context) || !context.mounted) return null;
  return showModalBottomSheet<JournalEntry>(
    context: context,
    isScrollControlled: true,
    backgroundColor: QianColors.inkCard,
    builder: (_) => _SaveSheet(cast: cast, question: question, readingIndex: readingIndex, cross: cross, eastern: eastern, daily: daily, topic: topic),
  );
}

/// 免費版卦記上限（HANDOFF §2.1；2026-12-01 起 10 則）：已存的不刪，只是不能再新增；滿了跳出「看廣告多存 1 則（每天 1 次）／訂閱」。所有存卦記的入口共用。
Future<bool> journalHasRoom(BuildContext context) async {
  final s = AppServices.of(context);
  final journal = s.journal;
  if (s.isPremium || journal == null) return true;
  final max = s.limits.journalMax + await s.journalBonus.extra();
  // 只算看得到的卦記（最近 journalDays 天）：較早的已上鎖、免費版看不到也刪不掉，不應佔名額（2026-12-29 Lawrence 同意修正）。
  final cutoff = JournalFilter.freeCutoff(DateTime.now(), s.limits.journalDays);
  final visible = (await journal.all()).where((e) => !e.createdAt.isBefore(cutoff)).length;
  if (visible < max) return true;
  if (!context.mounted) return false;
  final l = context.l10n;
  s.events.emit(const HitFreeLimit(type: 'journal'));
  final canAd = await s.journalBonus.canEarn(s.limits.journalRewardedPerDay);
  if (!context.mounted) return false;
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.journalLimitTitle(s.limits.journalMax)),
      content: Text(l.journalLimitBody),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.notNow)),
        if (canAd) OutlinedButton(onPressed: () => Navigator.pop(ctx, 'ad'), child: Text(l.journalWatchAd)),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'premium'), child: Text(l.menuPremium)),
      ],
    ),
  );
  if (!context.mounted) return false;
  if (choice == 'ad') {
    final outcome = await s.ads.showRewarded();
    switch (outcome) {
      case RewardedOutcome.earned:
        s.events.emit(const RewardedAdShown(source: 'journal', rewarded: true));
      case RewardedOutcome.dismissed:
        s.events.emit(const RewardedAdShown(source: 'journal', rewarded: false));
        return false; // 中途關掉不給
      case RewardedOutcome.failed:
        s.events.emit(const RewardedAdFailed(source: 'journal')); // 載入失敗、無填充：比照起卦照樣給
    }
    await s.journalBonus.grant();
    return true;
  }
  if (choice != 'premium') return false;
  return openPaywall(context, source: 'journal_limit');
}

/// 存命理卡片（紫微年度卡、八字本月卡）：沒有六爻、不設回顧提醒。
Future<JournalEntry?> showSaveCardSheet(
  BuildContext context, {
  required String methodId,
  required EasternRecord eastern,
}) async {
  if (!await journalHasRoom(context) || !context.mounted) return null;
  return showModalBottomSheet<JournalEntry>(
    context: context,
    isScrollControlled: true,
    backgroundColor: QianColors.inkCard,
    builder: (_) => _SaveSheet(cast: null, question: '', readingIndex: null, eastern: eastern, cardMethod: methodId),
  );
}

class _SaveSheet extends StatefulWidget {
  const _SaveSheet({required this.cast, required this.question, required this.readingIndex, this.cross, this.eastern, this.cardMethod, this.daily = false, this.topic});

  /// 今日一卦。
  final bool daily;

  final CastResult? cast;

  /// 命理卡片的 methodId（`ziwei`、`bazi`）；此時 [cast] 為 null。
  final String? cardMethod;
  final String question;
  final int? readingIndex;
  final CrossRecord? cross;
  final EasternRecord? eastern;

  /// 問事主題鍵（QuestionTopic.name）。
  final String? topic;

  /// 命理卡片（紫微、八字）不設回顧提醒（通知內文以卦名為主）。
  bool get isCard => cardMethod != null;

  @override
  State<_SaveSheet> createState() => _SaveSheetState();
}

class _SaveSheetState extends State<_SaveSheet> {
  late final _controller = TextEditingController(text: widget.question);
  late int? _days = widget.isCard ? null : 7;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final services = AppServices.of(context);
    final l = context.l10n;
    final store = services.journal;
    if (store == null || _saving) return;
    setState(() => _saving = true);
    final now = DateTime.now();
    final card = widget.cardMethod;
    var entry = card != null
        ? JournalEntry(
            id: now.microsecondsSinceEpoch.toRadixString(36),
            createdAt: now,
            methodId: card,
            lineValues: const [],
            question: _controller.text.trim(),
            eastern: widget.eastern,
          )
        : JournalEntry.fromCast(
      cast: widget.cast!,
      now: now,
      question: _controller.text.trim(),
      readingIndex: widget.readingIndex,
      reminderAt: _days == null ? null : JournalReminders.reviewTime(now, _days!),
      cross: widget.cross,
      eastern: widget.eastern,
      daily: widget.daily,
      topic: widget.topic,
    );
    await store.save(entry);
    var reminderOk = true;
    String? reminderError;
    if (entry.reminderAt != null) {
      reminderOk = await JournalReminders.apply(services.reminders, entry, l.reviewMessage);
      if (!reminderOk) {
        reminderError = l.reminderFailureText(services.reminders.lastFailure);
        entry = entry.copyWith(clearReminder: true);
        await store.save(entry);
      }
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, entry);
    messenger.showSnackBar(SnackBar(
      content: Text(reminderOk ? l.savedOk : l.savedReminderFailed(reminderError ?? '')),
      duration: Duration(seconds: reminderOk ? 3 : 8),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    // 鍵盤升起時整張面板可捲動，「儲存」不會被擋住；點面板空白處收起鍵盤。
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          24, 20, 24, 20 + MediaQuery.of(context).viewInsets.bottom + MediaQuery.viewPaddingOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.saveThisReading, style: t.headlineSmall),
            const SizedBox(height: 4),
            Text(l.saveSheetNote, style: t.bodySmall),
            const SizedBox(height: 16),
            Text(l.questionTitle, style: t.titleMedium),
            TextField(
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              controller: _controller,
              minLines: 1,
              maxLines: 4,
              maxLength: 200,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              decoration: InputDecoration(hintText: l.optionalHint),
            ),
            if (!widget.isCard) ...[
              const SizedBox(height: 8),
              Text(l.saveSheetRemind, style: t.titleMedium),
              const SizedBox(height: 8),
              ReminderPicker(days: _days, onChanged: (d) => setState(() => _days = d)),
            ],
            if (_days != null) ...[
              const SizedBox(height: 6),
              Text(l.saveSheetRemindIn(_days!, hour12(JournalReminders.reviewHour)), style: t.bodySmall),
            ],
            const SizedBox(height: 20),
            Center(
              child: FilledButton(onPressed: _saving ? null : _save, child: Text(l.save)),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
