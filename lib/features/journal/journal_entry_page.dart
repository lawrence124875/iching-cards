import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/content/hexagram_content.dart';
import '../../core/eastern/birth_profile.dart';
import '../../core/topics/question_topic.dart';
import '../../core/iching/cast_result.dart';
import '../../core/iching/hexagram_table.dart';
import '../../core/journal/journal_entry.dart';
import '../../core/journal/journal_reminders.dart';
import '../../core/journal/journal_filter.dart';
import '../../shared/premium/paywall_page.dart';
import '../../core/meihua/lunar_moment.dart';
import '../../core/meihua/meihua_cast.dart';
import '../../l10n/l10n.dart';
import '../../reading/reading_page.dart';
import '../../reading/section.dart';
import '../../shared/format.dart';
import '../../shared/widgets/card_face.dart';
import '../../shared/widgets/hexagram_glyph.dart';
import '../../shared/widgets/question_dialog.dart';
import '../../shared/widgets/reminder_picker.dart';
import '../../shared/widgets/adaptive_layout.dart';
import '../cross/cross_feedback.dart';
import '../cross/cross_reading_page.dart';
import '../eastern/bazi_month_page.dart';
import '../eastern/ziwei_year_page.dart';
import '../meihua/meihua_reading_page.dart';

/// 一筆卦記：當時的卦與問題 → 當時的解讀 → 回顧（後來發生了什麼、象怎麼對上）→ 提醒。
class JournalEntryPage extends StatefulWidget {
  const JournalEntryPage({super.key, required this.entryId});

  final String entryId;

  @override
  State<JournalEntryPage> createState() => _JournalEntryPageState();
}

