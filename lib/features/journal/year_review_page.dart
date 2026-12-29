import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/iching/hexagram_table.dart';
import '../../core/journal/journal_entry.dart';
import '../../core/journal/journal_filter.dart';
import '../../core/journal/year_review.dart';
import '../../l10n/l10n.dart';
import '../../shared/premium/paywall_page.dart';
import '../../shared/widgets/adaptive_layout.dart';
import '../../shared/widgets/hexagram_glyph.dart';
import '../share/share.dart' show storeUrl;
import 'journal_list_page.dart' show journalCategoryLabel;

/// 年度卦記回顧（2027 農曆新年前加入）：年度之卦、各月卦數、最常出現的卦、起卦方式、寫下的回顧，可存圖分享。
/// 免費版只算看得到的卦記（最近 FreeLimits.journalDays 天，與卦記列表、統計一致），並顯示會員完整版的說明；
/// 會員看全年。分享圖不放問題與回顧文字（隱私）。
class YearReviewPage extends StatefulWidget {
  const YearReviewPage({super.key});

  @override
  State<YearReviewPage> createState() => _YearReviewPageState();
}

class _YearReviewPageState extends State<YearReviewPage> {
  Future<List<JournalEntry>>? _load;
  int? _year;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= AppServices.of(context).journal?.all() ?? Future.value(const []);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final l = context.l10n;
    return ValueListenableBuilder<bool>(
      valueListenable: s.premium.isPremium,
      builder: (context, premium, _) => FutureBuilder<List<JournalEntry>>(
        future: _load,
        builder: (context, snap) {
          if (!snap.hasData) {
            return Scaffold(appBar: AppBar(title: Text(l.yearReview)), body: const Center(child: CircularProgressIndicator()));
          }
          final all = snap.data!;
          final now = DateTime.now();
          final days = s.limits.journalDays;
          final cutoff = JournalFilter.freeCutoff(now, days);
          final open = premium ? all : [for (final e in all) if (!e.createdAt.isBefore(cutoff)) e];
          final years = YearReview.years(open);
          final year = _year ?? YearReview.defaultYear(open, now);
          if (!years.contains(year)) years.insert(0, year);
          years.sort((a, b) => b.compareTo(a));
          final review = YearReview.of(open, year);
          final hidden = premium ? 0 : all.where((e) => e.createdAt.year == year && e.createdAt.isBefore(cutoff)).length;
          return Scaffold(
            appBar: AppBar(
              title: Text(l.yearReviewTitle('$year')),
              actions: [
                if (review.total > 0)
                  IconButton(
                    tooltip: l.shareImage,
                    icon: const Icon(Icons.ios_share),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _ShareDialog(review: review, full: premium),
                    ),
                  ),
              ],
            ),
            body: _Body(
              review: review,
              years: years,
              onYear: (y) => setState(() => _year = y),
              premium: premium,
              hidden: hidden,
              days: days,
              freeNote: premium ? null : l.journalStatsFreeNote(days),
            ),
          );
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.review,
    required this.years,
    required this.onYear,
    required this.premium,
    required this.hidden,
    required this.days,
    this.freeNote,
  });

  final YearReview review;
  final List<int> years;
  final ValueChanged<int> onYear;
  final bool premium;
  final int hidden;
  final int days;
  final String? freeNote;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final ml = MaterialLocalizations.of(context);
    final r = review;
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 8),
          child: Text(text, style: t.titleMedium?.copyWith(color: QianColors.earth)),
        );
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [Expanded(child: Text(a, style: t.bodyLarge)), Text(b, style: t.bodyLarge)]),
        );
    final sub = t.bodyMedium?.copyWith(color: QianColors.textSub);
    return ListView(
      padding: readablePadding(context, top: 8, bottom: 40),
      children: [
        if (years.length > 1)
          Wrap(spacing: 8, children: [
            for (final y in years)
              ChoiceChip(label: Text('$y'), selected: y == r.year, onSelected: (_) => onYear(y)),
          ]),
        const SizedBox(height: 12),
        if (r.total == 0) ...[
          Text(l.yearReviewEmpty, style: t.bodyLarge),
        ] else ...[
          Text(l.journalStatsTotal(r.total), style: t.headlineSmall),
          const SizedBox(height: 4),
          Text(l.journalStatsReviewed(r.reviewed), style: sub),
          if (r.busiestMonth != null && r.total > 1) ...[
            const SizedBox(height: 4),
            Text(l.yearReviewBusiest(ml.formatMonthYear(DateTime(r.year, r.busiestMonth!))), style: sub),
          ],
          if (r.yearHexagram != null) ...[
            heading(l.yearReviewHex),
            _YearHex(hexagram: r.yearHexagram!, count: r.topHexagrams.first.count),
          ],
        ],
        if (r.sparse && r.total > 0) ...[
          const SizedBox(height: 12),
          Text(l.yearReviewFew, style: sub),
        ],
        if (freeNote != null) ...[
          const SizedBox(height: 8),
          Text(freeNote!, style: t.bodySmall?.copyWith(color: QianColors.textSub)),
        ],
        if (premium && r.total > 0) ...[
          heading(l.yearReviewMonths),
          SizedBox(height: 140, child: MonthBars(perMonth: r.perMonth)),
          if (r.topHexagrams.length > 1) ...[
            heading(l.journalStatsTopHex),
            for (final h in r.topHexagrams)
              row(l.hexFullName(HexagramTable.byNumber(h.hexagram)), l.journalStatsTimes(h.count)),
          ],
          heading(l.journalStatsTypes),
          for (final c in JournalEntry.categories)
            if (r.byCategory[c] != null) row(journalCategoryLabel(l, c), l.journalStatsTimes(r.byCategory[c]!)),
          if (r.notes.isNotEmpty) ...[
            heading(l.yearReviewNotes),
            for (final n in r.notes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    [ml.formatMediumDate(n.at), if (n.hexagram != null) l.hexFullName(HexagramTable.byNumber(n.hexagram!))]
                        .join(l.separator),
                    style: t.bodySmall?.copyWith(color: QianColors.textSub),
                  ),
                  const SizedBox(height: 2),
                  Text(n.text, maxLines: 4, overflow: TextOverflow.ellipsis, style: t.bodyLarge),
                ]),
              ),
          ],
        ],
        if (!premium) ...[
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.yearReviewLockedTitle, style: t.titleMedium),
                const SizedBox(height: 6),
                if (hidden > 0) ...[
                  Text(l.journalLockedTitle(hidden, days), style: t.bodyMedium),
                  const SizedBox(height: 4),
                ],
                Text(l.yearReviewLockedBody, style: sub),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => openPaywall(context, source: 'year_review'),
                  child: Text(l.yearReviewUnlock),
                ),
              ]),
            ),
          ),
        ],
      ],
    );
  }
}

