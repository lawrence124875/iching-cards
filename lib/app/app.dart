import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/events/event_bus.dart';
import '../features/daily/home_widget_sync.dart';
import '../l10n/l10n.dart';
import '../features/intro/intro_page.dart';
import 'feature_registry.dart';
import '../shared/widgets/update_prompt.dart';
import 'home_page.dart';
import 'services.dart';
import 'theme.dart';

class IchingApp extends StatefulWidget {
  const IchingApp({super.key});

  @override
  State<IchingApp> createState() => _IchingAppState();
}

class _IchingAppState extends State<IchingApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<String>? _taps;
  StreamSubscription<ReadingShown>? _readings;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// 跟隨系統時，系統切換深淺色要跟著換。
  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  /// 依外觀設定與系統亮度決定深淺色（QianColors.dark）；有變就換系統列圖示並整棵樹重建。
  void _applyBrightness(ThemeMode mode) {
    final dark = switch (mode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
    };
    if (dark == QianColors.dark) return;
    QianColors.dark = dark;
    SystemChrome.setSystemUIOverlayStyle(qianSystemBars);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) rebuildForTheme(context as Element);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_taps != null) return;
    final services = AppServices.of(context);
    final reminders = services.reminders;
    _taps = reminders.taps.listen(_open);
    // 看到解讀＝今天起過卦：每日一卦提醒改從明天開始
    // 第一次看到解讀時才請求通知權限（啟動時不請求，避免英文 App v9～10 的啟動當機）
    _readings = services.events.on<ReadingShown>().listen((_) => _refreshDaily(services, allowAsk: true));
    HomeWidgetSync.listen(_open); // App 執行中點桌面小工具
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final p = reminders.takeLaunchPayload() ?? await HomeWidgetSync.takeLaunch();
      if (p != null) {
        _open(p);
      } else {
        // 首次開啟顯示三頁核心介紹（從通知打開時不打斷）
        final intro = services.intro;
        final nav = _navigatorKey.currentState;
        if (intro != null && nav != null && !await intro.seen()) await showIntro(nav);
      }
      // 介紹看完才排每日一卦提醒（預設開啟）；啟動時不請求權限，已允許就照常排
      await _refreshDaily(services);
      await HomeWidgetSync.push(services);
    });
  }

  /// 回到 App 時更新桌面小工具（換日、換語言後保持一致）。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) HomeWidgetSync.push(AppServices.of(context));
  }

  Future<void> _refreshDaily(Services services, {bool allowAsk = false}) async {
    final daily = services.dailyReminder;
    if (daily == null) return;
    await daily.refresh(castToday: await services.quota.castToday(), message: L10n.current.dailyMessage, allowAsk: allowAsk);
  }

  /// 通知帶來的 payload 交給認得它的功能（例如卦記開啟該筆紀錄）。
  void _open(String payload) {
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    for (final f in registeredFeatures) {
      if (f.openPayload?.call(nav, payload) ?? false) return;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _taps?.cancel();
    _readings?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppServices.of(context).theme.mode,
      builder: (context, mode, _) {
        _applyBrightness(mode);
        return _app();
      },
    );
  }

  Widget _app() {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [homeRouteObserver], // 回到首頁時通知 HomePage（新使用者免費試用面板）
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      // 介面語言（REFERENCE §16）：只開放內容已完整翻譯的語言（AppLanguages.enabled），
      // 依手機語言設定選擇；同步給 L10n.language，讓通知等沒有 context 的地方用同一語言。
      supportedLocales: [for (final l in AppLanguages.enabled) l.locale],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeListResolutionCallback: (locales, _) {
        final lang = AppLanguages.resolve(locales ?? const []);
        L10n.language = lang;
        return lang.locale;
      },
      theme: buildTheme(),
      // 字族依介面語言（日文用思源 JP，REFERENCE §15）：Localizations 決定語言後才知道，所以在 builder 換主題。
      builder: (context, child) {
        final fonts = AppFonts.forLanguage(Localizations.localeOf(context).languageCode);
        AppFonts.current = fonts;
        // 底部系統導覽列（三鍵列、手勢條）：所有頁面、對話框、底部面板都停在它上方，不畫在它後面。
        // 頁面各自留邊容易漏（2026-10-10 實機：首頁、解讀、音景底部被三鍵列蓋住），所以在這裡統一處理；
        // SafeArea 會把底部高度從下層的 MediaQuery 拿掉，各頁的 SafeArea／readablePadding 不會重複留白。
        // 頂端狀態列維持無邊框（AppBar 自己處理）；鍵盤開啟時底部高度由 viewInsets 處理。
        return Theme(
          data: buildTheme(fonts),
          child: ColoredBox(
            color: QianColors.ink,
            child: SafeArea(top: false, left: false, right: false, child: child!),
          ),
        );
      },
      home: const UpdatePrompt(child: HomePage()), // 開 App 時提示 Play 有新版（HANDOFF §2）
    );
  }
}
