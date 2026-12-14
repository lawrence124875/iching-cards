import 'package:flutter_test/flutter_test.dart';
import 'package:iching_cards/core/events/event_bus.dart';
import 'package:iching_cards/core/monetization/cast_quota.dart';
import 'package:iching_cards/core/monetization/free_limits.dart';
import 'package:iching_cards/core/monetization/onboard_trial.dart';
import 'package:iching_cards/core/monetization/premium_service.dart';
import 'package:iching_cards/core/telemetry/analytics_listener.dart';
import 'package:iching_cards/shared/premium/onboard_trial_sheet.dart';

/// 新使用者免費試用面板（0.15.0）：只給新使用者、第一次解讀之後、一輩子一次。
void main() {
  late EventBus events;
  late MemoryQuotaStorage storage;
  late OnboardTrial trial;

  setUp(() {
    events = EventBus();
    storage = MemoryQuotaStorage();
    trial = OnboardTrial(events: events, storage: storage);
  });

  Future<void> emit(AppEvent e) async {
    events.emit(e);
    await Future<void>.delayed(Duration.zero);
    await trial.flush();
  }

  test('due：起過第一卦且看到解讀、還沒顯示過才到期', () {
    expect(OnboardTrial.due(const {}), isFalse);
    expect(OnboardTrial.due(const {'armed': true}), isFalse);
    expect(OnboardTrial.due(const {'armed': true, 'read': true}), isTrue);
    expect(OnboardTrial.due(const {'armed': true, 'read': true, 'done': true}), isFalse);
  });

  test('第一次起卦 → 看到解讀 → 到期；claim 只成功一次，重開 App 也不再顯示', () async {
    await emit(const FirstCast());
    expect(await trial.pending(), isFalse); // 解讀還沒出現（插頁、翻牌中）
    await emit(const ReadingShown(methodId: 'draw', primary: 15));
    expect(await trial.pending(), isTrue);
    final results = await Future.wait([trial.claim(), trial.claim()]);
    expect(results.where((r) => r), hasLength(1));
    expect(await trial.pending(), isFalse);
    // 重開 App（同一份存檔）
    final again = OnboardTrial(events: EventBus(), storage: storage);
    expect(await again.pending(), isFalse);
    expect(await again.claim(), isFalse);
  });

  test('升級上來的舊使用者（沒有 FirstCast）看解讀也不會到期', () async {
    await emit(const ReadingShown(methodId: 'coins', primary: 1));
    await emit(const ReadingShown(methodId: 'coins', primary: 2));
    expect(await trial.pending(), isFalse);
  });

  test('已經看過付費牆、或已是會員（skip）就不再顯示', () async {
    await emit(const FirstCast());
    await emit(const PaywallShown(source: 'menu'));
    await emit(const ReadingShown(methodId: 'draw', primary: 15));
    expect(await trial.pending(), isFalse);

    final other = OnboardTrial(events: events, storage: MemoryQuotaStorage());
    await other.skip();
    await emit(const FirstCast());
    await emit(const ReadingShown(methodId: 'draw', primary: 15));
    await other.flush();
    expect(await other.pending(), isFalse);
  });

  test('遠端開關 qg_onboard_trial：預設開，0 關閉，其他值不合理用預設', () {
    expect(FreeLimits.remoteDefaults['qg_onboard_trial'], 1);
    expect(FreeLimits.from((k, d) => d).onboardTrial, isTrue);
    expect(FreeLimits.from((k, d) => k == 'qg_onboard_trial' ? 0 : d).onboardTrial, isFalse);
    expect(FreeLimits.from((k, d) => k == 'qg_onboard_trial' ? 5 : d).onboardTrial, isTrue);
  });

  test('試用天數：優先年繳；都沒有試用回傳 null（改顯示升級會員）', () {
    const monthly = SubscriptionPlan(period: PlanPeriod.monthly, price: r'$3');
    const yearly = SubscriptionPlan(period: PlanPeriod.yearly, price: r'$20', trialDays: 7);
    expect(trialDaysOf(const [monthly, yearly]), 7);
    expect(trialDaysOf(const [monthly]), isNull);
    expect(trialDaysOf(const []), isNull);
  });

  test('統計事件：qg_onboard_trial_ 開頭', () {
    final shown = AnalyticsListener.describe(const OnboardTrialShown(trialDays: 7))!;
    expect(shown.$1, 'qg_onboard_trial_shown');
    expect(shown.$2, {'trial_days': 7});
    expect(AnalyticsListener.describe(const OnboardTrialTapped())!.$1, 'qg_onboard_trial_tap');
    expect(AnalyticsListener.describe(const OnboardTrialDismissed())!.$1, 'qg_onboard_trial_dismiss');
  });
}