class _YearHex extends StatelessWidget {
  const _YearHex({required this.hexagram, required this.count, this.large = false});

  final int hexagram;
  final int count;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final info = HexagramTable.byNumber(hexagram);
    return Row(children: [
      HexagramGlyph(lines: info.lines, width: large ? 56 : 44),
      const SizedBox(width: 16),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.hexFullName(info), style: large ? t.headlineSmall : t.titleLarge),
          Text(l.journalStatsTimes(count), style: t.bodyMedium?.copyWith(color: QianColors.textSub)),
        ]),
      ),
    ]);
  }
}

/// 1～12 月卦數長條圖（月份用數字，各語言通用）。
class MonthBars extends StatelessWidget {
  const MonthBars({super.key, required this.perMonth});

  final List<int> perMonth;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final max = perMonth.fold<int>(0, (a, b) => b > a ? b : a);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 0; i < 12; i++)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (perMonth[i] > 0)
                Text('${perMonth[i]}', style: t.labelSmall?.copyWith(color: QianColors.textSub)),
              const SizedBox(height: 2),
              Flexible(
                child: FractionallySizedBox(
                  heightFactor: max == 0 ? 0 : (perMonth[i] / max).clamp(0.04, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: perMonth[i] == 0 ? QianColors.mountain.withValues(alpha: 0.3) : QianColors.earth,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text('${i + 1}', style: t.labelSmall?.copyWith(color: QianColors.textSub)),
            ]),
          ),
        ),
    ]);
  }
}

class _ShareDialog extends StatefulWidget {
  const _ShareDialog({required this.review, required this.full});

  final YearReview review;
  final bool full;

  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  final _card = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _busy = true);
    try {
      final boundary = _card.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await boundary.toImage(pixelRatio: 3);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final file = File('${(await getTemporaryDirectory()).path}/qiangua_year_${widget.review.year}.png');
      await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: l.yearReviewShareText('${widget.review.year}', storeUrl),
        sharePositionOrigin: origin,
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.shareFailed)));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      content: SizedBox(
        width: 300,
        child: FittedBox(
          child: RepaintBoundary(key: _card, child: YearReviewCard(review: widget.review, full: widget.full)),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l.cancel)),
        FilledButton.icon(
          onPressed: _busy ? null : _share,
          icon: const Icon(Icons.ios_share, size: 18),
          label: Text(l.shareImage),
        ),
      ],
    );
  }
}

/// 分享用的年度回顧卡（固定 360×640 邏輯像素，輸出 3 倍＝1080×1920）。
/// 只放年份、卦數、年度之卦；[full]（會員）再加前三名與各月長條。不放問題與回顧文字。
class YearReviewCard extends StatelessWidget {
  const YearReviewCard({super.key, required this.review, required this.full});

  final YearReview review;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final r = review;
    return Container(
      width: 360,
      height: 640,
      color: QianColors.ink,
      padding: const EdgeInsets.fromLTRB(28, 36, 28, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.yearReviewTitle('${r.year}'),
            textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(color: QianColors.earth)),
        const SizedBox(height: 8),
        Text(l.journalStatsTotal(r.total), textAlign: TextAlign.center, style: t.titleMedium),
        const SizedBox(height: 28),
        if (r.yearHexagram != null) ...[
          Text(l.yearReviewHex, textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: QianColors.textSub)),
          const SizedBox(height: 12),
          Center(child: HexagramGlyph(lines: HexagramTable.byNumber(r.yearHexagram!).lines, width: 72)),
          const SizedBox(height: 12),
          Text(l.hexFullName(HexagramTable.byNumber(r.yearHexagram!)),
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleLarge),
        ],
        if (full) ...[
          const SizedBox(height: 20),
          for (final h in r.topHexagrams.skip(1).take(2))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('${l.hexFullName(HexagramTable.byNumber(h.hexagram))}${l.separator}${l.journalStatsTimes(h.count)}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium?.copyWith(color: QianColors.textSub)),
            ),
          const Spacer(),
          SizedBox(height: 110, child: MonthBars(perMonth: r.perMonth)),
        ] else
          const Spacer(),
        const SizedBox(height: 16),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('${l.appTitle}${l.separator}${l.appSubtitle}',
              maxLines: 1, style: t.bodySmall?.copyWith(color: QianColors.earth)),
        ),
      ]),
    );
  }
}
