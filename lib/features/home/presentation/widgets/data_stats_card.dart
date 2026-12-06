import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';

/// 近7天健康习惯统计卡片
class DataStatsCard extends ConsumerStatefulWidget {
  const DataStatsCard({super.key});

  @override
  ConsumerState<DataStatsCard> createState() => _DataStatsCardState();
}

class _DataStatsCardState extends ConsumerState<DataStatsCard> {
  @override
  Widget build(BuildContext context) {
    final gt = context.glowText;

    // 本周一到周日，固定七格。
    //
    // 这里的口径必须和下面的圆点**完全一致**：文案说「这周」，
    // 圆点画的也是这周。之前文案按「滚动近 7 天」算、圆点按
    // 周一到周日画，周一这天就会出现「这周几乎每天都记了」
    // 下面却只有今天一个亮点 —— 数据自相矛盾。
    final weekDays = _thisWeekMondayFirst();

    // 获取所有数据
    final weightRecords = ref.watch(allWeightRecordsProvider);
    final allMeals = ref.watch(allMealRecordsProvider);
    final allExercises = ref.watch(allExerciseRecordsProvider);
    final allSleepRecords = ref.watch(allSleepRecordsProvider);
    final allWaterRecords = ref.watch(allWaterRecordsProvider);

    // 每天是否有任意记录：用各模块的日期集合合并，仅保留本周的日期
    final recordedDays = <String>{
      ..._datesWithAnyRecord(
        weightRecords.valueOrNull ?? [],
        allMealRecords: allMeals.valueOrNull ?? [],
        allExerciseRecords: allExercises.valueOrNull ?? [],
        allSleepRecords: allSleepRecords.valueOrNull ?? [],
        allWaterRecords: allWaterRecords.valueOrNull ?? [],
      ).where(weekDays.contains),
    };

    final activeCount = recordedDays.length;
    final l10n = context.l10n;
    // 1 天也用「记了 1 天」而不是「这周才开始」：
    // 周一只记了一天的人，看到「刚开始」会觉得被泼冷水；
    // 「这周记了 1 天」是事实，也是正反馈。
    final summary = activeCount >= 6
        ? l10n.homeWeekAlmost
        : activeCount >= 4
            ? l10n.homeWeekGood
            : activeCount >= 1
                ? l10n.homeWeekSome(activeCount)
                : l10n.homeWeekStart;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 长文案（德语「Diese Woche fast jeden Tag erfasst」、
                // 俄语更长的版本）必须让位给「看趋势」：
                // 之前没有 Flexible，两段文字直接贴在一起，链接被切掉一半。
                //
                // 现在允许两行：德语该句在 360dp 下一行放不下，
                // maxLines: 1 会把整句截成「…erfa…」，语义不完整
                //（docs/audit-2026-11-29 M-5）。两行即可完整显示。
                Expanded(
                  child: Text(
                    summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: gt.sectionTitle,
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.pushNamed(context, AppRouter.charts);
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      l10n.homeSeeTrend,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: GlowColors.coral,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // 七天圆点：有记录=实心，今天=珊瑚，未来=空心
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final day in weekDays)
                  _WeekDot(
                    date: day,
                    recorded: recordedDays.contains(day),
                    isToday: day == AppDateUtils.today,
                    isFuture: day.compareTo(AppDateUtils.today) > 0,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 本周一到周日的日期串，固定七格，
  /// 这样圆点的位置每周都稳定，用户不会看到「周六在最左边」。
  List<String> _thisWeekMondayFirst() {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    return [
      for (var i = 0; i < 7; i++)
        AppDateUtils.dateToString(monday.add(Duration(days: i))),
    ];
  }

  /// 各模块记录里出现过的日期
  Set<String> _datesWithAnyRecord(
    List<dynamic> weightRecords, {
    required List<dynamic> allMealRecords,
    required List<dynamic> allExerciseRecords,
    required List<dynamic> allSleepRecords,
    required List<dynamic> allWaterRecords,
  }) {
    return {
      for (final r in weightRecords) r.date as String,
      for (final r in allMealRecords) r.date as String,
      for (final r in allExerciseRecords) r.date as String,
      for (final r in allSleepRecords) r.date as String,
      for (final r in allWaterRecords) r.date as String,
    };
  }

}

/// 健康得分概览
class _HealthScoreOverview extends StatelessWidget {
  final int goodDays;
  final int badDays;
  final int neutralDays;
  final int noRecordDays;

  const _HealthScoreOverview({
    required this.goodDays,
    required this.badDays,
    required this.neutralDays,
    required this.noRecordDays,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // 三档全是 0（近 7 天没有任何记录）时，
    // 直接显示一句可行动的空状态，而不是「0天 健康 · 0天 保持 · 0天 需改善」。
    if (goodDays == 0 && badDays == 0 && neutralDays == 0 && noRecordDays > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withOpacity(isDark ? 0.6 : 0.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              Icons.insights_rounded,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.l10n.homeNoRecordTrend(noRecordDays),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            HealthTag.good.color.withOpacity(isDark ? 0.2 : 0.1),
            HealthTag.neutral.color.withOpacity(isDark ? 0.1 : 0.05),
            HealthTag.bad.color.withOpacity(isDark ? 0.2 : 0.1),
          ],
          begin: Directionality.of(context) == TextDirection.rtl
              ? Alignment.centerRight
              : Alignment.centerLeft,
          end: Directionality.of(context) == TextDirection.rtl
              ? Alignment.centerLeft
              : Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildTagSummary(context, HealthTag.good, goodDays),
          Container(
            width: 1,
            height: 30,
            color: theme.colorScheme.outlineVariant,
          ),
          _buildTagSummary(context, HealthTag.neutral, neutralDays),
          Container(
            width: 1,
            height: 30,
            color: theme.colorScheme.outlineVariant,
          ),
          _buildTagSummary(context, HealthTag.bad, badDays),
        ],
      ),
    );
  }

  Widget _buildTagSummary(BuildContext context, HealthTag tag, int count) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: tag.color,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  tag.symbol,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              context.l10n.commonUnitDays(count),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: tag.color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          tag == HealthTag.good
              ? context.l10n.homeHealthGood
              : tag == HealthTag.bad
                  ? context.l10n.homeHealthNeedsWork
                  : context.l10n.homeHealthSteady,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// 体重变化项
class _WeightChangeItem extends StatelessWidget {
  final double? startWeight;
  final double? endWeight;
  final int daysWithRecord;
  final VoidCallback onTap;

  const _WeightChangeItem({
    this.startWeight,
    this.endWeight,
    required this.daysWithRecord,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    // 计算体重变化
    double? change;
    Color changeColor = Colors.grey;
    String changeText = context.l10n.commonNoData;
    IconData changeIcon = Icons.remove;
    
    if (startWeight != null && endWeight != null && startWeight != endWeight) {
      change = endWeight! - startWeight!;
      if (change > 0) {
        changeColor = Colors.red;
        changeText = ltrNumber('+${AppNumberFormat.decimal1(change)} kg');
        changeIcon = Icons.trending_up_rounded;
      } else if (change < 0) {
        changeColor = Colors.green;
        // 用统一的正负号工具：负号固定为 U+2212，
        // 不依赖 intl 在阿拉伯语下给出的本地负号形态，
        // 避免「数字是阿拉伯-印度数字、符号却是 ASCII」的混排。
        changeText = ltrNumber(
            '−${AppNumberFormat.decimal1(change.abs())} kg');
        changeIcon = Icons.trending_down_rounded;
      } else {
        changeColor = Colors.blue;
        changeText = context.l10n.homeWeightFlat;
        changeIcon = Icons.trending_flat_rounded;
      }
    } else if (endWeight != null) {
      changeColor = Colors.blue;
      changeText = ltrNumber('${AppNumberFormat.decimal1(endWeight!)} kg');
      changeIcon = Icons.monitor_weight_outlined;
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.blue.withOpacity(isDark ? 0.2 : 0.1),
              Colors.purple.withOpacity(isDark ? 0.15 : 0.08),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.blue.withOpacity(isDark ? 0.3 : 0.2),
          ),
        ),
        child: Row(
          children: [
            // 图标
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: changeColor.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                changeIcon,
                color: changeColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            // 信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.homeWeightChange,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        changeText,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: changeColor,
                        ),
                      ),
                      if (daysWithRecord > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            context.l10n.homeRecordedDays(daysWithRecord),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant.withOpacity(0.5),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

/// 习惯达成项
class _HabitItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final int achieved;
  final int total;
  final Color color;
  final String? subtitle;
  final VoidCallback onTap;

  const _HabitItem({
    required this.icon,
    required this.label,
    required this.achieved,
    required this.total,
    required this.color,
    this.subtitle,
    required this.onTap,
  });

  @override
  State<_HabitItem> createState() => _HabitItemState();
}

class _HabitItemState extends State<_HabitItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AnimationConfig.fast,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final progress = widget.total > 0 ? widget.achieved / widget.total : 0.0;

    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        );
      },
      child: GestureDetector(
        onTapDown: (_) => _controller.forward(),
        onTapUp: (_) => _controller.reverse(),
        onTapCancel: () => _controller.reverse(),
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: Container(
          decoration: BoxDecoration(
            // 四块子卡底色统一为中性，模块色只留在左侧竖条与图标。
            // 既保住「一眼认出是哪个模块」，又不让一张卡同时
            // 铺满橙/绿/紫/青四种色块。
            color: isDark
                ? theme.colorScheme.surfaceContainerHighest.withOpacity(0.5)
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withOpacity(0.5),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // 左侧 3px 模块色竖条（不参与布局，避免挤压内容）
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3,
                child: ColoredBox(color: widget.color),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 12, 12, 12),
                child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 顶部：图标 + 天数
              Row(
                children: [
                  Icon(
                    widget.icon,
                    color: widget.color,
                    size: 18,
                  ),
                  const Spacer(),
                  Text(
                    '${widget.achieved}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: widget.color,
                    ),
                  ),
                  Text(
                    widget.total > 0 ? '/${widget.total}天' : '天',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // 标签
              Text(
                widget.label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (widget.subtitle != null) ...[
                const SizedBox(height: 2),
                // 副标题（如「1天有零食」）不再单独用一种红色，
                // 文案本身已经表达了「这是提醒」，颜色交给中性色，
                // 一张卡里避免出现三种不同的红。
                Text(
                  widget.subtitle!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              // 进度条
              //
              // 必须把它排除在语义树之外：
              // LinearProgressIndicator 会把自己的百分比和数值
              // 一起报给读屏（「14, 1 /7天 运动打卡」），
              // 和旁边的「1/7天」叠在一起，读数完全错乱。
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    backgroundColor: widget.color.withOpacity(0.2),
                    valueColor: AlwaysStoppedAnimation(widget.color),
                    minHeight: 6,
                  ),
                ),
              ),
                ],
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

/// 一周里的一天：实心=有记录，珊瑚=今天，空心=未来/没记
class _WeekDot extends StatelessWidget {
  final String date;
  final bool recorded;
  final bool isToday;
  final bool isFuture;

  const _WeekDot({
    required this.date,
    required this.recorded,
    required this.isToday,
    this.isFuture = false,
  });

  @override
  Widget build(BuildContext context) {
    final dt = AppDateUtils.stringToDate(date);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: isToday
                ? GlowColors.coral
                : recorded
                    ? GlowColors.success
                    : Colors.transparent,
            shape: BoxShape.circle,
            border: (isToday || recorded)
                ? null
                // 未来用 1px 极淡描边，过去没记录用 1.5px 明显一点的描边，
                // 两种「空」必须能区分开，否则用户以为未来几天也算缺勤。
                : Border.all(
                    color: isFuture
                        ? context.glowColors.hairline.withValues(alpha: 0.55)
                        : context.glowColors.hairline,
                    width: isFuture ? 1 : 1.5,
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          AppDateUtils.weekdayShortNameByNumber(dt.weekday),
          style: TextStyle(
            fontFamily: GlowFonts.body,
            fontSize: 10,
            fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
            color: isFuture
                ? context.glowColors.hairline
                : isToday
                    ? GlowColors.coral
                    : context.glowColors.inkTertiary,
          ),
        ),
      ],
    );
  }
}
