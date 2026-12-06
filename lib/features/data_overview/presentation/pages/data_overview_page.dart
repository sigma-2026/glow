import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/features/garden/presentation/widgets/herbarium_view.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';

/// 视图模式
enum ViewMode { calendar, list, herbarium }

/// 数据总览页面
class DataOverviewPage extends ConsumerStatefulWidget {
  const DataOverviewPage({super.key});

  @override
  ConsumerState<DataOverviewPage> createState() => _DataOverviewPageState();
}

class _DataOverviewPageState extends ConsumerState<DataOverviewPage> {
  ViewMode _viewMode = ViewMode.calendar;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  // 默认「两周」而不是「月」：月视图有 5-6 行，
  // 今天的日期经常被挤到卡片下沿甚至屏幕外，
  // 一进来要滚一下才能看见自己。两周视图必然包含今天。
  CalendarFormat _calendarFormat = CalendarFormat.twoWeeks;

  @override
  void initState() {
    super.initState();
    _selectedDay = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final allSummaries = ref.watch(allDailySummariesProvider);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(context.l10n.overviewTitle),
        actions: [
          // 视图切换：三种视图下再用单个图标循环会很难用，
          // 改成一个弹出菜单，三个目标一次看全。
          PopupMenuButton<ViewMode>(
            icon: const Icon(Icons.grid_view_outlined),
            tooltip: context.l10n.overviewTitle,
            initialValue: _viewMode,
            onSelected: (mode) => setState(() => _viewMode = mode),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: ViewMode.calendar,
                child: Text(context.l10n.overviewCalendarView),
              ),
              PopupMenuItem(
                value: ViewMode.list,
                child: Text(context.l10n.overviewListView),
              ),
              PopupMenuItem(
                value: ViewMode.herbarium,
                child: Text(context.l10n.plantHerbarium),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.analytics_outlined),
            tooltip: context.l10n.overviewStatistics,
            onPressed: () => _showStatisticsDialog(context, ref),
          ),
        ],
      ),
      // 返回移到拇指区（产品准则：操作都在单手够得到的位置）
      bottomNavigationBar: const GlowThumbBar(),
      body: allSummaries.when(
        data: (summaries) {
          // 标本册不依赖记录列表：即使记录为空，
          // 用户也可能有已经收进册子的标本。
          if (summaries.isEmpty && _viewMode != ViewMode.herbarium) {
            return _buildEmptyState(colorScheme, theme);
          }
          if (_viewMode == ViewMode.herbarium) {
            return const HerbariumView();
          }
          
          switch (_viewMode) {
            case ViewMode.calendar:
              return _buildCalendarView(summaries, theme, colorScheme);
            case ViewMode.list:
              return _buildListView(summaries);
            case ViewMode.herbarium:
              return const HerbariumView();
          }
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            Center(child: Text(context.l10n.commonLoadFailed)),
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme colorScheme, ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // 空状态用模块色的浅色圆底 + 彩色图标，
          // 而不是一片灰——空态是最重要的引导位
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: colorScheme.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.list_alt_outlined,
              size: 40,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            context.l10n.overviewEmptyTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          // 提示文案要限宽并居中：德语/俄语等长文案在窄屏会顶到
          // 屏幕边缘（截图里英文就已经贴边），必须加左右内边距。
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              context.l10n.overviewEmptyHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant.withOpacity(0.7),
              ),
            ),
          ),
          const SizedBox(height: 24),
          // 空状态必须给出下一步动作，而不是只写两句鼓励文案
          FilledButton.tonalIcon(
            onPressed: () {
              // 必须先回到首页再弹记录面板。
              // 原实现先 pop 再用同一个 context 调 showGlowRecordSheet，
              // pop 之后该 context 已失效，弹窗会抛异常或被丢弃。
              final navigator = Navigator.of(context);
              navigator.pop();
              showGlowRecordSheet(
                navigator.context,
              );
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(context.l10n.overviewGoRecord),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarView(
    List<DailySummary> summaries, 
    ThemeData theme, 
    ColorScheme colorScheme,
  ) {
    // 构建日期到汇总的映射
    final summaryMap = <String, DailySummary>{};
    for (final summary in summaries) {
      summaryMap[summary.date] = summary;
    }
    
    return Column(
      children: [
        // 日历
        Card(
          margin: const EdgeInsets.all(16),
          child: TableCalendar(
            // 跟随当前语言（TableCalendar 用 intl 的 locale 数据）
            locale: AppLocales.current.localeName,
            availableCalendarFormats: {
              CalendarFormat.month: context.l10n.calendarFormatMonth,
              CalendarFormat.twoWeeks: context.l10n.calendarFormatTwoWeeks,
              CalendarFormat.week: context.l10n.calendarFormatWeek,
            },
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: DateTime.now(),
            focusedDay: _focusedDay,
            calendarFormat: _calendarFormat,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            onDaySelected: (selectedDay, focusedDay) {
              // 跨月日期被 outsideDaysVisible:false 隐藏了，但 table_calendar
              // 仍然对它们做命中测试。点月历边缘的空白格会被当成
              // 「选中了上/下个月的某天」，界面突然跳月、详情卡变空。
              // 这里直接忽略非本月与非过去日期。
              final today = DateTime.now();
              final target = DateTime(today.year, today.month, today.day);
              final day = DateTime(selectedDay.year, selectedDay.month, selectedDay.day);
              if (day.isAfter(target)) return;
              if (selectedDay.month != _focusedDay.month ||
                  selectedDay.year != _focusedDay.year) {
                return;
              }
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            onFormatChanged: (format) {
              setState(() {
                _calendarFormat = format;
              });
            },
            onPageChanged: (focusedDay) {
              setState(() {
                _focusedDay = focusedDay;
              });
            },
            calendarStyle: CalendarStyle(
              selectedDecoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
              ),
              todayDecoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              todayTextStyle: TextStyle(
                color: colorScheme.onPrimaryContainer,
              ),
              // 跨月日期原来是裸灰 #BFBFBF（对比仅 1.74:1，几乎看不清）。
              // 健康记录只需要看当月，直接隐藏跨月日期，
              // 既消除低对比问题，也让当月格子更聚焦。
              outsideDaysVisible: false,
              cellMargin: const EdgeInsets.all(4),
            ),
            headerStyle: HeaderStyle(
              formatButtonDecoration: BoxDecoration(
                border: Border.all(color: colorScheme.outline),
                borderRadius: BorderRadius.circular(8),
              ),
              formatButtonTextStyle: TextStyle(
                color: colorScheme.onSurface,
              ),
            ),
            calendarBuilders: CalendarBuilders(
              defaultBuilder: (context, day, focusedDay) {
                final dateStr = AppDateUtils.dateToString(day);
                final summary = summaryMap[dateStr];
                return _buildDayCell(day, summary, false, false, theme);
              },
              selectedBuilder: (context, day, focusedDay) {
                final dateStr = AppDateUtils.dateToString(day);
                final summary = summaryMap[dateStr];
                return _buildDayCell(day, summary, true, false, theme);
              },
              todayBuilder: (context, day, focusedDay) {
                final dateStr = AppDateUtils.dateToString(day);
                final summary = summaryMap[dateStr];
                return _buildDayCell(day, summary, false, true, theme);
              },
            ),
          ),
        ),
        
        // 图例：圆环已改为单一语义色，不再按模块分色，
        // 图例与之一致移除，避免「图例说五色、圆环只有一色」的矛盾。
        
        
        const SizedBox(height: 8),
        
        // 选中日期的详情
        Expanded(
          child: _buildSelectedDayDetail(summaryMap, theme, colorScheme),
        ),
      ],
    );
  }

  Widget _buildDayCell(
    DateTime day, 
    DailySummary? summary, 
    bool isSelected,
    bool isToday,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    
    return Container(
      margin: const EdgeInsets.all(4),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 圆环指示器
          if (summary != null && summary.hasAnyRecord)
            CustomPaint(
              size: const Size(40, 40),
              painter: _RecordRingPainter(
                summary: summary,
                ringColor: theme.colorScheme.primary,
              ),
            ),
          
          // 选中/今天的背景
          if (isSelected || isToday)
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isSelected 
                    ? colorScheme.primary 
                    : colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
            ),
          
          // 日期文字
          Text(
            '${day.day}',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: isSelected || isToday ? FontWeight.bold : null,
              color: isSelected 
                  ? colorScheme.onPrimary
                  : isToday 
                      ? colorScheme.onPrimaryContainer
                      : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegend(ThemeData theme) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        _buildLegendItem(Colors.blue, context.l10n.moduleWeight, theme),
        _buildLegendItem(Colors.orange, context.l10n.moduleMeal, theme),
        _buildLegendItem(Colors.green, context.l10n.moduleExercise, theme),
        _buildLegendItem(Colors.purple, context.l10n.moduleSleep, theme),
        _buildLegendItem(Colors.cyan, context.l10n.moduleWater, theme),
      ],
    );
  }

  Widget _buildLegendItem(Color color, String label, ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedDayDetail(
    Map<String, DailySummary> summaryMap,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    if (_selectedDay == null) return const SizedBox.shrink();
    
    final dateStr = AppDateUtils.dateToString(_selectedDay!);
    final summary = summaryMap[dateStr];
    
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  AppDateUtils.formatDisplayDate(_selectedDay!),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppDateUtils.getWeekdayName(_selectedDay!),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            
            if (summary == null || !summary.hasAnyRecord) ...[
              Center(
                child: Text(
                  context.l10n.overviewNoRecordDay,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ] else ...[
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 体重
                      if (summary.hasWeight)
                        _buildDetailItem(
                          Icons.monitor_weight_outlined,
                          context.l10n.moduleWeight,
                          ltrNumber(
                              '${AppNumberFormat.decimal1(summary.weight!.weight)} kg'),
                          Colors.blue,
                          theme,
                        ),
                      
                      // 睡眠
                      if (summary.hasSleep)
                        _buildDetailItem(
                          Icons.bedtime_outlined,
                          context.l10n.chartsSleepEarly,
                          summary.isSleepAchieved!
                              ? context.l10n.overviewDayAchieved
                              : context.l10n.commonNotAchieved,
                          // 达标/未达标是状态，用语义色；
                          // 模块色只体现在左侧图标上
                          summary.isSleepAchieved!
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFDC2626),
                          theme,
                        ),
                      
                      // 饮水
                      if (summary.hasWater)
                        _buildDetailItem(
                          Icons.water_drop_outlined,
                          context.l10n.moduleWater,
                          summary.isWaterAchieved!
                              ? context.l10n.overviewDayAchieved
                              : context.l10n.commonNotAchieved,
                          summary.isWaterAchieved!
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFDC2626),
                          theme,
                        ),
                      
                      // 饮食
                      if (summary.hasMeals)
                        _buildDetailItem(
                          Icons.restaurant_outlined,
                          context.l10n.moduleMeal,
                          context.l10n.commonUnitMeals(summary.meals.length),
                          Colors.orange,
                          theme,
                        ),
                      
                      // 运动
                      if (summary.hasExercises)
                        _buildDetailItem(
                          Icons.fitness_center_outlined,
                          context.l10n.moduleExercise,
                          context.l10n
                              .commonUnitTimes(summary.exercises.length),
                          Colors.green,
                          theme,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDetailItem(
    IconData icon,
    String label,
    String value,
    Color color,
    ThemeData theme,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Text(label, style: theme.textTheme.bodyMedium),
          const Spacer(),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListView(List<DailySummary> summaries) {
    // 不再用 itemExtent 写死行高。
    //
    // 卡片内容会随「有没有饮食/运动/备注」变化，
    // 固定 180 会直接触发 "BOTTOM OVERFLOWED BY xx PIXELS"，
    // 屏幕上就是那条刺眼的黄黑警告条。
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: summaries.length,
      cacheExtent: 500,
      itemBuilder: (context, index) {
        final summary = summaries[index];
        return _DaySummaryCard(
          summary: summary,
          index: index,
        );
      },
    );
  }

  void _showStatisticsDialog(BuildContext context, WidgetRef ref) {
    final summaries = ref.read(allDailySummariesProvider).valueOrNull ?? [];
    final stats = _calculateStatistics(summaries);
    final colorScheme = Theme.of(context).colorScheme;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.analytics_rounded,
          color: colorScheme.primary,
          size: 48,
        ),
        title: Text(context.l10n.overviewStatsTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StatSection(
                title: context.l10n.overviewOverall,
                items: [
                  _StatItem(context.l10n.overviewRecordedDays,
                      context.l10n.commonUnitDays(stats.totalDays),
                      Icons.calendar_today_outlined, Colors.blue),
                  _StatItem(context.l10n.overviewWeightRecords,
                      context.l10n.commonUnitTimes(stats.weightRecords),
                      Icons.monitor_weight_outlined, Colors.blue),
                ],
              ),
              const SizedBox(height: 16),
              _StatSection(
                title: context.l10n.overviewCheckInStats,
                items: [
                  _StatItem(
                      context.l10n.overviewEarlySleepCheckIn,
                      context.l10n.overviewAchievedOfTotal(
                          stats.sleepAchieved, stats.sleepTotal),
                      Icons.bedtime_outlined,
                      Colors.purple),
                  _StatItem(
                      context.l10n.overviewWaterCheckIn,
                      context.l10n.overviewAchievedOfTotal(
                          stats.waterAchieved, stats.waterTotal),
                      Icons.water_drop_outlined,
                      Colors.cyan),
                  _StatItem(context.l10n.overviewExerciseCheckIn,
                      context.l10n.commonUnitDays(stats.exerciseDays),
                      Icons.fitness_center_outlined, Colors.green),
                ],
              ),
              const SizedBox(height: 16),
              _StatSection(
                title: context.l10n.overviewMealStats,
                items: [
                  _StatItem(context.l10n.mealTypeBreakfast,
                      context.l10n.commonUnitTimes(stats.breakfastCount),
                      Icons.wb_sunny_outlined, Colors.orange),
                  _StatItem(context.l10n.mealTypeLunch,
                      context.l10n.commonUnitTimes(stats.lunchCount),
                      Icons.light_mode_outlined, Colors.amber),
                  _StatItem(context.l10n.mealTypeDinner,
                      context.l10n.commonUnitTimes(stats.dinnerCount),
                      Icons.nightlight_outlined, Colors.indigo),
                  _StatItem(context.l10n.mealTypeSnack,
                      context.l10n.commonUnitTimes(stats.snackCount),
                      Icons.cookie_outlined, Colors.pink),
                ],
              ),
              if (stats.snackCount > 0) ...[
                const SizedBox(height: 16),
                _StatSection(
                  title: context.l10n.overviewSnackDetails,
                  items: [
                    _StatItem(context.l10n.overviewSnackDays,
                        context.l10n.commonUnitDays(stats.snackDays),
                        Icons.calendar_month_outlined, Colors.pink),
                    _StatItem(
                        context.l10n.overviewDailyAverage,
                        context.l10n.commonUnitTimes(
                            stats.avgSnacksPerDay.round()),
                        Icons.trending_up_outlined,
                        Colors.pink),
                    _StatItem(
                        context.l10n.overviewSnackRatio,
                        AppNumberFormat.percent1(stats.snackPercentage),
                        Icons.pie_chart_outline,
                        Colors.pink),
                  ],
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonClose),
          ),
        ],
      ),
    );
  }

  _Statistics _calculateStatistics(List<DailySummary> summaries) {
    int weightRecords = 0;
    int sleepTotal = 0;
    int sleepAchieved = 0;
    int waterTotal = 0;
    int waterAchieved = 0;
    int exerciseDays = 0;
    int breakfastCount = 0;
    int lunchCount = 0;
    int dinnerCount = 0;
    int snackCount = 0;
    int beverageCount = 0;
    Set<String> snackDaysSet = {};
    
    for (final summary in summaries) {
      if (summary.hasWeight) weightRecords++;
      if (summary.hasSleep) {
        sleepTotal++;
        if (summary.isSleepAchieved == true) sleepAchieved++;
      }
      if (summary.hasWater) {
        waterTotal++;
        if (summary.isWaterAchieved == true) waterAchieved++;
      }
      if (summary.hasExercises) exerciseDays++;
      
      for (final meal in summary.meals) {
        switch (meal.mealType) {
          case MealType.breakfast:
            breakfastCount++;
            break;
          case MealType.lunch:
            lunchCount++;
            break;
          case MealType.dinner:
            dinnerCount++;
            break;
          case MealType.snack:
            snackCount++;
            snackDaysSet.add(summary.date);
            break;
          case MealType.beverage:
            beverageCount++;
            break;
        }
      }
    }
    
    final totalMeals = breakfastCount + lunchCount + dinnerCount + snackCount + beverageCount;
    
    return _Statistics(
      totalDays: summaries.length,
      weightRecords: weightRecords,
      sleepTotal: sleepTotal,
      sleepAchieved: sleepAchieved,
      waterTotal: waterTotal,
      waterAchieved: waterAchieved,
      exerciseDays: exerciseDays,
      breakfastCount: breakfastCount,
      lunchCount: lunchCount,
      dinnerCount: dinnerCount,
      snackCount: snackCount,
      beverageCount: beverageCount,
      snackDays: snackDaysSet.length,
      snackPercentage: totalMeals > 0 ? (snackCount / totalMeals * 100) : 0,
      avgSnacksPerDay: snackDaysSet.isNotEmpty ? snackCount / snackDaysSet.length : 0,
    );
  }
}

class _Statistics {
  final int totalDays;
  final int weightRecords;
  final int sleepTotal;
  final int sleepAchieved;
  final int waterTotal;
  final int waterAchieved;
  final int exerciseDays;
  final int breakfastCount;
  final int lunchCount;
  final int dinnerCount;
  final int snackCount;
  final int beverageCount;
  final int snackDays;
  final double snackPercentage;
  final double avgSnacksPerDay;
  
  _Statistics({
    required this.totalDays,
    required this.weightRecords,
    required this.sleepTotal,
    required this.sleepAchieved,
    required this.waterTotal,
    required this.waterAchieved,
    required this.exerciseDays,
    required this.breakfastCount,
    required this.lunchCount,
    required this.dinnerCount,
    required this.snackCount,
    required this.beverageCount,
    required this.snackDays,
    required this.snackPercentage,
    required this.avgSnacksPerDay,
  });
}

class _StatSection extends StatelessWidget {
  final String title;
  final List<_StatItem> items;
  
  const _StatSection({
    required this.title,
    required this.items,
  });
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        ...items.map((item) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(item.icon, size: 16, color: item.color),
              const SizedBox(width: 8),
              Text(item.label),
              const Spacer(),
              Text(
                item.value,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: item.color,
                ),
              ),
            ],
          ),
        )),
      ],
    );
  }
}

