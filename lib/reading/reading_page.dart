import 'package:flutter/material.dart';

import '../app/feature_registry.dart';
import '../app/services.dart';
import '../app/theme.dart';
import '../core/content/hexagram_content.dart';
import '../core/events/event_bus.dart';
import '../core/iching/cast_result.dart';
import '../core/iching/focus_rule.dart';
import '../core/iching/hexagram_table.dart';
import '../core/content/cross_content.dart';
import '../core/cross/cross_reading.dart';
import '../core/topics/question_topic.dart';
import '../shared/premium/paywall_page.dart';
import '../shared/widgets/question_dialog.dart';
import '../features/cross/cross_feature.dart';
import '../features/meihua/meihua_feature.dart';
import '../features/share/share.dart';
import '../features/guying/guying_section.dart';
import '../l10n/l10n.dart';
import '../shared/widgets/card_face.dart';
import '../shared/widgets/hexagram_glyph.dart';
import 'detail_page.dart';
import 'save_reading_sheet.dart';
import 'scripture.dart';
import 'section.dart';
import '../shared/widgets/adaptive_layout.dart';

/// 解讀頁：牌面 →（擲錢時）本次重點 → 隨機一組解讀 → 東西相映 → 小行動與提問 →（記下這一卦）。
/// [review] 為 true 時是從卦記回看：顯示當時那一組解讀（[readingIndex]），不發事件、不顯示儲存。
class ReadingPage extends StatefulWidget {
  const ReadingPage({
    super.key,
    required this.cast,
    this.question = '',
    this.readingIndex,
    this.review = false,
    this.daily = false,
    this.topic,
  });

  final CastResult cast;
  final String question;
  final int? readingIndex;
  final bool review;

  /// 從「今日一卦」打開：存卦記時標為今日一卦。
  final bool daily;

  /// 問事主題（選填）：有選時多一段「就此事而言」。
  final QuestionTopic? topic;

  @override
  State<ReadingPage> createState() => _ReadingPageState();
}

