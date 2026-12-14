import 'dart:math';

import 'package:flutter/widgets.dart';

import '../core/audio/audio_playback.dart';
import '../core/audio/just_audio_playback.dart';
import '../core/audio/screen_awake.dart';
import '../core/content/asset_content_source.dart';
import '../core/content/content_source.dart';
import '../core/events/event_bus.dart';
import '../core/feedback/feedback_sender.dart';
import '../core/journal/file_journal_store.dart';
import '../core/onboarding/intro_store.dart';
import '../core/monetization/ad_service.dart';
import '../core/monetization/cast_quota.dart';
import '../core/monetization/journal_bonus.dart';
import '../core/monetization/onboard_trial.dart';
import '../core/monetization/free_limits.dart';
import '../core/monetization/premium_service.dart';
import '../core/daily/daily_hexagram.dart';
import '../core/journal/journal_store.dart';
import '../core/appearance/theme_pref.dart';
import '../core/guying/guying.dart';
import '../core/learn/quiz_progress.dart';
import '../core/iching/focus_rule.dart';
import '../core/reminders/daily_reminder.dart';
import '../core/reminders/local_notification_reminders.dart';
import '../core/reminders/reminder_service.dart';
import '../core/soundscape/soundscape_files.dart';
import '../core/telemetry/analytics.dart';
import '../core/telemetry/remote_flags.dart';
import '../core/telemetry/usage_sharing.dart';
import '../core/updates/app_updates.dart';
import '../core/updates/play_app_updates.dart';
import '../l10n/l10n.dart';

/// App 共用服務。換實作（內容來源、變爻規則…）只改 Services.standard()。
class Services {
  Services({
    required this.content,
    required this.events,
    required this.focusRule,
    required this.random,
    required this.reminders,
    this.journal,
    this.dailyStore,
    this.breath,
    this.intro,
    this.analytics = const NoopAnalytics(),
    this.flags = const DefaultRemoteFlags(),
    this.usage,
    this.feedback,
    this.updates = const NoAppUpdates(),
    PremiumService? premium,
    AdService? ads,
    FreeLimits? limits,
    CastQuota? quota,
    CastQuota? meihuaQuota,
    JournalBonus? journalBonus,
    DailyHexagramStore? dailyHexagram,
    QuizProgress? quiz,
    GuyingPref? guying,
    ThemePref? theme,
    OnboardTrial? onboardTrial,
  })  : journalBonus = journalBonus ?? JournalBonus(),
        onboardTrial = onboardTrial ?? OnboardTrial(events: events),
        guying = guying ?? GuyingPref(),
        theme = theme ?? ThemePref(),
        dailyHexagram = dailyHexagram ?? DailyHexagramStore(),
        quiz = quiz ?? QuizProgress(),
        premium = premium ?? FreePremium(),
        ads = ads ?? NoAds(),
        limits = limits ?? const FreeLimits(),
        quota = quota ?? CastQuota(limits: limits ?? const FreeLimits(), storage: MemoryQuotaStorage()),
        meihuaQuota =
            meihuaQuota ?? CastQuota(limits: (limits ?? const FreeLimits()).meihua, storage: MemoryQuotaStorage());

  /// [analytics]、[flags]：main.dart 以 Firebase 初始化後傳入（§18）；不傳＝不統計、功能全開。
  factory Services.standard({
    Analytics analytics = const NoopAnalytics(),
    RemoteFlags flags = const DefaultRemoteFlags(),
    PremiumService? premium,
    AdService? ads,
    FreeLimits limits = const FreeLimits(),
    UsageSharing? usage,
    FeedbackSender? feedback,
  }) {
    final reminders = LocalNotificationReminders(
      channelName: () => L10n.current.reminderChannelName,
      channelDescription: () => L10n.current.reminderChannelDescription,
      dailyChannelName: () => L10n.current.dailyReminderChannelName,
      dailyChannelDescription: () => L10n.current.dailyReminderChannelDescription,
    );
    final events = EventBus();
    return Services(
      content: AssetContentSource(folder: () => L10n.contentFolder),
      events: events,
      focusRule: const ZhuXiFocusRule(),
      random: Random.secure(),
      reminders: reminders,
      journal: FileJournalStore(),
      dailyStore: FileDailyReminderStore(),
      intro: FileIntroStore(),
      breath: BreathServices(
        files: CachedSoundscapeFiles(),
        playback: JustAudioPlayback(),
        screenAwake: WakelockScreenAwake(),
      ),
      analytics: analytics,
      flags: flags,
      usage: usage,
      feedback: feedback,
      updates: const PlayAppUpdates(),
      premium: premium,
      ads: ads,
      limits: limits,
      quota: CastQuota(limits: limits),
      meihuaQuota: CastQuota(limits: limits.meihua, storage: FileQuotaStorage(fileName: 'meihua_quota.json')),
      journalBonus: JournalBonus(storage: FileQuotaStorage(fileName: 'journal_bonus.json')),
      dailyHexagram: DailyHexagramStore(storage: FileQuotaStorage(fileName: 'daily_hexagram.json')),
      quiz: QuizProgress(storage: FileQuotaStorage(fileName: 'hexagram_quiz.json')),
      guying: GuyingPref(storage: FileQuotaStorage(fileName: 'guying.json')),
      theme: ThemePref(storage: FileQuotaStorage(fileName: 'theme.json')),
      onboardTrial: OnboardTrial(events: events, storage: FileQuotaStorage(fileName: 'onboard_trial.json')),
    );
  }