class _StatItem {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  
  _StatItem(this.label, this.value, this.icon, this.color);
}

class _DaySummaryCard extends StatelessWidget {
  final DailySummary summary;
  final int index;

  const _DaySummaryCard({
    required this.summary,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final date = AppDateUtils.stringToDate(summary.date);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 日期行
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        AppDateUtils.formatDisplayDate(date),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppDateUtils.getWeekdayName(date),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    // 不再重复显示 summary.date（库里的 yyyy-MM-dd）：
                    // 同一行已经有「Today / Sunday」，右侧再放一个
                    // 2026-11-29 既重复、又是用户不该看到的存储格式
                    //（docs/audit-2026-11-29 M-2）。
                  ],
                ),
              ],
            ),
            
            const Divider(height: 24),
            
            // 数据行
            Row(
              children: [
                // 体重
                Expanded(
                  flex: 2,
                  child: _buildDataItem(
                    context,
                    icon: Icons.monitor_weight_outlined,
                    label: context.l10n.moduleWeight,
                    value: summary.weight != null
                        ? ltrNumber(
                            '${AppNumberFormat.decimal1(summary.weight!.weight)} kg')
                        : context.l10n.commonNotRecorded,
                    color: Colors.blue,
                  ),
                ),
                
                // 睡眠
                Expanded(
                  child: _buildStatusItem(
                    context,
                    icon: Icons.bedtime_outlined,
                    label: context.l10n.chartsSleepEarly,
                    isAchieved: summary.isSleepAchieved,
                    color: Colors.purple,
                  ),
                ),
                
                // 饮水
                Expanded(
                  child: _buildStatusItem(
                    context,
                    icon: Icons.water_drop_outlined,
                    label: context.l10n.moduleWater,
                    isAchieved: summary.isWaterAchieved,
                    color: Colors.cyan,
                  ),
                ),
              ],
            ),
            
            // 餐别 / 运动计数
            //
            // 下方缩略图只收录**有照片**的记录，纯文字补记在总览里
            // 完全不可见。这里补一份按餐别的计数，让文字记录也能被读到。
            //
            // 原来这里还有一条粉色「吃了 N 次零食」提示条，
            // 有了餐别计数后「零食 2」已经说明了同一件事，
            // 两条并排是重复信息，故移除。
            if (summary.meals.isNotEmpty || summary.exercises.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in _mealTypeCounts(summary.meals).entries)
                    _buildCountChip(
                      context,
                      icon: entry.key.icon,
                      label:
                          '${entry.key.label} ${AppNumberFormat.decimal0(entry.value)}',
                      accent: GlowColors.meal,
                    ),
                  if (summary.exercises.isNotEmpty)
                    _buildCountChip(
                      context,
                      icon: Icons.fitness_center_rounded,
                      label:
                          '${context.l10n.moduleExercise} ${AppNumberFormat.decimal0(summary.exercises.length)}',
                      accent: GlowColors.exercise,
                    ),
                ],
              ),
            ],

            // 图片缩略图
            if (summary.hasMeals || summary.hasExercises) ...[
              const SizedBox(height: 16),
              _buildImageThumbnails(context),
            ],
          ],
        ),
      ),
    ).animate()
        // 延迟必须封顶。
        //
        // 原来 delay = index * 50ms，而 index 是这一行在**全部历史**里的
        // 位置：用了一年（index 300）时，滚到下面的卡片要先空白 15 秒
        // 才开始淡入，看起来像「数据没加载出来」。列表是懒构建的，
        // 被滚到的行才 build，按 build 顺序做 0~6 行的轻微错峰即可。
        .fadeIn(
          duration: 240.ms,
          delay: Duration(milliseconds: 40 * (index.clamp(0, 6))),
        )
        .slideX(begin: 0.05, end: 0);
  }

  /// 当天各餐别的记录条数（按早餐→午餐→晚餐→零食→饮料的顺序）
  Map<MealType, int> _mealTypeCounts(List<MealRecord> meals) {
    final counts = <MealType, int>{};
    for (final m in meals) {
      counts[m.mealType] = (counts[m.mealType] ?? 0) + 1;
    }
    const order = [
      MealType.breakfast,
      MealType.lunch,
      MealType.dinner,
      MealType.snack,
      MealType.beverage,
    ];
    return {
      for (final t in order)
        if (counts.containsKey(t)) t: counts[t]!,
    };
  }

  Widget _buildCountChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color accent,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    final theme = Theme.of(context);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            // 「未记录」用小一号的弱化样式，
            // 避免和真实数值（如 70.8 kg）同等醒目
            fontSize: value == context.l10n.commonNotRecorded ? 13 : null,
            color: value == context.l10n.commonNotRecorded
                ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7)
                : color,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool? isAchieved,
    required Color color,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return Column(
      children: [
        Icon(
          isAchieved == null
              ? icon
              : isAchieved
                  ? Icons.check_circle_rounded
                  : Icons.cancel_rounded,
          size: 24,
          color: isAchieved == null
              ? colorScheme.onSurfaceVariant.withOpacity(0.5)
              : isAchieved
                  ? Colors.green
                  : Colors.red,
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildImageThumbnails(BuildContext context) {
    final allImages = <_ImageData>[];

    // 只收集真正有照片的记录。
    // 文字快记与一键运动打卡没有图片，原先会把空路径塞进缩略图，
    // 显示成一排破图占位。
    for (int i = 0; i < summary.meals.length; i++) {
      final path = summary.meals[i].imagePath;
      if (path.isEmpty) continue;
      allImages.add(_ImageData(
        path: path,
        type: summary.meals[i].mealLabel,
        heroTag: 'overview_meal_${summary.date}_$i',
      ));
    }

    for (int i = 0; i < summary.exercises.length; i++) {
      final path = summary.exercises[i].imagePath;
      if (path.isEmpty) continue;
      allImages.add(_ImageData(
        path: path,
        type: context.l10n.moduleExercise,
        heroTag: 'overview_exercise_${summary.date}_$i',
      ));
    }

    if (allImages.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: allImages.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final imageData = allImages[index];
          return _ImageThumbnail(
            imagePath: imageData.path,
            label: imageData.type,
            heroTag: imageData.heroTag,
          );
        },
      ),
    );
  }
}

