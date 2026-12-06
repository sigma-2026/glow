import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';

/// 目标达成率图表
class AchievementRateChart extends ConsumerStatefulWidget {
  const AchievementRateChart({super.key});

  @override
  ConsumerState<AchievementRateChart> createState() => _AchievementRateChartState();
}

class _AchievementRateChartState extends ConsumerState<AchievementRateChart> {
  double _sleepTargetHour = PreferencesService.defaultSleepTargetHour;
  double _waterTargetLiters = PreferencesService.defaultWaterTargetLiters;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    await PreferencesService.instance.init();
    if (mounted) {
      setState(() {
        _sleepTargetHour = PreferencesService.instance.getSleepTargetHour();
        _waterTargetLiters = PreferencesService.instance.getWaterTargetLiters();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final sleepStats = ref.watch(sleepLast30DaysStatsProvider);
    final waterStats = ref.watch(waterLast30DaysStatsProvider);
    final snackStats = ref.watch(snackLast30DaysStatsProvider);
    final beverageStats = ref.watch(beverageLast30DaysStatsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 说明卡片
          Card(
            color: colorScheme.primaryContainer.withOpacity(0.3),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.l10n.chartsLast30Intro,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          
          // 睡眠达成率
          Text(
            context.l10n
                .chartsAchievementRate(_formatSleepTarget(_sleepTargetHour)),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          sleepStats.when(
            data: (stats) => _buildPieChart(
              context,
              achieved: stats['achieved'] ?? 0,
              notAchieved: stats['notAchieved'] ?? 0,
              noRecord: stats['noRecord'] ?? 30,
              // 语义色全局统一：达标=绿，未达标=红。
              // 原来睡眠用绿/红、饮水用青/橙，同一概念四种颜色，
              // 会让人误以为「颜色不同 = 含义不同」。
              achievedColor: _achievedOf(context),
              notAchievedColor: _notAchievedOf(context),
              label: context.l10n.chartsSleepEarly,
            ),
            loading: () => const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => SizedBox(
              height: 200,
              child: Center(child: Text(context.l10n.commonLoadFailed)),
            ),
          ),
          
          const SizedBox(height: 32),
          
          // 饮水达成率
          Text(
            context.l10n
                .chartsAchievementRate(_formatWaterTarget(_waterTargetLiters)),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          waterStats.when(
            data: (stats) => _buildPieChart(
              context,
              achieved: stats['achieved'] ?? 0,
              notAchieved: stats['notAchieved'] ?? 0,
              noRecord: stats['noRecord'] ?? 30,
              achievedColor: _achievedOf(context),
              notAchievedColor: _notAchievedOf(context),
              label: context.l10n.moduleWater,
            ),
            loading: () => const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => SizedBox(
              height: 200,
              child: Center(child: Text(context.l10n.commonLoadFailed)),
            ),
          ),
          
          const SizedBox(height: 32),
          
          // 零食控制
          Row(
            children: [
              const Icon(Icons.cookie_outlined, size: 20),
              const SizedBox(width: 8),
              Text(
                context.l10n.chartsSnackControl,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          snackStats.when(
            data: (stats) => _buildNegativePieChart(
              context,
              hasDays: stats['hasDays'] ?? 0,
              noDays: stats['noDays'] ?? 0,
              trackedDays: stats['trackedDays'] ?? 0,
              hasColor: Colors.orange,
              noColor: Colors.green,
              label: context.l10n.mealTypeSnack,
            ),
            loading: () => const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => SizedBox(
              height: 200,
              child: Center(child: Text(context.l10n.commonLoadFailed)),
            ),
          ),
          
          const SizedBox(height: 32),
          
          // 饮料控制
          Row(
            children: [
              const Icon(Icons.local_drink_outlined, size: 20),
              const SizedBox(width: 8),
              Text(
                context.l10n.chartsBeverageControl,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          beverageStats.when(
            data: (stats) => _buildNegativePieChart(
              context,
              hasDays: stats['hasDays'] ?? 0,
              noDays: stats['noDays'] ?? 0,
              trackedDays: stats['trackedDays'] ?? 0,
              hasColor: Colors.purple,
              noColor: Colors.green,
              label: context.l10n.mealTypeBeverage,
            ),
            loading: () => const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => SizedBox(
              height: 200,
              child: Center(child: Text(context.l10n.commonLoadFailed)),
            ),
          ),
          
          const SizedBox(height: 24),

          // 记录天数（饮食 / 运动）
          //
          // 这两个模块没有「达标」概念（吃没吃、动没动都是记录），
          // 所以不做达标率，只展示「近 30 天记了几天」，
          // 用同一套饼图语言表达「记了 / 没记」。
          Text(
            context.l10n.chartsLoggingDays,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          _buildLoggingDaysChart(
            context: context,
            stats: ref.watch(mealLoggingStatsProvider),
            label: context.l10n.moduleMeal,
          ),
          const SizedBox(height: 16),
          _buildLoggingDaysChart(
            context: context,
            stats: ref.watch(exerciseLoggingStatsProvider),
            label: context.l10n.moduleExercise,
          ),

          const SizedBox(height: 24),

          // 综合进度条
          _buildProgressSummary(context, ref),
        ],
      ),
    );
  }

  /// 饮水目标文案，与首页/快速记录保持一致（1L / 1.5L）
  static String _formatWaterTarget(double liters) {
    return AppLocales.current.waterLiters(AppNumberFormat.compact(liters));
  }

  /// 达成 / 未达成的统一语义色（全应用一致）。
  /// 深色模式下提亮，否则 #16A34A 压在近黑底上会发闷。
  static Color _achievedOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? const Color(0xFF4ADE80)
          : const Color(0xFF16A34A);
  static Color _notAchievedOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? const Color(0xFFF87171)
          : const Color(0xFFDC2626);

  /// 近 30 天「有记录的天数」饼图（饮食 / 运动用）。
  ///
  /// 与达标率饼图的区别：这里没有 achieved/notAchieved 的对立，
  /// 只有「记了」和「没记」，所以两段颜色用中性语义色，
  /// 不用红绿——「今天没记运动」不是错误，只是没记。
  Widget _buildLoggingDaysChart({
    required BuildContext context,
    required AsyncValue<Map<String, int>> stats,
    required String label,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final loggedColor = _achievedOf(context);
    final missingColor = colorScheme.outlineVariant;

    return stats.when(
      data: (s) {
        // 统计模型：trackedDays = 任意记录的天数；hasDays = 其中记了本模块的天数。
        // 「没记本模块」= tracked - hasDays；整月无记录时饼图整体置灰。
        final tracked = s['trackedDays'] ?? 0;
        final logged = s['hasDays'] ?? 0;
        final missing = (tracked - logged).clamp(0, tracked);

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox(
                  width: 150,
                  height: 150,
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 35,
                      sections: tracked > 0
                          ? [
                              if (logged > 0)
                                PieChartSectionData(
                                  color: loggedColor,
                                  value: logged.toDouble(),
                                  title: '$logged',
                                  radius: 45,
                                  titleStyle: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              if (missing > 0)
                                PieChartSectionData(
                                  color: missingColor,
                                  value: missing.toDouble(),
                                  title: '',
                                  radius: 45,
                                ),
                            ]
                          : [
                              PieChartSectionData(
                                color: missingColor,
                                value: 1,
                                title: '',
                                radius: 45,
                              ),
                            ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppNumberFormat.percent1(
                            tracked > 0 ? logged / tracked * 100 : 0),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: loggedColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tracked > 0
                            ? context.l10n.chartsBasedOnDays(tracked)
                            : context.l10n.chartsNoRecords30,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox(
        height: 180,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => SizedBox(
        height: 180,
        child: Center(child: Text(context.l10n.commonLoadFailed)),
      ),
    );
  }

  Widget _buildPieChart(
    BuildContext context, {
    required int achieved,
    required int notAchieved,
    required int noRecord,
    required Color achievedColor,
    required Color notAchievedColor,
    required String label,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    // 达成率分母只算「有记录的天数」。
    // 把「未记录」算进分母会让刚建号的用户看到 3.3% 这种数字，
    // 误以为自己做得极差 —— 那是对用户的情感伤害，也是错误归因。
    final recordedDays = achieved + notAchieved;
    final achievementRate =
        recordedDays > 0 ? (achieved / recordedDays * 100) : 0.0;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // 饼图
            //
            // 关键：弧长比例必须与右边的百分比数字一致。
            // 百分比的分母是「有记录的天数」，所以饼图也只画
            // 已达标 / 未达标两段；未记录的天数不参与饼图，
            // 否则会出现「100.0% 却只有 1/30 的弧」这种自相矛盾。
            SizedBox(
              width: 150,
              height: 150,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 35,
                  sections: recordedDays > 0
                      ? [
                          if (achieved > 0)
                            PieChartSectionData(
                              color: achievedColor,
                              value: achieved.toDouble(),
                              title: '$achieved',
                              radius: 45,
                              titleStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          if (notAchieved > 0)
                            PieChartSectionData(
                              color: notAchievedColor,
                              value: notAchieved.toDouble(),
                              title: '$notAchieved',
                              radius: 45,
                              titleStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                        ]
                      // 完全没有记录时，画一个中性的空圈，
                      // 明确表达「还没有数据」而不是「达成率 0%」
                      : [
                          PieChartSectionData(
                            color: colorScheme.surfaceContainerHighest,
                            value: 1,
                            title: '',
                            radius: 45,
                          ),
                        ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            
            // 图例
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 达成率
                  Text(
                    AppNumberFormat.percent1(achievementRate),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: achievedColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    recordedDays > 0
                        ? context.l10n.chartsBasedOnDays(recordedDays)
                        : context.l10n.chartsNoRecords30,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  // 只有「有记录的天数 > 0」时才补这一行。
                  // 零记录时 noRecord 就等于区间总天数，
                  // 会和上面的「这 30 天还没有记录」重复说同一件事。
                  if (noRecord > 0 && recordedDays > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.chartsOtherNoRecord(noRecord),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // 图例项 —— 只列饼图里真实出现的两段，
                  // 「未记录」已在上面用文字说明，不再画色点
                  _buildLegendItem(context, context.l10n.commonAchieved,
                      achieved, achievedColor),
                  const SizedBox(height: 8),
                  _buildLegendItem(context, context.l10n.commonNotAchieved,
                      notAchieved, notAchievedColor),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(
    BuildContext context,
    String label,
    int value,
    Color color,
  ) {
    final theme = Theme.of(context);
    
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          context.l10n.chartsLegendDays(label, value),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  /// 构建零食/饮料饼图（有记录=坏，未记录=好）
  Widget _buildNegativePieChart(
    BuildContext context, {
    required int hasDays,
    required int noDays,
    required int trackedDays,
    required Color hasColor,
    required Color noColor,
    required String label,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // 完全没有饮食记录时，不给百分比。
    // 「没记零食」不代表「没吃零食」，
    // 旧实现把 30 天全算成未摄入，显示 96.7% 这种假高分。
    if (trackedDays == 0) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.l10n.chartsNoMealRecords30(label),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 控制率 = 未摄入天数 / 有记录的天数。
    // 只统计确实记过饮食的日子，不把「什么都没记」算作「控制得好」。
    final totalDays = hasDays + noDays;
    final controlRate = totalDays > 0 ? noDays / totalDays * 100 : 0.0;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // 饼图
            SizedBox(
              width: 150,
              height: 150,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 35,
                  sections: [
                    PieChartSectionData(
                      color: noColor,
                      value: noDays.toDouble(),
                      title: noDays > 0 ? '$noDays' : '',
                      radius: 45,
                      titleStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    PieChartSectionData(
                      color: hasColor,
                      value: hasDays.toDouble(),
                      title: hasDays > 0 ? '$hasDays' : '',
                      radius: 45,
                      titleStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            
            // 图例
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 控制率
                  Text(
                    AppNumberFormat.percent1(controlRate),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: noColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.chartsControlRateDays(totalDays),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  // 图例项
                  _buildLegendItem(context, context.l10n.chartsNotConsumed,
                      noDays, noColor),
                  const SizedBox(height: 8),
                  _buildLegendItem(context, context.l10n.chartsConsumed,
                      hasDays, hasColor),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressSummary(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final sleepStats = ref.watch(sleepLast30DaysStatsProvider);
    final waterStats = ref.watch(waterLast30DaysStatsProvider);
    final snackStats = ref.watch(snackLast30DaysStatsProvider);
    final beverageStats = ref.watch(beverageLast30DaysStatsProvider);
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.chartsGoalProgress,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            
            // 睡眠进度条
            sleepStats.when(
              data: (stats) {
                // 与上方饼图统一口径：分母只算有记录的天数
                final achieved = (stats['achieved'] ?? 0);
                final notAchieved = (stats['notAchieved'] ?? 0);
                final recorded = achieved + notAchieved;
                final rate = recorded > 0 ? achieved / recorded : 0.0;
                return _buildProgressBar(
                  context,
                  icon: Icons.bedtime_outlined,
                  label: _formatSleepTarget(_sleepTargetHour),
                  progress: rate,
                  color: Colors.purple,
                  barColor: _achievedOf(context),
                  hasData: recorded > 0,
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            
            const SizedBox(height: 16),
            
            // 饮水进度条
            waterStats.when(
              data: (stats) {
                // 与上方饼图统一口径：分母只算有记录的天数
                final achieved = (stats['achieved'] ?? 0);
                final notAchieved = (stats['notAchieved'] ?? 0);
                final recorded = achieved + notAchieved;
                final rate = recorded > 0 ? achieved / recorded : 0.0;
                return _buildProgressBar(
                  context,
                  icon: Icons.water_drop_outlined,
                  label: _formatWaterTarget(_waterTargetLiters),
                  progress: rate,
                  color: Colors.cyan,
                  barColor: _achievedOf(context),
                  hasData: recorded > 0,
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            
            const SizedBox(height: 16),
            
            // 零食控制进度条
            snackStats.when(
              data: (stats) {
                final noDays = (stats['noDays'] ?? 0);
                final hasDays = (stats['hasDays'] ?? 0);
                final totalDays = noDays + hasDays;
                final hasData = (stats['trackedDays'] ?? 0) > 0;
                final rate = totalDays > 0 ? noDays / totalDays : 0.0;
                return _buildProgressBar(
                  context,
                  icon: Icons.cookie_outlined,
                  label: context.l10n.chartsSnackControl,
                  progress: rate,
                  color: Colors.orange,
                  barColor: _achievedOf(context),
                  hasData: hasData,
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            
            const SizedBox(height: 16),
            
            // 饮料控制进度条
            beverageStats.when(
              data: (stats) {
                final noDays = (stats['noDays'] ?? 0);
                final hasDays = (stats['hasDays'] ?? 0);
                final totalDays = noDays + hasDays;
                final hasData = (stats['trackedDays'] ?? 0) > 0;
                final rate = totalDays > 0 ? noDays / totalDays : 0.0;
                return _buildProgressBar(
                  context,
                  icon: Icons.local_drink_outlined,
                  label: context.l10n.chartsBeverageControl,
                  progress: rate,
                  color: Colors.purple,
                  barColor: _achievedOf(context),
                  hasData: hasData,
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar(
    BuildContext context, {
    required IconData icon,
    required String label,
    required double progress,
    required Color color,
    Color? barColor,
    bool hasData = true,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // 图标用模块色便于识别，进度条用语义色。
    // 上半部分的达成率圆环已经统一成「达标绿 / 未达标红」，
    // 下半部分原来还各用模块色（睡眠紫、饮水青、零食橙），
    // 同一指标在同一屏出现两种颜色。
    final fillColor = barColor ?? color;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 8),
                Text(label, style: theme.textTheme.bodyMedium),
              ],
            ),
            Text(
              // 没有任何记录时不给百分比。
              // 零食/饮料的 rate 在 0/0 时算出 0，但显示 100%
              // （因为 noDays 被当成「未摄入」）会变成假的高分。
              hasData
                  ? AppNumberFormat.percent1(progress * 100)
                  : context.l10n.commonNoData,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: hasData ? fillColor : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: hasData ? progress : 0,
            minHeight: 8,
            backgroundColor: colorScheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(fillColor),
          ),
        ),
      ],
    );
  }
  
  /// 格式化睡眠目标显示
  String _formatSleepTarget(double hour) {
    final h = hour.floor();
    final hasHalfHour = (hour - h) >= 0.5;
    final time = hasHalfHour
        ? '${h.toString().padLeft(2, '0')}:30'
        : '${h.toString().padLeft(2, '0')}:00';
    final l10n = AppLocales.current;
    final base = l10n.settingsBeforeTime(time);
    // 00:xx 是「次日凌晨」，不点明会被读成当晚 0 点前。
    if (h == 0) return '$base (${l10n.settingsAfterMidnight})';
    return base;
  }
}


/// 近 30 天「记录天数」统计（饮食 / 运动共用同一套语义）。
///
/// 这里关心的是「这一天有没有记过这个模块」，与餐别无关，
/// 所以不复用按餐别统计的 snack/beverage provider。
final mealLoggingStatsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  final all = await ref.watch(allMealRecordsProvider.future);
  return _loggingDaysStats(all.map((r) => r.date).toSet());
});

final exerciseLoggingStatsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  final all = await ref.watch(allExerciseRecordsProvider.future);
  return _loggingDaysStats(all.map((r) => r.date).toSet());
});

/// 把「有记录的日期集合」折成饼图需要的三个数。
Map<String, int> _loggingDaysStats(Set<String> dates) {
  return {
    'hasDays': dates.length,
    'noDays': 0,
    'trackedDays': dates.length,
  };
}
