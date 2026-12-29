import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/content/lessons.dart';
import '../../core/iching/hexagram_relations.dart';
import '../../core/iching/hexagram_table.dart';
import '../../l10n/l10n.dart';
import '../../reading/detail_page.dart';
import '../../reading/section.dart';
import '../../shared/premium/paywall_page.dart';
import '../../shared/widgets/hexagram_glyph.dart';
import '../learn/lesson_course.dart';
import '../learn/lesson_page.dart';

/// 易經課程裡第 6 課「讀象（二）：互卦、錯卦、綜卦」（會員課程）。
const relationsLessonId = 6;

/// 卦頁的「卦與卦的關係」：互卦、錯卦、綜卦，點了跳到該卦；底下連到課程第 6 課（未訂閱開訂閱頁）。
class RelationsSection extends StatelessWidget {
  const RelationsSection({super.key, required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final zong = HexagramRelations.zong(number);
    return Section(
      title: l.relationsTitle,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _RelationTile(self: number, target: HexagramRelations.hu(number), label: l.relationHu, desc: l.relationHuDesc),
        _RelationTile(self: number, target: HexagramRelations.cuo(number), label: l.relationCuo, desc: l.relationCuoDesc),
        _RelationTile(
            self: number,
            target: zong,
            label: l.relationZong,
            desc: zong == number ? l.relationZongSelfDesc : l.relationZongDesc),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.school_outlined, size: 18),
            label: Text(l.relationsLesson, style: t.labelLarge),
            onPressed: () => _openLesson(context),
          ),
        ),
      ]),
    );
  }

  Future<void> _openLesson(BuildContext context) async {
    final premium = AppServices.of(context).premium.isPremium.value;
    if (!premium && !lessonIsFree(relationsLessonId)) {
      if (!await openPaywall(context, source: 'relations', note: context.l10n.learnPaywallNote)) return;
    }
    if (!context.mounted) return;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => LessonPage(id: relationsLessonId, course: ichingCourse)));
  }
}

class _RelationTile extends StatelessWidget {
  const _RelationTile({required this.self, required this.target, required this.label, required this.desc});

  final int self;
  final int target;
  final String label;
  final String desc;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final info = HexagramTable.byNumber(target);
    final same = target == self;
    final name = same ? '${l.hexName(info)}${l.separator}${l.relationSame}' : l.hexFullName(info);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        // 與本卦相同就不跳頁（已經在這一卦）。
        onTap: same
            ? null
            : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DetailPage(number: target))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            HexagramGlyph(lines: info.lines, width: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$label${l.separator}$name', style: t.titleSmall),
                const SizedBox(height: 4),
                Text(desc, style: t.bodySmall?.copyWith(color: QianColors.textSub)),
              ]),
            ),
            if (!same) Icon(Icons.chevron_right, color: QianColors.textSub),
          ]),
        ),
      ),
    );
  }
}
