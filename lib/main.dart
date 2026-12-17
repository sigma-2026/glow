import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:glow_app/core/theme/app_theme.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/services/mock_data_service.dart';
import 'package:glow_app/core/services/date_change_service.dart';
import 'package:glow_app/core/services/background_task_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/data_refresh.dart';
import 'package:glow_app/l10n/app_localizations.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';

/// Glow - 个人健康记录应用
/// 
/// 核心理念：以用户体验为核心，打造一款设计极简美观、
/// 操作极致便捷、性能绝对流畅的个人健康记录工具。
/// 数据隐私是第一要务，所有数据本地存储，用户拥有完全控制权。
void main() async {
  // 确保 Flutter 绑定初始化
  WidgetsFlutterBinding.ensureInitialized();

  // ---- 启动路径只保留「首帧必须用到的」初始化 ----
  //
  // 原则：任何不是首帧渲染必需的等待，都推到 runApp 之后。
  // 之前这里串行 await 了四项，共 550ms 全部压在首帧之前，
  // 用户看到的是 2.5s+ 的白屏。

  if (!kIsWeb) {
    // 竖屏限制不阻塞：它只影响之后的方向变化，
    // 首帧按当前方向渲染是正确的。
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  // 先起 UI。首帧只需要主题和骨架，不需要数据。
  runApp(const ProviderScope(child: GlowApp()));

  // ---- 以下都在首帧之后，不阻塞用户看到界面 ----
  unawaited(_initializeAfterFirstFrame());
}

/// 首帧之后的后台初始化
///
/// 这些工作原本都在 runApp 之前 await，是启动慢的主因。
/// 现在改成首帧后执行，每个 provider 自己等待所需的依赖。
Future<void> _initializeAfterFirstFrame() async {
  // intl 的日期符号：intl 0.20 会一次性加载全部 locale，
  // 这里不传具体语言即可。切语言时 DateFormat 会按当前 locale 取数据。
  await initializeDateFormatting();

  if (kIsWeb) {
    if (kDebugMode) await MockDataService.initMockData();
    return;
  }

  // 数据库与文件缓存：各 provider 会按需触发，
  // 这里只是预热，让第一次读数据更快。
  //
  // 顺序很重要：先打开数据库，再读设置。
  // 设置本身存在数据库里，先读设置会多走一次
  // 「打开库 → 查询 → 缓存」的往返。
  await DatabaseService.instance.database;
  await PreferencesService.instance.init();
  await FileService.instance.initialize();
}

/// 应用根组件
class GlowApp extends ConsumerStatefulWidget {
  const GlowApp({super.key});

  @override
  ConsumerState<GlowApp> createState() => _GlowAppState();
}

class _GlowAppState extends ConsumerState<GlowApp>
    with WidgetsBindingObserver {
  StreamSubscription<BackgroundTask>? _taskSubscription;
  final GlobalKey<ScaffoldMessengerState> _rootMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    // 回到前台时补一次健康平台同步。
    //
    // Health Connect 没有推送通知，官方给的同步时机就是
    // 「App 变为活跃时 + 可选的定时任务」。这里只做前者：
    // 定时任务要 WorkManager + 额外权限，对「一天称一次体重」的场景
    // 收益很低；而且 Google 政策不允许无头访问健康数据。
    //
    // 注册观察者放在这里而不是 DateChangeService 里：后者只关心跨零点，
    // 而同步每次回前台都要跑（用户可能刚在体脂秤 App 里称完）。
    WidgetsBinding.instance.addObserver(this);

    // 冷启动不会派发 resumed 事件 —— 观察者注册时绑定已经处于 resumed，
    // 只有「从后台回来」才会有状态变化。没有下面这一次主动同步的话，
    // 用户杀进程重开只能看到上次同步的旧数据。
    //
    // 放在 addPostFrameCallback 里还不行：那个回调执行时本 State 可能尚未
    // 完成首次 build，mounted 仍为 false，同步会被静默跳过。
    // 用一次微任务延后到当前帧的构建完成之后。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Future.microtask(() {
        if (!mounted) return;
        _syncHealthIfEnabled();
      });
    });

    // 延迟初始化日期变化服务，确保 ref 可用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initDateChangeService();
    });
    // 数据被整体替换（导入备份、清除数据）时刷新全部模块。
    //
    // 监听放在这里而不是设置页里：导入是后台任务，
    // 用户完全可能在它完成前离开设置页，
    // 那时设置页的 mounted 已经为 false，刷新就会被跳过，
    // 数据又变成「杀进程才能看到」。
    _taskSubscription = BackgroundTaskService.instance.taskStream.listen(
      _onBackgroundTaskDone,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _syncHealthIfEnabled();
  }

  /// 触发一次健康平台同步（未开启时内部会直接返回）。
  ///
  /// 不 await：同步不能阻塞任何一帧，也不该让 App 启动看起来变慢。
  void _syncHealthIfEnabled() {
    if (!mounted) return;
    unawaited(
      ref.read(weightNotifierProvider.notifier).syncFromHealth(),
    );
  }

  void _onBackgroundTaskDone(BackgroundTask task) {
    if (!mounted) return;
    if (task.status == TaskStatus.completed) {
      if (task.id.startsWith('import_')) {
        refreshAllModules(ref);
      }
      _showGlobalTaskSnackBar(task, isError: false);
    } else if (task.status == TaskStatus.failed) {
      _showGlobalTaskSnackBar(task, isError: true);
    }
  }

  void _showGlobalTaskSnackBar(BackgroundTask task, {required bool isError}) {
    final messenger = _rootMessengerKey.currentState;
    if (messenger == null) return;
    final l10n = AppLocales.current;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isError ? l10n.taskFailed(task.title) : task.title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (isError && task.error != null)
                    Text(
                      task.error!,
                      style: const TextStyle(fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )
                  else if (!isError && task.result != null)
                    Text(
                      task.result!,
                      style: const TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? GlowColors.danger : GlowColors.successDeep,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: Duration(seconds: isError ? 5 : 4),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _initDateChangeService() {
    DateChangeService.instance.initialize(
      onDateChanged: _onDateChanged,
    );
  }
  
  /// 日期变化时刷新所有数据
  void _onDateChanged() {
    debugPrint('📅 检测到日期变化，刷新数据...');
    
    // 刷新各个模块的数据
    ref.read(mealNotifierProvider.notifier).refresh();
    ref.read(exerciseNotifierProvider.notifier).refresh();
    ref.read(sleepNotifierProvider.notifier).refresh();
    ref.read(waterNotifierProvider.notifier).refresh();
    ref.read(weightNotifierProvider.notifier).refresh();
    
    // 刷新数据总览与轻断食结算
    ref.invalidate(allDailySummariesProvider);
    ref.invalidate(todaySummaryProvider);
    ref.invalidate(recentSummariesProvider);
    ref.invalidate(summaryByDateProvider);
    unawaited(ref.read(fastingNotifierProvider.notifier).settleIfNeeded());
    
    // 更新当前日期 provider
    ref.read(currentDateProvider.notifier).state = DateChangeService.instance.trackedDate;
    
    // 触发日期变化事件（可用于 UI 刷新）
    ref.read(dateChangeEventProvider.notifier).state++;
  }
  
  @override
  void dispose() {
    _taskSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    DateChangeService.instance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 监听主题模式
    final themeMode = ref.watch(themeModeProvider);
    // 监听语言（null = 跟随系统）
    final appLocale = ref.watch(appLocaleProvider);
    // 品牌名不翻译：Glow 是产品名，所有语言下保持原样。
    // onGenerateTitle 用 builder 之上的 context 取文案，
    // 将来若加「系统任务栏标题」这类需要翻译的文案，在这里改。
    const title = 'Glow';
    
    // 监听日期变化事件（触发 UI 重建）
    ref.watch(dateChangeEventProvider);
    
    return MaterialApp(
      scaffoldMessengerKey: _rootMessengerKey,
      navigatorKey: glowNavigatorKey,
      title: title,
      debugShowCheckedModeBanner: false,
      
      // 主题配置
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      
      // 路由配置
      initialRoute: AppRouter.home,
      onGenerateRoute: AppRouter.generateRoute,
      
      // 本地化配置
      //
      // locale = null 表示跟随系统；用户手动选择后由 appLocaleProvider
      // 提供具体 Locale（持久化在 PreferencesService）。
      locale: appLocale,
      supportedLocales: appSupportedLocales,
      // 系统语言解析：把 zh_TW/HK/MO 映射到繁中（zh_Hant），
      // 其余按语言代码匹配；都不支持时回退英文。
      //
      // 只在「跟随系统」时生效；locale 非 null 时 Flutter 直接用该值。
      localeResolutionCallback: (systemLocale, supported) {
        if (systemLocale == null) return const Locale('en');
        return resolveAppLocale(systemLocale) ?? const Locale('en');
      },
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // builder 位于 Localizations 之下、Navigator 之上：
      // 每次构建时把当前语言的文案绑定到 AppLocales，
      // 供 AppDateUtils / ExportService 等无 context 的纯 Dart 层使用。
      builder: (context, child) {
        AppLocales.bind(AppLocalizations.of(context));
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final overlayStyle = (isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
