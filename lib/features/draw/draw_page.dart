import 'package:flutter/material.dart';

import '../../app/feature_registry.dart';
import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/iching/cast_result.dart';
import '../../core/iching/divination_method.dart';
import '../../core/iching/hexagram_table.dart';
import '../../l10n/l10n.dart';
import '../../reading/reading_page.dart';
import '../../shared/widgets/adaptive_layout.dart';
import '../../shared/widgets/card_back.dart';
import '../../shared/widgets/card_face.dart';
import '../../shared/widgets/flip_card.dart';
import '../../shared/premium/ad_banner.dart';
import '../../shared/premium/cast_gate.dart';
import '../../core/topics/question_topic.dart';
import '../../shared/widgets/question_dialog.dart';

/// 簡單抽卡：靜心 → 點牌翻開 → 看解讀。
class DrawPage extends StatefulWidget {
  const DrawPage({super.key});

  @override
  State<DrawPage> createState() => _DrawPageState();
}

class _DrawPageState extends State<DrawPage> {
  static const _method = SimpleDraw();
  CastResult? _cast;
  String _question = '';
  QuestionTopic? _topic;

  bool _checking = false;

  /// 今天第一次免費起卦：看解讀前先播插頁（HANDOFF §2.1），只播一次。
  bool _adDue = false;

  Future<void> _draw() async {
    if (_cast != null || _checking) return;
    _checking = true;
    final pass = await ensureCanCast(context); // 免費版每日次數（HANDOFF §2.1）
    _checking = false;
    if (pass == null || !mounted) return;
    _adDue = pass.interstitial;
    setState(() => _cast = _method.cast(AppServices.of(context).random));
  }

  Future<void> _openReading(CastResult cast) async {
    if (_adDue) {
      _adDue = false;
      await pauseBeforeReading(context);
      if (!mounted) return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReadingPage(cast: cast, question: _question, topic: _topic)),
    );
  }

  void _reset() => setState(() {
        _cast = null;
        _adDue = false;
      });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cast = _cast;
    final l = context.l10n;
    final promptText = Text(
        cast == null ? l.drawPromptBefore : l.drawPromptAfter,
        style: t.bodyMedium?.copyWith(color: QianColors.textSub),
        textAlign: TextAlign.center,
      );
    // 翻牌後就不再寫想問的事（存進卦記時仍可修改）
    final links = <Widget>[
      // 想問的事與問事主題放同一列（小手機橫放時不多佔高度）
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (cast == null)
            QuestionPrompt(question: _question, onChanged: (q) => setState(() => _question = q))
          else if (_question.isNotEmpty)
            QuestionPrompt(question: _question, onChanged: (_) {}, enabled: false),
          TopicPrompt(topic: _topic, onChanged: (t) => setState(() => _topic = t), enabled: cast == null),
        ],
      ),
    ];
    final prompt = [promptText, ...links];
    final card = Center(
      child: AspectRatio(
        aspectRatio: 0.62,
        child: GestureDetector(
          onTap: _draw,
          child: Semantics(
            button: cast == null,
            label: cast == null ? l.drawFlip : null,
            child: FlipCard(
              flipped: cast != null,
              back: const CardBack(),
              front: cast == null
                  ? const SizedBox.shrink()
                  : CardFace(info: HexagramTable.byNumber(cast.primary), zoomable: true),
            ),
          ),
        ),
      ),
    );
    // 0.8.0：三枚銅錢、蓍草從首頁移到這裡（其他起卦方式），換頁後返回鍵回首頁
    final alt = activeFeatures(AppServices.of(context).flags)
        .where((f) => f.placement == FeaturePlacement.altCast && f.builder != null)
        .toList();
    final buttons = [
      if (cast == null) ...[
        FilledButton(onPressed: _draw, child: Text(l.drawFlip)),
        if (alt.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(l.drawOtherMethods, style: t.bodySmall?.copyWith(color: QianColors.textSub)),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (final f in alt)
                TextButton(
                  onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: f.builder!)),
                  child: Text(f.label(l)),
                ),
            ],
          ),
        ],
      ] else ...[
        FilledButton(
          onPressed: () => _openReading(cast),
          child: Text(l.viewReading),
        ),
        TextButton(onPressed: _reset, child: Text(l.drawAgain)),
      ],
    ];
    return Scaffold(
      appBar: AppBar(), // 首頁按鈕已寫「抽一卦」，這裡不再重複標題
      bottomNavigationBar: const AdBanner(), // 起卦前畫面的橫幅（HANDOFF §2.1）
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => isShortWide(box.biggest)
              // 手機橫放：牌在左、文字與按鈕在右
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(32, 8, 32, 16),
                  child: Row(
                    children: [
                      Expanded(child: card),
                      const SizedBox(width: 32),
                      SizedBox(
                        width: 320,
                        child: Center(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              // 小手機橫放高度不夠：主按鈕排在想問的事／主題前面，免得被擠出畫面
                              children: [promptText, const SizedBox(height: 12), buttons.first, ...links, ...buttons.skip(1)],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
                  child: Column(
                    children: [
                      ...prompt,
                      const SizedBox(height: 8),
                      Expanded(child: card),
                      const SizedBox(height: 24),
                      ...buttons,
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