  /// 「顯示古圖（斷易天機）」開關，預設關閉。
  final GuyingPref guying;

  /// 外觀：跟隨系統／淺色／深色（0.11.0）。
  final ThemePref theme;

  final ContentSource content;
  final EventBus events;
  final FocusRule focusRule;
  final Random random;
  final ReminderService reminders;

  /// 卦記；為 null 時（拔除卦記功能）解讀頁不顯示「記下這一卦」。
  final JournalStore? journal;

  /// 每日一卦提醒的設定；為 null 時（測試）不排提醒、選單不顯示。
  final DailyReminderStore? dailyStore;

  DailyReminder? get dailyReminder {
    final store = dailyStore;
    return store == null ? null : DailyReminder(reminders: reminders, store: store);
  }

  /// 呼吸音景；為 null 時練習頁直接提供無聲引導。拔除功能請移出註冊表。
  final BreathServices? breath;

  /// 功能介紹是否看過；null＝不自動顯示（測試）。
  final IntroStore? intro;

  /// 使用統計（只由 AnalyticsListener 從事件匯流排轉送，畫面不直接呼叫）。
  final Analytics analytics;

  /// 遠端開關（Firebase Remote Config，§18）。
  final RemoteFlags flags;

  /// 「分享匿名使用統計與當機報告」開關（§18.4）；null＝選單不顯示（測試、沒有 Firebase）。
  final UsageSharing? usage;

  /// 意見回饋（Firestore `qg_feedback`）；null＝選單不顯示（測試、Firebase 沒初始化）。
  final FeedbackSender? feedback;

  /// App 更新提示（Google Play In-App Updates）；不傳＝不檢查（測試）。
  final AppUpdates updates;

  /// 訂閱（§23）。不傳＝永遠免費版、不能購買。
  final PremiumService premium;

  /// 廣告（§23）。不傳＝沒有廣告。訂閱戶由 main.dart 關掉（ads.enabled = false）。
  final AdService ads;

  /// 免費版限制（§23.1，可由 Remote Config 調整）。
  final FreeLimits limits;

  /// 每日起卦次數。
  final CastQuota quota;

  /// 梅花易數的每日額度（與 [quota] 分開算）。
  final CastQuota meihuaQuota;

  /// 免費卦記看廣告多存的名額。
  final JournalBonus journalBonus;

  /// 今日一卦（不計入每日起卦次數，0.9.0）。
  final DailyHexagramStore dailyHexagram;

  /// 認卦練習進度（0.9.0）。
  final QuizProgress quiz;

  /// 新使用者免費試用面板（第一次解讀後回到首頁時顯示一次，0.15.0）。
  final OnboardTrial onboardTrial;

  bool get isPremium => premium.isPremium.value;
}

/// 呼吸音景用到的服務（REFERENCE §14）。
class BreathServices {
  BreathServices({required this.files, required this.playback, required this.screenAwake});

  final SoundscapeFiles files;

  /// 全 App 共用一個播放器（背景播放套件只支援單一播放器）；練習結束時 stop()。
  final AudioPlayback playback;
  final ScreenAwake screenAwake;
}

class AppServices extends InheritedWidget {
  const AppServices({super.key, required this.services, required super.child});

  final Services services;

  static Services of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppServices>()!.services;

  @override
  bool updateShouldNotify(AppServices oldWidget) => services != oldWidget.services;
}