class _ReadingPageState extends State<ReadingPage> {
  late final Services _services = AppServices.of(context);
  late final Future<List<HexagramContent?>> _content = Future.wait([
    _services.content.hexagram(widget.cast.primary),
    if (widget.cast.changed != null) _services.content.hexagram(widget.cast.changed!),
  ]);
  late final FocusResult _focus = _services.focusRule.focus(widget.cast);
  late final int _readingSeed = widget.readingIndex ?? _services.random.nextInt(1 << 30);
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    if (widget.review) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _services.events.emit(ReadingShown(
        methodId: widget.cast.methodId,
        primary: widget.cast.primary,
        changed: widget.cast.changed,
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final cast = widget.cast;
    final primary = HexagramTable.byNumber(cast.primary);
    final changed = cast.changed == null ? null : HexagramTable.byNumber(cast.changed!);
    final l = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.hexFullName(primary)),
        actions: [
          IconButton(
            tooltip: l.shareReading,
            icon: const Icon(Icons.ios_share),
            onPressed: () => _share(primary),
          ),
        ],
      ),
      // 0.8.0：「記下這一卦」固定在底部，不必捲到最後才看到
      bottomNavigationBar: _canSave ? _saveBar(context) : null,
      body: FutureBuilder<List<HexagramContent?>>(
        future: _content,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final pc = snap.data![0];
          final cc = snap.data!.length > 1 ? snap.data![1] : null;
          final reading = (pc == null || pc.readings.isEmpty)
              ? null
              : pc.readings[_readingSeed % pc.readings.length];

          return ListView(
            // 底部加上系統導覽列高度，最後的按鈕不會被擋住；寬螢幕內容置中
            padding: readablePadding(context, top: 8, bottom: 40),
            children: [
              if (widget.question.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(l.questionShown(widget.question),
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
                ),
              Center(
                child: SizedBox(
                  width: 240,
                  child: AspectRatio(aspectRatio: 0.62, child: CardFace(info: primary, zoomable: true)),
                ),
              ),
              if (changed != null) ...[
                const SizedBox(height: 20),
                _ChangeRow(cast: cast, changed: changed),
              ],
              if (cast.methodId != 'simple') ...[
                const SizedBox(height: 8),
                _FocusBlock(
                  focus: _focus,
                  contentOf: (n) => n == cast.primary ? pc : (n == cast.changed ? cc : null),
                ),
              ],
              const SizedBox(height: 8),
              if (reading == null)
                Section(title: l.sectionReading, child: Text(l.readingNotWritten))
              else ...[
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(reading.title,
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                ),
                Section(title: l.sectionImage, child: Text(reading.image, style: Theme.of(context).textTheme.bodyLarge)),
                GuyingSection(number: primary.number),
                Section(title: l.sectionSource, child: Text(reading.source)),
                Section(title: l.sectionForYou, child: Text(reading.forYou)),
                if (widget.topic != null) _TopicSection(topic: widget.topic!, cast: cast),
                if (pc?.eastWest != null) _EastWest(ew: pc!.eastWest!),
                Section(title: l.sectionAction, child: Text(reading.action)),
                Section(title: l.sectionQuestion, child: Text(reading.question)),
              ],
              // 0.8.0：詳解與呼吸收成一列（置中換行），樣式一致
              const SizedBox(height: 32),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        _openDetail(context, cast.primary, cast.primary == _focusHexagram ? _focusLines : const {}),
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                    label: Text(l.detailButton(l.hexName(primary))),
                  ),
                  if (changed != null)
                    OutlinedButton.icon(
                      onPressed: () => _openDetail(
                          context, changed.number, changed.number == _focusHexagram ? _focusLines : const {}),
                      icon: const Icon(Icons.menu_book_outlined, size: 18),
                      label: Text(l.detailButtonChanged(l.hexName(changed))),
                    ),
                  for (final action
                      in activeFeatures(_services.flags).map((f) => f.readingAction).whereType<ReadingAction>())
                    OutlinedButton.icon(
                      onPressed: () => action.open(context, cast.primary),
                      icon: Icon(action.icon, size: 18),
                      label: Text(action.label(l)),
                    ),
                ],
              ),
              // 0.8.0：換個角度再看（梅花易數、用這一卦做雙卦交叉）；卦記回看時不顯示
              if (!widget.review && (_meihuaOn || _crossOn)) ...[
                const SizedBox(height: 32),
                Text(l.readingMoreTitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_meihuaOn)
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: meihuaFeature.builder!)),
                        icon: const Icon(Icons.local_florist_outlined, size: 18),
                        label: Text(l.featureMeihua),
                      ),
                    if (_crossOn)
                      OutlinedButton.icon(
                        onPressed: () => openCrossWithCast(context, cast, widget.question),
                        icon: Icon(_services.isPremium ? Icons.compare_arrows : Icons.lock_outline, size: 18),
                        label: Text(l.featureCross),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  bool get _canSave => !widget.review && _services.journal != null && _services.flags.featureEnabled('journal');
  bool get _meihuaOn => _services.flags.featureEnabled('meihua');
  bool get _crossOn => _services.flags.featureEnabled('cross');

  Widget _saveBar(BuildContext context) {
    final l = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
        child: Center(
          heightFactor: 1,
          child: _saved
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(l.savedToJournalHint,
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                )
              : FilledButton.icon(
                  onPressed: () async => _save((await _content)[0]),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: Text(l.saveThisReading),
                ),
        ),
      ),
    );
  }

  /// 分享這一卦：用畫面上這一組解讀的標題與卦象做卡片。
  Future<void> _share(HexagramInfo primary) async {
    final pc = (await _content)[0];
    final reading = (pc == null || pc.readings.isEmpty) ? null : pc.readings[_readingSeed % pc.readings.length];
    if (!mounted) return;
    await showShareReading(context, info: primary, title: reading?.title, image: reading?.image);
  }

  Future<void> _save(HexagramContent? pc) async {
    final index = (pc == null || pc.readings.isEmpty) ? null : _readingSeed % pc.readings.length;
    final entry = await showSaveReadingSheet(
      context,
      cast: widget.cast,
      question: widget.question,
      readingIndex: index,
      daily: widget.daily,
      topic: widget.topic?.name,
    );
    if (entry == null) return;
    _services.events.emit(JournalSaved(hasReminder: entry.reminderAt != null));
    if (mounted) setState(() => _saved = true);
  }

  int? get _focusHexagram {
    final lineItems = _focus.items.where((i) => i.kind == FocusKind.line);
    return lineItems.isEmpty ? null : lineItems.first.hexagram;
  }

  Set<int> get _focusLines => {
        for (final i in _focus.items)
          if (i.kind == FocusKind.line) i.position!,
      };

  void _openDetail(BuildContext context, int number, Set<int> highlight) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => DetailPage(number: number, highlight: highlight),
    ));
  }
}

class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.cast, required this.changed});

  final CastResult cast;
  final HexagramInfo changed;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final p = HexagramTable.byNumber(cast.primary);
    Widget side(String label, HexagramInfo info, Set<int> changing) => Column(
          children: [
            Text(label, style: t.bodySmall),
            const SizedBox(height: 6),
            HexagramGlyph(lines: info.lines, changing: changing, width: 40),
            const SizedBox(height: 6),
            Text(l.hexName(info), style: t.titleMedium),
          ],
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        side(l.primaryHexagram, p, cast.changingPositions.toSet()),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 28),
          child: Icon(Icons.east, color: QianColors.mountain),
        ),
        side(l.changedHexagram, changed, const {}),
      ],
    );
  }
}