class _ImageData {
  final String path;
  final String type;
  final String heroTag;

  _ImageData({
    required this.path,
    required this.type,
    required this.heroTag,
  });
}

class _ImageThumbnail extends StatelessWidget {
  final String imagePath;
  final String label;
  final String heroTag;

  const _ImageThumbnail({
    required this.imagePath,
    required this.label,
    required this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    // 零食标签特殊颜色：用 MealType 判断而不是比较本地化文案，
    // 否则换语言后「零食」的文字变化会让判断失效。
    final isSnack = label == context.l10n.mealTypeSnack;
    
    // 尝试同步获取路径
    final syncPath = FileService.instance.getFullPathSync(imagePath);
    
    return GestureDetector(
      onTap: () => _viewPhoto(context),
      child: Column(
        children: [
          Hero(
            tag: heroTag,
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: colorScheme.surfaceContainerHighest,
                border: isSnack ? Border.all(
                  color: Colors.pink.withOpacity(0.5),
                  width: 2,
                ) : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: syncPath != null
                  ? Image.file(
                      File(syncPath),
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                      cacheHeight: 120,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.broken_image_outlined,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    )
                  : FutureBuilder<String>(
                      future: FileService.instance.getFullPath(imagePath),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          );
                        }
                        return Image.file(
                          File(snapshot.data!),
                          fit: BoxFit.cover,
                          cacheWidth: 120,
                          cacheHeight: 120,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.broken_image_outlined,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10,
              color: isSnack ? Colors.pink : colorScheme.onSurfaceVariant,
              fontWeight: isSnack ? FontWeight.w500 : null,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _viewPhoto(BuildContext context) {
    Navigator.pushNamed(
      context,
      AppRouter.photoViewer,
      arguments: {
        'imagePath': imagePath,
        'heroTag': heroTag,
      },
    );
  }
}

/// 圆环记录指示器绘制器
class _RecordRingPainter extends CustomPainter {
  final DailySummary summary;
  final Color ringColor;

  _RecordRingPainter({required this.summary, required this.ringColor});
  
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;
    const strokeWidth = 2.0;
    const gapAngle = 0.1; // 弧段之间的间隙
    
    // 记录圆环只用一种颜色（当天是否有记录 / 是否达标），
    // 不再按五个模块分别画弧段 —— 原来单日最多叠 4 个色相，
    // 且 3px 的弧比 14sp 的日期数字还重，喧宾夺主。
    final recordTypes = <({bool hasRecord, Color color})>[
      (hasRecord: summary.hasAnyRecord, color: ringColor),
    ];
    
    // 计算有记录的类型数量
    final activeRecords = recordTypes.where((r) => r.hasRecord).toList();
    if (activeRecords.isEmpty) return;
    
    final totalGap = gapAngle * activeRecords.length;
    final availableAngle = 2 * math.pi - totalGap;
    final sweepAngle = availableAngle / activeRecords.length;
    
    var startAngle = -math.pi / 2; // 从12点方向开始
    
    for (final record in activeRecords) {
      final paint = Paint()
        ..color = record.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
      
      startAngle += sweepAngle + gapAngle;
    }
  }
  
  @override
  bool shouldRepaint(covariant _RecordRingPainter oldDelegate) {
    return oldDelegate.summary != summary;
  }
}
