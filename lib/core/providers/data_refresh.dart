import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/services/widget_bridge.dart';
import 'package:glow_app/core/theme/app_theme.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';

/// 批量刷新所有数据模块。
///
/// 记录类的增删改都走各自的 Notifier.refresh()，那条路径是成对的。
/// 但有两类操作绕过了 Notifier，直接动数据库：
///   - 导入备份（ZIP / Excel）
///   - 清除所有数据
///
/// 它们执行完后如果不清 provider 缓存，页面会一直显示操作前的值，
/// 必须杀掉进程重启才能看到新数据。
///
/// 这里把「刷新整个世界」收在一处，改模块时只改这一个文件。
Future<void> refreshAllModules(WidgetRef ref) async {
  // 五个模块的 Notifier 各自会级联刷新数据总览的三个 provider，
  // 但 Notifier 自身的 state（今日记录）只有调用它的 refresh 才会重读。
  await Future.wait([
    ref.read(weightNotifierProvider.notifier).refresh(),
    ref.read(sleepNotifierProvider.notifier).refresh(),
    ref.read(waterNotifierProvider.notifier).refresh(),
    ref.read(mealNotifierProvider.notifier).refresh(),
    ref.read(exerciseNotifierProvider.notifier).refresh(),
  ]);

  // 兜底：Notifier 的 refresh 只覆盖了它们关心的 provider，
  // 图表页的 30 天统计、体重目标等不在其中，
  // 导入/清库后这些地方同样会停留在旧值。
  ref.invalidate(allDailySummariesProvider);
  ref.invalidate(todaySummaryProvider);
  ref.invalidate(recentSummariesProvider);
  ref.invalidate(summaryByDateProvider);

  ref.invalidate(allWeightRecordsProvider);
  ref.invalidate(todayWeightProvider);
  ref.invalidate(latestWeightProvider);
  ref.invalidate(previousWeightProvider);
  ref.invalidate(weightStatisticsProvider);
  ref.invalidate(weightByDateProvider);
  // 导入本身不改目标，但清库/恢复后目标可能随设置一并变化，
  // 统一刷新，避免「数据回来了、目标还是旧的」。
  ref.invalidate(weightGoalProvider);

  ref.invalidate(allSleepRecordsProvider);
  ref.invalidate(todaySleepProvider);
  ref.invalidate(sleepByDateProvider);
  ref.invalidate(sleepLast30DaysStatsProvider);
  ref.invalidate(sleepAchievementRateProvider);

  ref.invalidate(allWaterRecordsProvider);
  ref.invalidate(todayWaterProvider);
  ref.invalidate(waterByDateProvider);
  ref.invalidate(waterLast30DaysStatsProvider);
  ref.invalidate(waterAchievementRateProvider);

  ref.invalidate(allMealRecordsProvider);
  ref.invalidate(todayMealRecordsProvider);
  ref.invalidate(mealsByDateProvider);
  ref.invalidate(snackLast30DaysStatsProvider);
  ref.invalidate(beverageLast30DaysStatsProvider);

  ref.invalidate(allExerciseRecordsProvider);
  ref.invalidate(todayExerciseRecordsProvider);
  ref.invalidate(exercisesByDateProvider);

  // 花园与轻断食：存在 user_preferences 里，导入/清库会覆盖它们；
  // Notifier 在构造时读一次设置，不重建就还挂着旧状态。
  ref.invalidate(gardenNotifierProvider);
  ref.invalidate(fastingNotifierProvider);
  ref.invalidate(habitTargetsProvider);
  ref.invalidate(weightUnitProvider);

  // 主题与语言：同理，导入可能带来新的 theme_mode / app_locale。
  // 这两个 Notifier 也只在构造时读设置，必须一起重建。
  ref.invalidate(themeModeProvider);
  ref.invalidate(appLocaleProvider);

  // 桌面小组件直接读同一个数据库，所以它也需要被叫醒一次。
  // 导入/清库不经过任何 Notifier，漏掉这里小组件会停在旧数据上。
  await WidgetBridge.refresh();
}
