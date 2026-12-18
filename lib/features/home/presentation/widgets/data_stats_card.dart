import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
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
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.pushNamed(context, AppRouter.dataOverview);
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: gt.sectionTitle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  GlowPressable(
                    semanticLabel: l10n.homeSeeTrend,
                    onTap: () => Navigator.pushNamed(context, AppRouter.charts),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l10n.homeSeeTrend,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontFamily: GlowFonts.body,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: context.glowColors.coralText,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: context.glowColors.coralText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (activeCount == 0) ...[
                const SizedBox(height: 2),
                Text(
                  l10n.homeWeekEmpty,
                  style: gt.caption.copyWith(color: context.glowColors.inkSecondary),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final day in weekDays)
                    Expanded(
                      child: Center(
                        child: _WeekDot(
                          date: day,
                          recorded: recordedDays.contains(day),
                          isToday: day == AppDateUtils.today,
                          isFuture: day.compareTo(AppDateUtils.today) > 0,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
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
    final weekdayLabel = AppDateUtils.weekdayShortNameByNumber(dt.weekday);
    final l10n = context.l10n;
    final statusLabel = isFuture
        ? l10n.commonNotRecorded
        : (recorded ? l10n.commonDone : l10n.commonNotRecorded);

    return Semantics(
      label: isToday
          ? '$weekdayLabel, ${l10n.commonToday}, $statusLabel'
          : '$weekdayLabel, $statusLabel',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: isToday
                ? (recorded ? GlowColors.coral : Colors.transparent)
                : recorded
                    ? GlowColors.success
                    : Colors.transparent,
            shape: BoxShape.circle,
            border: isToday && !recorded
                ? Border.all(
                    color: GlowColors.coral,
                    width: 1.8,
                  )
                : (isToday || recorded)
                    ? null
                    // 未来用 1px 极淡描边，过去没记录用 1.5px 明显一点的描边，
                    // 两种「空」必须能区分开，否则用户以为未来几天也算缺勤。
                    // 描边色用 inkTertiary：hairline 在浅色底上几乎看不见圈。
                    : Border.all(
                        color: isFuture
                            ? context.glowColors.hairline
                            : context.glowColors.inkTertiary
                                .withValues(alpha: 0.4),
                        width: isFuture ? 1 : 1.5,
                      ),
          ),
        ),
        const SizedBox(height: 6),
        // 窄屏 + 大字号 / 长语言（如德语「Mo」「Di」、阿拉伯语）时
        // 按格宽等比缩小，不换行也不溢出。
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            AppDateUtils.weekdayShortNameByNumber(dt.weekday),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontFamily: GlowFonts.body,
              fontSize: 12,
              fontWeight: isToday ? FontWeight.w600 : FontWeight.w400,
              // 未来几天也要能看清：之前用 hairline，浅色下几乎与白底融合
              color: isToday
                  ? context.glowColors.coralText
                  : context.glowColors.inkSecondary,
            ),
          ),
        ),
      ],
    ),
    );
  }
}
