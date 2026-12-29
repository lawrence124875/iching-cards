import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/topics/question_topic.dart';
import '../../l10n/l10n.dart';

/// 寫下或修改「想問的事」。回傳 null 表示取消；空字串表示清除。
/// [title] 省略時為「想問的事」。
Future<String?> askQuestion(BuildContext context, {String initial = '', String? title}) {
  final l = context.l10n;
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title ?? l.questionTitle),
      content: TextField(
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        controller: controller,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        maxLength: 200,
        decoration: InputDecoration(hintText: l.questionHint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        TextButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(l.ok)),
      ],
    ),
  ).whenComplete(controller.dispose);
}

/// 起卦前的「想問的事」入口：未填時是一個小連結，填了就顯示內容（點擊可修改）。
class QuestionPrompt extends StatelessWidget {
  const QuestionPrompt({super.key, required this.question, required this.onChanged, this.enabled = true});

  final String question;
  final ValueChanged<String> onChanged;
  final bool enabled;

  Future<void> _edit(BuildContext context) async {
    final q = await askQuestion(context, initial: question);
    if (q != null) onChanged(q);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // 0.1.0+19 使用者回饋：連結原本是按鈕字（16、字重 500、字距 2），比頁面上方提示語還大、字體也不一致。
    // 改成與提示語同一套黑體一般字重，字級小一號（提示語 15.5 → 13.5），顏色同提示語。
    final small = t.bodyMedium?.copyWith(fontSize: 13.5, height: 1.4, letterSpacing: tracking(0.5), color: QianColors.textSub);
    if (question.isEmpty) {
      if (!enabled) return const SizedBox.shrink();
      return TextButton.icon(
        onPressed: () => _edit(context),
        style: TextButton.styleFrom(textStyle: small, iconColor: QianColors.textSub),
        icon: const Icon(Icons.edit_note, size: 17),
        label: Text(context.l10n.questionPromptLink),
      );
    }
    return InkWell(
      onTap: enabled ? () => _edit(context) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Text(context.l10n.questionShown(question),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: small?.copyWith(color: QianColors.text)),
      ),
    );
  }
}

/// 問事主題的顯示名稱。
String topicName(AppLocalizations l, QuestionTopic t) => switch (t) {
      QuestionTopic.love => l.topicLove,
      QuestionTopic.career => l.topicCareer,
      QuestionTopic.wealth => l.topicWealth,
      QuestionTopic.health => l.topicHealth,
      QuestionTopic.study => l.topicStudy,
      QuestionTopic.decision => l.topicDecision,
    };

/// 選問事主題的底部選單。回傳 null 表示取消；選「不指定」回傳 (null,)。
Future<(QuestionTopic?,)?> pickTopic(BuildContext context, QuestionTopic? current) {
  final l = context.l10n;
  return showModalBottomSheet<(QuestionTopic?,)>(
    context: context,
    backgroundColor: QianColors.inkCard,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.topicSheetTitle, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(l.topicSheetNote, style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in QuestionTopic.values)
                  ChoiceChip(
                    label: Text(topicName(l, t)),
                    selected: current == t,
                    onSelected: (_) => Navigator.pop(context, (t,)),
                  ),
                ChoiceChip(
                  label: Text(l.topicNone),
                  selected: current == null,
                  onSelected: (_) => Navigator.pop(context, (null,)),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// 起卦前的「問事主題」入口（選填，可略過）：未選時是小連結，選了顯示「主題：X」（點擊可改）。
class TopicPrompt extends StatelessWidget {
  const TopicPrompt({super.key, required this.topic, required this.onChanged, this.enabled = true});

  final QuestionTopic? topic;
  final ValueChanged<QuestionTopic?> onChanged;
  final bool enabled;

  Future<void> _edit(BuildContext context) async {
    final r = await pickTopic(context, topic);
    if (r != null) onChanged(r.$1);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final small = t.bodyMedium?.copyWith(fontSize: 13.5, height: 1.4, letterSpacing: tracking(0.5), color: QianColors.textSub);
    final cur = topic;
    if (cur == null) {
      if (!enabled) return const SizedBox.shrink();
      return TextButton.icon(
        onPressed: () => _edit(context),
        style: TextButton.styleFrom(textStyle: small, iconColor: QianColors.textSub),
        icon: const Icon(Icons.label_outline, size: 17),
        label: Text(l.topicPromptLink),
      );
    }
    return InkWell(
      onTap: enabled ? () => _edit(context) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Text(l.topicShown(topicName(l, cur)),
            textAlign: TextAlign.center, style: small?.copyWith(color: QianColors.text)),
      ),
    );
  }
}