class _FocusBlock extends StatelessWidget {
  const _FocusBlock({required this.focus, required this.contentOf});

  final FocusResult focus;
  final HexagramContent? Function(int) contentOf;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    return Section(
      title: l.sectionFocus,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.focusText(focus.reason), style: t.bodySmall),
          for (final item in focus.items) ...[
            const SizedBox(height: 12),
            _FocusText(item: item, content: contentOf(item.hexagram)),
          ],
        ],
      ),
    );
  }
}

class _FocusText extends StatelessWidget {
  const _FocusText({required this.item, required this.content});

  final FocusItem item;
  final HexagramContent? content;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final info = HexagramTable.byNumber(item.hexagram);
    final c = content;
    String text;
    String original = '';
    String sub = '';
    if (c == null) {
      text = l.contentInProgress(l.hexName(info));
    } else if (item.kind == FocusKind.judgment) {
      text = c.judgment;
      original = c.original?.judgment ?? '';
    } else {
      final line = c.line(item.position!);
      // 傳統爻名（§17）：中文爻辭本身含爻名；譯文不含時補上（§22）。
      text = line == null
          ? l.lineInProgress(l.hexName(info))
          : l.lineHeading(info, line.position, line.text, contentName: line.name);
      original = c.original?.line(item.position!)?.text ?? '';
      sub = line?.forYou ?? '';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.only(start: 12),
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: item.primary ? QianColors.rice : QianColors.mountain, width: 2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Scripture(text: text, original: original, style: t.bodyLarge),
          if (sub.isNotEmpty) ...[const SizedBox(height: 6), Text(sub)],
        ],
      ),
    );
  }
}

class _EastWest extends StatelessWidget {
  const _EastWest({required this.ew});

  final EastWestContent ew;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    return Section(
      title: l.sectionEastWest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ew.hasQuote) ...[
            Text(l.quoteMarks(ew.quoteText), style: t.bodyLarge),
            const SizedBox(height: 4),
            Text(l.quoteAttribution(ew.quoteAuthor, ew.quoteSource), style: t.bodySmall),
            if (ew.quoteTranslationNote.isNotEmpty) Text(ew.quoteTranslationNote, style: t.bodySmall),
            const SizedBox(height: 8),
            Text(ew.quoteNote),
          ],
          if (ew.hasQuote && ew.hasPsychology) const SizedBox(height: 20),
          if (ew.hasPsychology) ...[
            Text(ew.psyName, style: t.titleMedium),
            Text(ew.psyOrigin, style: t.bodySmall),
            const SizedBox(height: 8),
            Text(ew.psyNote),
            if (ew.psyEvidence.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(ew.psyEvidence, style: t.bodySmall),
            ],
          ],
        ],
      ),
    );
  }
}

/// 「就此事而言」（問事主題）：趨勢沿用易經吉凶表；免費版只看第一句，具體建議要會員（HANDOFF §2）。
class _TopicSection extends StatefulWidget {
  const _TopicSection({required this.topic, required this.cast});

  final QuestionTopic topic;
  final CastResult cast;

  @override
  State<_TopicSection> createState() => _TopicSectionState();
}

class _TopicSectionState extends State<_TopicSection> {
  late final Services _s = AppServices.of(context);
  late final Future<(TopicContent?, IchingTrendTable)> _data = () async {
    final c = await topicSource.load(L10n.language.contentFolder);
    return (c, await crossSource.trendTable());
  }();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    return FutureBuilder<(TopicContent?, IchingTrendTable)>(
      future: _data,
      builder: (context, snap) {
        final c = snap.data?.$1;
        if (c == null) return const SizedBox.shrink();
        final level = topicLevel(widget.cast, _s.focusRule, snap.data!.$2);
        final topic = widget.topic;
        final premium = _s.isPremium;
        final disclaimer = c.disclaimer(topic);
        return Section(
          title: l.sectionTopic(topicName(l, topic)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.lead(topic, level), style: t.bodyLarge),
              const SizedBox(height: 8),
              if (premium)
                Text(c.advice(topic, level))
              else ...[
                Text(l.topicLockedNote, style: t.bodySmall),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () async {
                    await openPaywall(context, source: 'topic');
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: Text(l.topicUnlock),
                ),
              ],
              if (disclaimer.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(disclaimer, style: t.bodySmall),
              ],
            ],
          ),
        );
      },
    );
  }
}