class _JournalEntryPageState extends State<JournalEntryPage> {
  late final Services _services = AppServices.of(context);
  JournalEntry? _entry;
  HexagramContent? _content;
  bool _loaded = false;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) _load();
  }

  Future<void> _load() async {
    _loaded = true;
    final e = await _services.journal?.byId(widget.entryId);
    final c = e == null || e.isCard ? null : await _services.content.hexagram(e.cast.primary);
    if (!mounted) return;
    setState(() {
      _entry = e;
      _content = c;
      _ready = true;
    });
  }

  Future<void> _update(JournalEntry e) async {
    setState(() => _entry = e);
    await _services.journal?.save(e);
  }

  Future<void> _editQuestion() async {
    final q = await askQuestion(context, initial: _entry!.question);
    if (q != null) await _update(_entry!.copyWith(question: q));
  }

  Future<void> _editFollowUp([int? index]) async {
    final e = _entry!;
    final old = index == null ? null : e.followUps[index];
    final text = await askQuestion(
      context,
      initial: old?.text ?? '',
      title: index == null ? context.l10n.journalReviewDialogTitle : context.l10n.journalEditReview,
    );
    if (text == null) return;
    final list = [...e.followUps];
    if (index == null) {
      if (text.isEmpty) return;
      list.add(FollowUp(at: DateTime.now(), text: text));
    } else if (text.isEmpty) {
      list.removeAt(index);
    } else {
      list[index] = FollowUp(at: old!.at, text: text);
    }
    await _update(e.copyWith(followUps: list));
  }

  Future<void> _changeReminder(int? days) async {
    final e = _entry!;
    await _applyReminder(days == null
        ? e.copyWith(clearReminder: true)
        : e.copyWith(reminderAt: JournalReminders.reviewTime(DateTime.now(), days)));
  }

  Future<void> _applyReminder(JournalEntry next) async {
    final l = context.l10n;
    final ok = await JournalReminders.apply(_services.reminders, next, l.reviewMessage);
    if (!ok) next = next.copyWith(clearReminder: true);
    await _update(next);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.reminderFailed(l.reminderFailureText(_services.reminders.lastFailure))),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  /// 免費版：超過 [FreeLimits.journalDays] 天的卦記上鎖（例如從回顧提醒的通知點進來）。
  bool _locked(JournalEntry e) =>
      !_services.isPremium &&
      e.createdAt.isBefore(JournalFilter.freeCutoff(DateTime.now(), _services.limits.journalDays));

  Widget _lockedBody(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final days = _services.limits.journalDays;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.lock_outline, size: 40, color: QianColors.earth),
          const SizedBox(height: 16),
          Text(l.journalLockedBody(days), textAlign: TextAlign.center, style: t.bodyMedium),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () async {
              await openPaywall(context, source: 'journal_history');
              if (mounted) setState(() {});
            },
            child: Text(l.menuPremium),
          ),
        ]),
      ),
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.journalDeleteTitle),
        content: Text(l.journalDeleteBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l.delete)),
        ],
      ),
    );
    if (yes != true) return;
    await _services.reminders.cancel(_entry!.notificationId);
    await _services.journal?.delete(_entry!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = _entry;
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.featureJournal),
        actions: [
          if (e != null)
            IconButton(
              onPressed: () => _update(e.copyWith(starred: !e.starred)),
              icon: Icon(e.starred ? Icons.star : Icons.star_border),
              tooltip: e.starred ? l.journalUnstar : l.journalFilterStarred,
            ),
          if (e != null) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline), tooltip: l.delete),
        ],
      ),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : e == null
              ? Center(child: Text(l.journalNotFound))
              : _locked(e)
                  ? _lockedBody(context)
                  : _body(context, e),
    );
  }

  /// 命理卡片（紫微年度卡、八字本月卡）：沒有六爻，顯示種類、問題與回看按鈕。
  Widget _cardBody(BuildContext context, JournalEntry e) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final birth = e.eastern == null ? null : BirthProfile.fromJson(e.eastern!.birth);
    return ListView(
      padding: readablePadding(context, top: 8, bottom: 40),
      children: [
        Text('${formatDateTime(e.createdAt)}${l.separator}${l.journalMethodLabel(e.labelKey)}',
            textAlign: TextAlign.center, style: t.bodySmall),
        const SizedBox(height: 16),
        Icon(e.methodId == 'bazi' ? Icons.bolt_outlined : Icons.wb_twilight_outlined, size: 48, color: QianColors.earth),
        const SizedBox(height: 8),
        Text(l.journalMethodLabel(e.labelKey), textAlign: TextAlign.center, style: t.headlineSmall),
        Section(
          title: l.questionTitle,
          child: InkWell(
            onTap: _editQuestion,
            child: Row(children: [
              Expanded(
                child: Text(e.question.isEmpty ? l.journalQuestionEmpty : e.question,
                    style: e.question.isEmpty ? t.bodyMedium?.copyWith(color: QianColors.textSub) : null),
              ),
              Icon(Icons.edit_outlined, size: 18, color: QianColors.textSub),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        if (birth != null)
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => e.methodId == 'bazi'
                  ? BaziMonthPage(profile: birth, at: e.createdAt, review: true)
                  : ZiweiYearPage(profile: birth, at: e.createdAt, review: true),
            )),
            child: Text(l.journalViewReading),
          ),
      ],
    );
  }

  Widget _body(BuildContext context, JournalEntry e) {
    if (e.isCard) return _cardBody(context, e);
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final cast = e.cast;
    final p = HexagramTable.byNumber(cast.primary);
    final c = cast.changed == null ? null : HexagramTable.byNumber(cast.changed!);
    final readings = _content?.readings ?? const [];
    final reading = (e.readingIndex == null || readings.isEmpty) ? null : readings[e.readingIndex! % readings.length];
    final now = DateTime.now();
    final pending = e.reminderAt != null && e.reminderAt!.isAfter(now);
    final pendingDays = pending
        ? DateTime(e.reminderAt!.year, e.reminderAt!.month, e.reminderAt!.day)
            .difference(DateTime(now.year, now.month, now.day))
            .inDays
        : null;

    return ListView(
      padding: readablePadding(context, top: 8, bottom: 40),
      children: [
        Text('${formatDateTime(e.createdAt)}${l.separator}${l.journalMethodLabel(e.labelKey)}',
            textAlign: TextAlign.center, style: t.bodySmall),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 牌面按原尺寸排版後等比縮小，小縮圖裡的字才不會擠在一起
            SizedBox(
              width: 110,
              height: 110 / 0.62,
              child: FittedBox(
                child: SizedBox(width: 240, height: 240 / 0.62, child: CardFace(info: p, zoomable: true)),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.hexFullName(p), style: t.headlineSmall),
                  if (c != null) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      HexagramGlyph(lines: p.lines, changing: cast.changingPositions.toSet(), width: 28),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(Icons.east, size: 18, color: QianColors.mountain),
                      ),
                      HexagramGlyph(lines: c.lines, width: 28),
                      const SizedBox(width: 8),
                      Flexible(child: Text(l.journalChangedTo(l.hexName(c)), style: t.bodyMedium)),
                    ]),
                  ],
                  if (reading != null) ...[
                    const SizedBox(height: 16),
                    Text(l.journalReadingThen, style: t.bodySmall),
                    const SizedBox(height: 2),
                    Text(reading.title, style: t.titleMedium),
                  ],
                ],
              ),
            ),
          ],
        ),
        Section(
          title: l.questionTitle,
          child: InkWell(
            onTap: _editQuestion,
            child: Row(children: [
              Expanded(
                child: Text(e.question.isEmpty ? l.journalQuestionEmpty : e.question,
                    style: e.question.isEmpty ? t.bodyMedium?.copyWith(color: QianColors.textSub) : null),
              ),
              Icon(Icons.edit_outlined, size: 18, color: QianColors.textSub),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) {
              // 雙卦交叉的紀錄用交叉頁回看
              final cross = e.cross;
              final crossMeihua = cross == null
                  ? null
                  : MeihuaCast.fromCastResult(
                      CastResult(
                        methodId: MeihuaMethod.time.id,
                        lines: [for (final v in cross.meihuaLines) LineValue.fromValue(v)],
                      ),
                      monthBranch: cross.monthBranch,
                    );
              if (crossMeihua != null) {
                return CrossReadingPage(
                    iching: cast, meihua: crossMeihua, question: e.question, review: true, eastern: e.eastern, at: e.createdAt);
              }
              // 梅花起卦的紀錄用梅花解卦回看（月令依當時日期）
              final meihua =
                  MeihuaCast.fromCastResult(cast, monthBranch: LunarMoment.fromDateTime(e.createdAt).monthBranch);
              return meihua != null
                  ? MeihuaReadingPage(cast: meihua, question: e.question, review: true)
                  : ReadingPage(
                      cast: cast,
                      question: e.question,
                      readingIndex: e.readingIndex,
                      review: true,
                      topic: QuestionTopic.tryParse(e.topic));
            },
          )),
          child: Text(l.journalViewReading),
        ),
        if (e.cross != null)
          CrossFeedbackSection(
            verified: e.cross!.verified,
            onChanged: (v) => _update(e.copyWith(cross: e.cross!.withVerified(v))),
          ),
        Section(
          title: l.journalReviews,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.journalReviewPrompt, style: t.bodySmall),
              for (var i = 0; i < e.followUps.length; i++)
                InkWell(
                  onTap: () => _editFollowUp(i),
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    decoration: BoxDecoration(
                      border: BorderDirectional(start: BorderSide(color: QianColors.rice, width: 2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(formatDate(e.followUps[i].at), style: t.bodySmall),
                        Text(e.followUps[i].text),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Center(
                child: TextButton.icon(
                  onPressed: () => _editFollowUp(),
                  icon: const Icon(Icons.add),
                  label: Text(l.journalAddReview),
                ),
              ),
            ],
          ),
        ),
        Section(
          title: l.journalReminderSection,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pending
                    ? l.journalReminderPending(formatDate(e.reminderAt!), hour12(JournalReminders.reviewHour))
                    : l.journalReminderNone,
                style: t.bodySmall,
              ),
              const SizedBox(height: 8),
              ReminderPicker(days: pendingDays, onChanged: _changeReminder),
            ],
          ),
        ),
      ],
    );
  }
}
