import 'package:flutter/material.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../core/content/hexagram_content.dart';
import '../core/iching/hexagram_table.dart';
import '../features/guying/guying_section.dart';
import '../features/relations/relations_section.dart';
import '../l10n/l10n.dart';
import '../shared/widgets/adaptive_layout.dart';
import '../shared/widgets/hexagram_glyph.dart';
import 'scripture.dart';
import 'section.dart';

/// 詳細頁：卦辭、彖傳、大象傳與各爻（含用九／用六）。highlight 為本次重點爻位。
class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.number, this.highlight = const {}});

  final int number;
  final Set<int> highlight;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late final Future<HexagramContent?> _content =
      AppServices.of(context).content.hexagram(widget.number);

  @override
  Widget build(BuildContext context) {
    final info = HexagramTable.byNumber(widget.number);
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.hexFullName(info))),
      body: FutureBuilder<HexagramContent?>(
        future: _content,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final c = snap.data;
          return ListView(
            padding: readablePadding(context, top: 8, bottom: 40),
            children: [
              Center(child: HexagramGlyph(lines: info.lines, width: 64)),
              const SizedBox(height: 12),
              Text('${info.symbol}  ${l.hexFullName(info)}',
                  textAlign: TextAlign.center, style: t.headlineSmall),
              GuyingSection(number: info.number),
              if (c == null)
                Section(title: l.sectionText, child: Text(l.hexagramContentInProgress))
              else ...[
                Section(
                  title: l.sectionJudgment,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Scripture(text: c.judgment, original: c.original?.judgment ?? '', style: t.bodyLarge),
                      const SizedBox(height: 10),
                      Scripture(
                          text: c.tuan,
                          original: c.original?.tuan ?? '',
                          style: t.bodyLarge?.copyWith(fontSize: 15.5)),
                      const SizedBox(height: 10),
                      Scripture(
                          text: c.daxiang,
                          original: c.original?.daxiang ?? '',
                          style: t.bodyLarge?.copyWith(fontSize: 15.5)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                for (final line in c.lines)
                  _LineTile(
                      info: info,
                      line: line,
                      original: c.original?.line(line.position),
                      highlighted: widget.highlight.contains(line.position)),
              ],
              RelationsSection(number: info.number),
            ],
          );
        },
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.info, required this.line, required this.highlighted, this.original});

  final HexagramInfo info;
  final LineContent line;
  final bool highlighted;

  /// 漢字原文（非中文語言，REFERENCE §22）；中文為 null。
  final LineContent? original;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: QianColors.inkCard,
        border: BorderDirectional(
          start: BorderSide(color: highlighted ? QianColors.rice : QianColors.mountain, width: highlighted ? 3 : 1),
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: highlighted,
          iconColor: QianColors.earth,
          collapsedIconColor: QianColors.mountain,
          // 傳統爻名（§17）：中文經文本身以「初六：」開頭，原樣顯示；其他語言自動補上爻名。
          title: Text(l.lineHeading(info, line.position, line.text, contentName: line.name), style: t.bodyLarge?.copyWith(fontSize: 16)),
          subtitle: Text([line.stage, if (highlighted) l.sectionFocus].where((s) => s.isNotEmpty).join(l.separator),
              style: t.bodySmall),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 非中文：標題是譯文，展開後先列漢字爻辭與《小象》原文，再列《小象》譯文。
            if (original != null && original!.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text([original!.text, original!.xiaoxiang].where((s) => s.isNotEmpty).join('\n'),
                    style: t.bodySmall?.copyWith(
                        fontFamily: AppFonts.chinese.serif,
                        fontFamilyFallback: AppFonts.chinese.serifFallback,
                        color: QianColors.textSub)),
              ),
            if (line.xiaoxiang.isNotEmpty) Text(line.xiaoxiang, style: t.bodySmall?.copyWith(fontFamily: kSerif, fontFamilyFallback: kSerifFallback)),
            Section(title: l.sectionImage, child: Text(line.image)),
            Section(title: l.sectionSource, child: Text(line.source)),
            Section(title: l.sectionForYou, child: Text(line.forYou)),
          ],
        ),
      ),
    );
  }
}
