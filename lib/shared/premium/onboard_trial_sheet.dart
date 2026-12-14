import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/events/event_bus.dart';
import '../../core/monetization/premium_service.dart';
import '../../l10n/l10n.dart';
import 'paywall_page.dart';

/// 新使用者免費試用面板（0.15.0）：第一次起卦、看完解讀，回到首頁時跳出一次。
/// 首頁在上層頁面關閉時呼叫（`HomePage` 的 `didPopNext`），所以不會蓋在插頁廣告或解讀頁上。
/// 不到期、已是會員、不能購買、讀不到方案或遠端關閉（`qg_onboard_trial` = 0）都直接返回；
/// 讀不到方案（離線）時不記為已顯示，下次回首頁再試。
Future<void> maybeShowOnboardTrial(BuildContext context) async {
  final s = AppServices.of(context);
  final trial = s.onboardTrial;
  if (!s.limits.onboardTrial || !s.premium.canPurchase) return;
  if (!await trial.pending()) return;
  if (s.isPremium) {
    await trial.skip();
    return;
  }
  List<SubscriptionPlan> plans;
  try {
    plans = await s.premium.plans().timeout(const Duration(seconds: 4));
  } catch (_) {
    return;
  }
  // 等方案時使用者可能又開了別的頁：首頁不在最上層就下次再說
  if (!context.mounted) return;
  if (plans.isEmpty || s.isPremium || ModalRoute.isCurrentOf(context) == false) return;
  if (!await trial.claim()) return; // 先存「已顯示」，之後永遠不再出現
  if (!context.mounted) return;
  final days = trialDaysOf(plans);
  s.events.emit(OnboardTrialShown(trialDays: days ?? 0));
  final go = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true, // 手機橫放時面板矮，內容改可捲動
    builder: (_) => OnboardTrialSheet(trialDays: days),
  );
  if (go != true) {
    s.events.emit(const OnboardTrialDismissed());
    return;
  }
  s.events.emit(const OnboardTrialTapped());
  if (context.mounted) await openPaywall(context, source: 'onboard_trial');
}

/// 面板上顯示的試用天數：優先年繳（目前只有年繳有試用），沒有就看其他方案；都沒有回傳 null。
int? trialDaysOf(List<SubscriptionPlan> plans) {
  for (final p in [...plans.where((p) => p.period == PlanPeriod.yearly), ...plans]) {
    if (p.trialDays case final d?) return d;
  }
  return null;
}

/// 面板本體：標題（免費試用 N 天／升級會員）、三個會員好處、可隨時取消（有試用才顯示）、查看方案／先不用。
/// 按「查看方案」回傳 true。
class OnboardTrialSheet extends StatelessWidget {
  const OnboardTrialSheet({super.key, this.trialDays});

  /// 試用天數；null＝這位使用者沒有試用（用過或商店沒提供），改用「升級會員」中性文案。
  final int? trialDays;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final days = trialDays;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(days != null ? l.onboardTrialTitle(days) : l.onboardUpgradeTitle,
                style: t.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(l.onboardTrialIntro, style: t.bodyMedium, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            for (final b in [l.premiumBenefitNoAds, l.premiumBenefitCasts, l.premiumBenefitJournal])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Icon(Icons.check, size: 18, color: QianColors.earth),
                  const SizedBox(width: 12),
                  Expanded(child: Text(b, style: t.bodyMedium)),
                ]),
              ),
            if (days != null) ...[
              const SizedBox(height: 4),
              Text(l.planTrialNote,
                  style: t.bodySmall?.copyWith(color: QianColors.textSub), textAlign: TextAlign.center),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.onboardTrialSeePlans)),
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.onboardTrialLater)),
          ],
        ),
      ),
    );
  }
}
