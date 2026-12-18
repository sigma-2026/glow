import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/providers/daily_summary_provider.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';

/// 目标达成率图表
class AchievementRateChart extends ConsumerWidget {
  const AchievementRateChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final honeyColor = isDark ? GlowColors.honey : const Color(0xFF9A6B32);

    final sleepStats = ref.watch(sleepLast30DaysStatsProvider);
    final waterStats = ref.watch(waterLast30DaysStatsProvider);
    final snackStats = ref.watch(snackLast30DaysStatsProvider);
    final beverageStats = ref.watch(beverageLast30DaysStatsProvider);
    final targets = ref.watch(habitTargetsProvider).valueOrNull ??
        (sleepHour: 0.0, waterLiters: 1.0);
    final sleepTargetText = formatSleepTargetTime(targets.sleepHour);
    final waterTargetText = formatWaterTargetLabel(targets.waterLiters);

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
          
          // 睡眠达成率：短标题 + 目标作副标题。
          // 旧标题把目标时间拼进标题（「00:00 达成率」），长且读不出主题。
          Text(
            context.l10n.chartsSleepAchievementRate,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            context.l10n.settingsSleepTarget(sleepTargetText),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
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
          
          // 饮水达成率：与睡眠卡同一结构（短标题 + 目标副标题）
          Text(
            context.l10n.moduleWater,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${context.l10n.commonGoalLabel} $waterTargetText',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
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
              hasColor: honeyColor,
              noColor: _achievedOf(context),
              label: context.l10n.mealTypeSnack,
              emptyMessage: context.l10n.chartsNoSnackRecords30,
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
              hasColor: GlowColors.sleep,
              noColor: _achievedOf(context),
              label: context.l10n.mealTypeBeverage,
              emptyMessage: context.l10n.chartsNoBeverageRecords30,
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

          if (ref.watch(fastingNotifierProvider).enabled) ...[
            const SizedBox(height: 24),
            _buildFastingSummaryCard(
              context,
              ref,
              honeyColor: honeyColor,
            ),
          ],

          const SizedBox(height: 24),

          // 综合进度条
          _buildProgressSummary(
            context,
            ref,
            sleepTargetText: sleepTargetText,
            waterTargetText: waterTargetText,
            honeyColor: honeyColor,
          ),
        ],
      ),
    );
  }

  /// 达成 / 未达成的统一语义色（全应用一致）。
  static Color _achievedOf(BuildContext c) => c.glowColors.chartAchieved;
  static Color _notAchievedOf(BuildContext c) => c.glowColors.chartNotAchieved;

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
                        AppNumberFormat.percent0(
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

    // 一条记录都没有时不画环、不给 0.0%、不列两条 0 天图例：
    // 一个新用户看到的是「还没有数据」一句话，而不是一屏
    // 零值图表。下面的空态卡占满整行。
    if (recordedDays == 0) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.donut_large_outlined,
                  color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.l10n.chartsNoRecords30,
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
                  sections: [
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
                    AppNumberFormat.percent0(achievementRate),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: achievedColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.chartsBasedOnDays(recordedDays),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  // 只有「有记录的天数 > 0」时才补这一行。
                  // 零记录时 noRecord 就等于区间总天数，
                  // 会和上面的「这 30 天还没有记录」重复说同一件事。
                  if (noRecord > 0) ...[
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
        Expanded(
          child: Text(
            context.l10n.chartsLegendDays(label, value),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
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
    required String emptyMessage,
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

    // 记过饮食、但这 30 天从未记过该餐别（如零食/饮料）：
    // 此时「好天」只是「没记这一天」而不是「没吃」，显示 100% 是假高分。
    if (hasDays == 0) {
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
                  emptyMessage,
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
                    AppNumberFormat.percent0(controlRate),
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

  Widget _buildProgressSummary(
    BuildContext context,
    WidgetRef ref, {
    required String sleepTargetText,
    required String waterTargetText,
    required Color honeyColor,
  }) {
    final theme = Theme.of(context);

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
                  label: sleepTargetText,
                  progress: rate,
                  color: GlowColors.sleep,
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
                  label: waterTargetText,
                  progress: rate,
                  color: GlowColors.water,
                  barColor: _achievedOf(context),
                  hasData: recorded > 0,
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox.shrink(),
            ),

            const SizedBox(height: 16),

            // 零食控制进度条（与上方饼图同口径：从未记过零食时不显示假 100%）
            snackStats.when(
              data: (stats) {
                final noDays = (stats['noDays'] ?? 0);
                final hasDays = (stats['hasDays'] ?? 0);
                final totalDays = noDays + hasDays;
                final hasData = (stats['trackedDays'] ?? 0) > 0 && hasDays > 0;
                final rate = totalDays > 0 ? noDays / totalDays : 0.0;
                return _buildProgressBar(
                  context,
                  icon: Icons.cookie_outlined,
                  label: context.l10n.chartsSnackControl,
                  progress: rate,
                  color: honeyColor,
                  barColor: _achievedOf(context),
                  hasData: hasData,
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            
            const SizedBox(height: 16),
            
            // 饮料控制进度条（与上方饼图同口径：从未记过饮料时不显示假 100%）
            beverageStats.when(
              data: (stats) {
                final noDays = (stats['noDays'] ?? 0);
                final hasDays = (stats['hasDays'] ?? 0);
                final totalDays = noDays + hasDays;
                final hasData = (stats['trackedDays'] ?? 0) > 0 && hasDays > 0;
                final rate = totalDays > 0 ? noDays / totalDays : 0.0;
                return _buildProgressBar(
                  context,
                  icon: Icons.local_drink_outlined,
                  label: context.l10n.chartsBeverageControl,
                  progress: rate,
                  color: GlowColors.sleep,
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

  Widget _buildFastingSummaryCard(
    BuildContext context,
    WidgetRef ref, {
    required Color honeyColor,
  }) {
    final config = ref.watch(fastingNotifierProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cutoff = AppDateUtils.dateToString(
      DateTime(today.year, today.month, today.day - 29),
    );
    final completed = config.history
        .where((e) => e.reached && e.date.compareTo(cutoff) >= 0)
        .length;
    final enabledAt = config.enabledAt;
    final int windowDenom;
    if (enabledAt == null) {
      windowDenom = 30;
    } else {
      final enabledDay =
          DateTime(enabledAt.year, enabledAt.month, enabledAt.day);
      final elapsedDays = today.difference(enabledDay).inDays + 1;
      windowDenom = elapsedDays.clamp(1, 30);
    }
    final denom = completed > windowDenom ? completed : windowDenom;
    final rate = denom > 0 ? (completed / denom).clamp(0.0, 1.0) : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.timelapse_rounded,
                  size: 20,
                  color: honeyColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.fastingChartTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    context.l10n.fastingChartCompleted(completed),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: honeyColor,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: rate,
                minHeight: 8,
                backgroundColor: context.glowColors.weightSoft,
                valueColor: AlwaysStoppedAnimation(honeyColor),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.fastingChartThresholdHint,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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
    final fillColor = barColor ?? color;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(icon, size: 20, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hasData
                  ? AppNumberFormat.percent0(progress * 100)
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
  
}

/// 近 30 天「记录天数」统计（饮食 / 运动共用同一套语义）。
final mealLoggingStatsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  final all = await ref.watch(allMealRecordsProvider.future);
  final summaries = await ref.watch(allDailySummariesProvider.future);
  final fasting = ref.watch(fastingNotifierProvider);
  return _loggingDaysStats(
    moduleDates: {for (final r in all) r.date},
    summaryDates: {
      for (final s in summaries)
        if (s.hasAnyRecord) s.date,
    },
    fastingDates: fasting.enabled
        ? {for (final e in fasting.history) e.date}
        : const <String>{},
  );
});

final exerciseLoggingStatsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  final all = await ref.watch(allExerciseRecordsProvider.future);
  final summaries = await ref.watch(allDailySummariesProvider.future);
  final fasting = ref.watch(fastingNotifierProvider);
  return _loggingDaysStats(
    moduleDates: {for (final r in all) r.date},
    summaryDates: {
      for (final s in summaries)
        if (s.hasAnyRecord) s.date,
    },
    fastingDates: fasting.enabled
        ? {for (final e in fasting.history) e.date}
        : const <String>{},
  );
});

/// 把近 30 天内「任意记录天数」与「本模块记录天数」折成饼图统计。
Map<String, int> _loggingDaysStats({
  required Set<String> moduleDates,
  required Set<String> summaryDates,
  required Set<String> fastingDates,
}) {
  final now = DateTime.now();
  final cutoff = AppDateUtils.dateToString(
    DateTime(now.year, now.month, now.day - 29),
  );
  bool inWindow(String d) => d.compareTo(cutoff) >= 0;

  final logged30 = moduleDates.where(inWindow).toSet();
  final tracked30 = <String>{
    ...summaryDates.where(inWindow),
    ...fastingDates.where(inWindow),
    ...logged30,
  };
  final missing = (tracked30.length - logged30.length).clamp(0, tracked30.length);
  return {
    'hasDays': logged30.length,
    'noDays': missing,
    'trackedDays': tracked30.length,
  };
}
