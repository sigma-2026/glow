import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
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
import 'package:glow_app/features/fasting/models/fasting_config.dart';
import 'package:glow_app/features/fasting/presentation/fasting_sheet.dart';
import 'package:glow_app/features/fasting/presentation/widgets/fasting_home_card.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/garden/presentation/widgets/herbarium_view.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';

/// 视图模式
enum ViewMode { calendar, list, herbarium }

/// 数据总览页面
class DataOverviewPage extends ConsumerStatefulWidget {
  final ViewMode? initialViewMode;

  const DataOverviewPage({super.key, this.initialViewMode});

  @override
  ConsumerState<DataOverviewPage> createState() => _DataOverviewPageState();
}

class _DataOverviewPageState extends ConsumerState<DataOverviewPage> {
  late ViewMode _viewMode;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  // 默认整月：月初一进来就能看到自己这个月的全部记录分布。
  // （旧版默认两周是为了保证今天不被挤出屏幕，现在格子高度压缩、
  // 标题栏自带「周 / 月」分段切换，周视图一键即达。）
  CalendarFormat _calendarFormat = CalendarFormat.month;

  @override
  void initState() {
    super.initState();
    _viewMode = widget.initialViewMode ?? ViewMode.calendar;
    _selectedDay = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final weightUnit = ref.watch(weightUnitProvider);
    ref.watch(habitTargetsProvider);
    final fastingConfig = ref.watch(fastingNotifierProvider);

    final allSummaries = ref.watch(allDailySummariesProvider);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(context.l10n.overviewTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.analytics_outlined),
            tooltip: context.l10n.overviewStatistics,
            onPressed: () => _showStatisticsDialog(context, ref),
          ),
        ],
      ),
      // 返回移到拇指区（产品准则：操作都在单手够得到的位置）
      bottomNavigationBar: const GlowThumbBar(),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: _ViewModeSegmentedBar(
              mode: _viewMode,
              onChanged: (mode) => setState(() => _viewMode = mode),
            ),
          ),
          Expanded(
            child: allSummaries.when(
              data: (summaries) {
                final hasFastingHistory =
                    fastingConfig.enabled && fastingConfig.history.isNotEmpty;
                // 标本册不依赖记录列表：即使记录为空，
                // 用户也可能有已经收进册子的标本。
                if (summaries.isEmpty &&
                    !hasFastingHistory &&
                    _viewMode != ViewMode.herbarium) {
                  return _buildEmptyState(colorScheme, theme);
                }
                if (_viewMode == ViewMode.herbarium) {
                  return const HerbariumView();
                }

                switch (_viewMode) {
                  case ViewMode.calendar:
                    return _buildCalendarView(
                      summaries,
                      fastingConfig,
                      theme,
                      colorScheme,
                      weightUnit,
                    );
                  case ViewMode.list:
                    return _buildListView(summaries, fastingConfig);
                  case ViewMode.herbarium:
                    return const HerbariumView();
                }
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) =>
                  Center(child: Text(context.l10n.commonLoadFailed)),
            ),
          ),
        ],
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
          // 主 CTA 用实心主色（与首页/分享页一致）；tonal 的浅粉在
          // 浅色主题下和画布几乎融在一起，看不出是主操作。
          FilledButton.icon(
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
    FastingConfig fastingConfig,
    ThemeData theme,
    ColorScheme colorScheme,
    WeightUnit weightUnit,
  ) {
    // 构建日期到汇总的映射
    final summaryMap = <String, DailySummary>{};
    for (final summary in summaries) {
      summaryMap[summary.date] = summary;
    }
    final fastingDates = fastingConfig.enabled
        ? {for (final e in fastingConfig.history) e.date}
        : const <String>{};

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
              CalendarFormat.week: context.l10n.calendarFormatWeek,
            },
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: DateTime.now(),
            focusedDay: _focusedDay,
            calendarFormat: _calendarFormat,
            // 月视图 6 行时也要让整月落在首屏，格子比默认 52 略矮
            rowHeight: _calendarFormat == CalendarFormat.month ? 44 : 52,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            onDaySelected: (selectedDay, focusedDay) {
              final today = DateTime.now();
              final target = DateTime(today.year, today.month, today.day);
              final day =
                  DateTime(selectedDay.year, selectedDay.month, selectedDay.day);
              if (day.isAfter(target)) return;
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
              outsideDaysVisible: true,
              cellMargin: const EdgeInsets.all(4),
            ),
            headerStyle: const HeaderStyle(
              formatButtonVisible: false,
              titleCentered: false,
            ),
            calendarBuilders: CalendarBuilders(
              // 标题栏 = 月份标题 + 「周 / 月」分段切换。
              // 原来 table_calendar 自带的格式按钮只显示「下一个格式」的
              // 名字（如一个孤零零的 "Week" 胶囊），看不出是切换器；
              // 月份标题也走框架默认格式，阿语下出现阿拉伯-印度数字。
              headerTitleBuilder: (context, month) => Padding(
                padding: const EdgeInsetsDirectional.only(end: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppDateUtils.formatMonthYear(month),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    _CalendarFormatToggle(
                      format: _calendarFormat,
                      onChanged: (format) {
                        if (format == _calendarFormat) return;
                        setState(() {
                          _calendarFormat = format;
                        });
                      },
                    ),
                  ],
                ),
              ),
              defaultBuilder: (context, day, focusedDay) {
                final dateStr = AppDateUtils.dateToString(day);
                return _buildDayCell(
                  day,
                  summaryMap[dateStr],
                  false,
                  false,
                  theme,
                  hasFasting: fastingDates.contains(dateStr),
                );
              },
              outsideBuilder: (context, day, focusedDay) {
                final dateStr = AppDateUtils.dateToString(day);
                return _buildDayCell(
                  day,
                  summaryMap[dateStr],
                  false,
                  false,
                  theme,
                  hasFasting: fastingDates.contains(dateStr),
                  isOutside: true,
                );
              },
              selectedBuilder: (context, day, focusedDay) {
                final dateStr = AppDateUtils.dateToString(day);
                return _buildDayCell(
                  day,
                  summaryMap[dateStr],
                  true,
                  false,
                  theme,
                  hasFasting: fastingDates.contains(dateStr),
                );
              },
              todayBuilder: (context, day, focusedDay) {
                final dateStr = AppDateUtils.dateToString(day);
                return _buildDayCell(
                  day,
                  summaryMap[dateStr],
                  false,
                  true,
                  theme,
                  hasFasting: fastingDates.contains(dateStr),
                );
              },
            ),
          ),
        ),

        const SizedBox(height: 8),

        // 选中日期的详情
        Expanded(
          child: _buildSelectedDayDetail(
            summaryMap,
            theme,
            colorScheme,
            weightUnit,
          ),
        ),
      ],
    );
  }

  Widget _buildDayCell(
    DateTime day,
    DailySummary? summary,
    bool isSelected,
    bool isToday,
    ThemeData theme, {
    bool hasFasting = false,
    bool isOutside = false,
  }) {
    final colorScheme = theme.colorScheme;
    final hasAny = (summary?.hasAnyRecord ?? false) || hasFasting;
    final dateLabel = AppDateUtils.formatDisplayDate(day);
    final semanticStatus = hasAny
        ? context.l10n.overviewDayAchieved
        : context.l10n.commonNotRecorded;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$dateLabel, $semanticStatus',
      child: Container(
        margin: const EdgeInsets.all(4),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 圆环指示器
            if (hasAny)
              CustomPaint(
                size: const Size(40, 40),
                painter: _RecordRingPainter(
                  summary: summary,
                  hasFasting: hasFasting,
                  ringColor: context.glowColors.chartAchieved,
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
                        : isOutside
                            ? colorScheme.onSurfaceVariant.withValues(alpha: 0.65)
                            : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedDayDetail(
    Map<String, DailySummary> summaryMap,
    ThemeData theme,
    ColorScheme colorScheme,
    WeightUnit weightUnit,
  ) {
    if (_selectedDay == null) return const SizedBox.shrink();
    final c = context.glowColors;

    final dateStr = AppDateUtils.dateToString(_selectedDay!);
    final summary = summaryMap[dateStr];
    final fastingConfig = ref.watch(fastingNotifierProvider);
    final fastingEntry = fastingConfig.enabled
        ? fastingConfig.history
            .cast<FastingLogEntry?>()
            .firstWhere((e) => e?.date == dateStr, orElse: () => null)
        : null;
    final hasDetailContent =
        (summary != null && summary.hasAnyRecord) || fastingEntry != null;
    final selectedImages = summary != null
        ? _collectDayImages(context, summary)
        : const <_ImageData>[];

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // 点卡片空白处也能补记这一天：之前只有胶囊和空态按钮可点，
        // 卡片大面积区域点了没反应（读屏还会把整卡合成一个不可点节点）。
        onTap: () => showGlowRecordSheet(
          context,
          initialDate: _selectedDay,
        ),
        child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    AppDateUtils.formatDisplayDate(_selectedDay!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    AppDateUtils.getWeekdayName(_selectedDay!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (hasDetailContent)
                  GlowPressable(
                    semanticLabel: context.l10n.overviewLogThisDay,
                    onTap: () => showGlowRecordSheet(
                      context,
                      initialDate: _selectedDay,
                    ),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: c.coralSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            size: 16,
                            color: c.coralText,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            context.l10n.overviewLogThisDay,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: c.coralText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 24),

            if (!hasDetailContent) ...[
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.overviewNoRecordDay,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () => showGlowRecordSheet(
                          context,
                          initialDate: _selectedDay,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(context.l10n.overviewLogThisDay),
                      ),
                    ],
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
                      if (summary != null && summary.hasWeight)
                        _buildDetailItem(
                          Icons.monitor_weight_outlined,
                          context.l10n.moduleWeight,
                          weightUnit.format(summary.weight!.weight),
                          GlowColors.weight,
                          theme,
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRouter.weight,
                            arguments: {'initialDate': _selectedDay},
                          ),
                        ),

                      // 睡眠
                      if (summary != null && summary.hasSleep)
                        _buildDetailItem(
                          Icons.bedtime_outlined,
                          context.l10n.moduleSleep,
                          summary.isSleepAchieved!
                              ? context.l10n.overviewDayAchieved
                              : context.l10n.commonNotAchieved,
                          // 达标/未达标是状态，用语义色；
                          // 模块色只体现在左侧图标上
                          summary.isSleepAchieved!
                              ? c.chartAchieved
                              : c.chartNotAchieved,
                          theme,
                          iconColor: GlowColors.sleep,
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRouter.sleep,
                            arguments: {'initialDate': _selectedDay},
                          ),
                        ),

                      // 饮水
                      if (summary != null && summary.hasWater)
                        _buildDetailItem(
                          Icons.water_drop_outlined,
                          context.l10n.moduleWater,
                          summary.isWaterAchieved!
                              ? context.l10n.overviewDayAchieved
                              : context.l10n.commonNotAchieved,
                          summary.isWaterAchieved!
                              ? c.chartAchieved
                              : c.chartNotAchieved,
                          theme,
                          iconColor: GlowColors.water,
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRouter.water,
                            arguments: {'initialDate': _selectedDay},
                          ),
                        ),

                      // 饮食
                      if (summary != null && summary.hasMeals)
                        _buildDetailItem(
                          Icons.restaurant_outlined,
                          context.l10n.moduleMeal,
                          context.l10n.commonUnitMeals(summary.meals.length),
                          GlowColors.meal,
                          theme,
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRouter.meal,
                            arguments: {'initialDate': _selectedDay},
                          ),
                        ),

                      // 运动
                      if (summary != null && summary.hasExercises)
                        _buildDetailItem(
                          Icons.fitness_center_outlined,
                          context.l10n.moduleExercise,
                          context.l10n
                              .commonUnitTimes(summary.exercises.length),
                          GlowColors.exercise,
                          theme,
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRouter.exercise,
                            arguments: {'initialDate': _selectedDay},
                          ),
                        ),

                      // 轻断食
                      if (fastingEntry != null)
                        _buildDetailItem(
                          Icons.timelapse_rounded,
                          context.l10n.fastingTitle,
                          '${formatFastingDuration(context, Duration(minutes: fastingEntry.durationMinutes))}'
                          '${fastingEntry.reached ? ' · ${context.l10n.commonAchieved}' : ''}',
                          Theme.of(context).brightness == Brightness.dark
                              ? GlowColors.honey
                              : const Color(0xFF9A6B32),
                          theme,
                          onTap: () => showFastingSheet(context),
                        ),

                      if (selectedImages.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 80,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: selectedImages.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final imageData = selectedImages[index];
                              return _ImageThumbnail(
                                imagePath: imageData.path,
                                label: imageData.type,
                                heroTag: imageData.heroTag,
                                isSnack: imageData.isSnack,
                                allImages: selectedImages,
                                index: index,
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildDetailItem(
    IconData icon,
    String label,
    String value,
    Color color,
    ThemeData theme, {
    Color? iconColor,
    VoidCallback? onTap,
  }) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          Icon(icon, color: iconColor ?? color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      label: '$label: $value',
      child: GlowPressable(
        onTap: onTap,
        child: row,
      ),
    );
  }

  Widget _buildListView(
    List<DailySummary> summaries,
    FastingConfig fastingConfig,
  ) {
    final summaryMap = {for (final s in summaries) s.date: s};
    final fastingMap = fastingConfig.enabled
        ? {for (final e in fastingConfig.history) e.date: e}
        : const <String, FastingLogEntry>{};
    final allDates = <String>{
      ...summaryMap.keys,
      ...fastingMap.keys,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: allDates.length,
      cacheExtent: 500,
      itemBuilder: (context, index) {
        final dateStr = allDates[index];
        return _DaySummaryCard(
          summary: summaryMap[dateStr] ?? DailySummary(date: dateStr),
          fastingEntry: fastingMap[dateStr],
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
                      Icons.calendar_today_outlined, GlowColors.coral),
                  _StatItem(context.l10n.overviewWeightRecords,
                      context.l10n.commonUnitTimes(stats.weightRecords),
                      Icons.monitor_weight_outlined, GlowColors.weight),
                ],
              ),
              const SizedBox(height: 16),
              _StatSection(
                title: context.l10n.overviewCheckInStats,
                items: [
                  _StatItem(
                      context.l10n.overviewEarlySleepCheckIn,
                      stats.totalDays == 0
                          ? context.l10n.overviewNotRecordedYet
                          : ltrNumber(context.l10n.overviewAchievedOfTotal(
                              stats.sleepAchieved, stats.totalDays)),
                      Icons.bedtime_outlined,
                      GlowColors.sleep),
                  _StatItem(
                      context.l10n.overviewWaterCheckIn,
                      stats.totalDays == 0
                          ? context.l10n.overviewNotRecordedYet
                          : ltrNumber(context.l10n.overviewAchievedOfTotal(
                              stats.waterAchieved, stats.totalDays)),
                      Icons.water_drop_outlined,
                      GlowColors.water),
                  // 三项统一为「达标天数 / 已记录天数」：原先运动只给一个
                  // 「X 天」，读者无法判断分母，与相邻两项口径也不一致。
                  _StatItem(
                      context.l10n.overviewExerciseCheckIn,
                      stats.totalDays == 0
                          ? context.l10n.overviewNotRecordedYet
                          : ltrNumber(context.l10n.overviewAchievedOfTotal(
                              stats.exerciseDays, stats.totalDays)),
                      Icons.fitness_center_outlined,
                      GlowColors.exercise),
                ],
              ),
              const SizedBox(height: 16),
              _StatSection(
                title: context.l10n.overviewMealStats,
                items: [
                  _StatItem(context.l10n.mealTypeBreakfast,
                      context.l10n.commonUnitTimes(stats.breakfastCount),
                      Icons.wb_sunny_outlined, GlowColors.honey),
                  _StatItem(context.l10n.mealTypeLunch,
                      context.l10n.commonUnitTimes(stats.lunchCount),
                      Icons.light_mode_outlined, GlowColors.weight),
                  _StatItem(context.l10n.mealTypeDinner,
                      context.l10n.commonUnitTimes(stats.dinnerCount),
                      Icons.nightlight_outlined, GlowColors.sleep),
                  _StatItem(context.l10n.mealTypeSnack,
                      context.l10n.commonUnitTimes(stats.snackCount),
                      Icons.cookie_outlined, GlowColors.coral),
                  _StatItem(context.l10n.mealTypeBeverage,
                      context.l10n.commonUnitTimes(stats.beverageCount),
                      Icons.local_cafe_outlined, GlowColors.water),
                ],
              ),
              if (stats.snackCount > 0) ...[
                const SizedBox(height: 16),
                _StatSection(
                  title: context.l10n.overviewSnackDetails,
                  items: [
                    _StatItem(context.l10n.overviewSnackDays,
                        context.l10n.commonUnitDays(stats.snackDays),
                        Icons.calendar_month_outlined, GlowColors.coral),
                    _StatItem(
                        context.l10n.overviewDailyAverage,
                        context.l10n
                            .commonUnitTimes(stats.avgSnacksPerDay.round())
                            .replaceFirst(
                              RegExp(r'[0-9\u0660-\u0669]+'),
                              AppNumberFormat.decimal1(stats.avgSnacksPerDay),
                            ),
                        Icons.trending_up_outlined,
                        GlowColors.coral),
                    _StatItem(
                        context.l10n.overviewSnackRatio,
                        AppNumberFormat.percent1(stats.snackPercentage),
                        Icons.pie_chart_outline,
                        GlowColors.coral),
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

/// 日历标题栏右侧的「周 / 月」两段切换
class _CalendarFormatToggle extends StatelessWidget {
  final CalendarFormat format;
  final ValueChanged<CalendarFormat> onChanged;

  const _CalendarFormatToggle({required this.format, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final theme = Theme.of(context);
    final segments = [
      (format: CalendarFormat.week, label: context.l10n.calendarFormatWeek),
      (format: CalendarFormat.month, label: context.l10n.calendarFormatMonth),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: segments.map((s) {
          final selected = format == s.format;
          return Semantics(
            selected: selected,
            button: true,
            label: s.label,
            child: GlowPressable(
              onTap: () => onChanged(s.format),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 36),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: selected ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  s.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected ? c.coralText : c.inkSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ViewModeSegmentedBar extends StatelessWidget {
  final ViewMode mode;
  final ValueChanged<ViewMode> onChanged;

  const _ViewModeSegmentedBar({
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final theme = Theme.of(context);
    final segments = [
      (
        mode: ViewMode.calendar,
        icon: Icons.calendar_month_rounded,
        label: context.l10n.overviewCalendarView,
      ),
      (
        mode: ViewMode.list,
        icon: Icons.view_agenda_outlined,
        label: context.l10n.overviewListView,
      ),
      (
        mode: ViewMode.herbarium,
        icon: Icons.eco_outlined,
        label: context.l10n.plantHerbarium,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.hairline),
      ),
      child: Row(
        children: segments.map((s) {
          final selected = mode == s.mode;
          return Expanded(
            child: Semantics(
              selected: selected,
              button: true,
              label: s.label,
              child: GlowPressable(
                onTap: () => onChanged(s.mode),
                child: AnimatedContainer(
                  constraints: const BoxConstraints(minHeight: 40),
                  duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selected ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      s.icon,
                      size: 16,
                      color: selected ? c.coralText : c.inkSecondary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        s.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: selected ? c.ink : c.inkSecondary,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _DaySummaryCard extends ConsumerWidget {
  final DailySummary summary;
  final FastingLogEntry? fastingEntry;
  final int index;

  const _DaySummaryCard({
    required this.summary,
    this.fastingEntry,
    required this.index,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final weightUnit = ref.watch(weightUnitProvider);
    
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
            
            // 五个模块一视同仁：每格 = 模块色点 + 名称 + 状态。
            // 未记录统一灰色「—」，不再用空心图标占位——空心月亮/水滴
            // 长得像「记录过但没达标」，与真正未达标（红叉）混淆。
            LayoutBuilder(
              builder: (context, constraints) {
                final tileWidth = (constraints.maxWidth - 8) / 2;
                final sleepAchieved = summary.isSleepAchieved;
                final waterAchieved = summary.isWaterAchieved;
                final okColor = context.glowColors.successText;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.weight,
                      icon: Icons.monitor_weight_outlined,
                      label: context.l10n.moduleWeight,
                      value: summary.weight != null
                          ? weightUnit.format(summary.weight!.weight)
                          : null,
                      valueColor: context.glowColors.weightText,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.sleep,
                      icon: Icons.bedtime_outlined,
                      label: context.l10n.chartsSleepEarly,
                      value: sleepAchieved == null
                          ? null
                          : sleepAchieved
                              ? context.l10n.commonAchieved
                              : context.l10n.commonNotAchieved,
                      valueColor: sleepAchieved == true
                          ? okColor
                          : GlowColors.danger,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.water,
                      icon: Icons.water_drop_outlined,
                      label: context.l10n.moduleWater,
                      value: waterAchieved == null
                          ? null
                          : waterAchieved
                              ? context.l10n.commonAchieved
                              : context.l10n.commonNotAchieved,
                      valueColor: waterAchieved == true
                          ? okColor
                          : GlowColors.danger,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.meal,
                      icon: Icons.restaurant_rounded,
                      label: context.l10n.moduleMeal,
                      value: summary.meals.isNotEmpty
                          ? AppNumberFormat.decimal0(summary.meals.length)
                          : null,
                      valueColor: context.glowColors.coralText,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.exercise,
                      icon: Icons.fitness_center_rounded,
                      label: context.l10n.moduleExercise,
                      value: summary.exercises.isNotEmpty
                          ? AppNumberFormat.decimal0(summary.exercises.length)
                          : null,
                      valueColor: okColor,
                    ),
                  ],
                );
              },
            ),

            // 餐别细分 / 断食时长
            //
            // 下方缩略图只收录**有照片**的记录，纯文字补记在总览里
            // 完全不可见。这里补一份按餐别的计数，让文字记录也能被读到。
            //
            // 原来这里还有一条粉色「吃了 N 次零食」提示条，
            // 有了餐别计数后「零食 2」已经说明了同一件事，
            // 两条并排是重复信息，故移除。
            if (summary.meals.isNotEmpty || fastingEntry != null) ...[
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
                  if (fastingEntry != null)
                    _buildCountChip(
                      context,
                      icon: Icons.timelapse_rounded,
                      label:
                          '${context.l10n.fastingTitle} ${formatFastingDuration(context, Duration(minutes: fastingEntry!.durationMinutes))}',
                      accent: Theme.of(context).brightness == Brightness.dark
                          ? GlowColors.honey
                          : const Color(0xFF9A6B32),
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

  Widget _buildImageThumbnails(BuildContext context) {
    final allImages = _collectDayImages(context, summary);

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
            isSnack: imageData.isSnack,
            allImages: allImages,
            index: index,
          );
        },
      ),
    );
  }
}

List<_ImageData> _collectDayImages(
  BuildContext context,
  DailySummary summary, {
  String tagPrefix = 'overview',
}) {
  final allImages = <_ImageData>[];

  // 只收集真正有照片的记录。
  for (int i = 0; i < summary.meals.length; i++) {
    final path = summary.meals[i].imagePath;
    if (path.isEmpty) continue;
    allImages.add(_ImageData(
      path: path,
      type: summary.meals[i].mealLabel,
      heroTag: '${tagPrefix}_meal_${summary.date}_$i',
      isSnack: summary.meals[i].mealType == MealType.snack,
    ));
  }

  for (int i = 0; i < summary.exercises.length; i++) {
    final path = summary.exercises[i].imagePath;
    if (path.isEmpty) continue;
    allImages.add(_ImageData(
      path: path,
      type: context.l10n.moduleExercise,
      heroTag: '${tagPrefix}_exercise_${summary.date}_$i',
      isSnack: false,
    ));
  }

  return allImages;
}

class _ImageData {
  final String path;
  final String type;
  final String heroTag;
  final bool isSnack;

  _ImageData({
    required this.path,
    required this.type,
    required this.heroTag,
    required this.isSnack,
  });
}

class _ImageThumbnail extends StatelessWidget {
  final String imagePath;
  final String label;
  final String heroTag;
  final bool isSnack;
  final List<_ImageData> allImages;
  final int index;

  const _ImageThumbnail({
    required this.imagePath,
    required this.label,
    required this.heroTag,
    required this.isSnack,
    required this.allImages,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final c = context.glowColors;

    // 尝试同步获取路径
    final syncPath = FileService.instance.getFullPathSync(imagePath);

    return GlowPressable(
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
                border: isSnack
                    ? Border.all(
                        color: GlowColors.coral.withValues(alpha: 0.55),
                        width: 2,
                      )
                    : null,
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
              color: isSnack ? c.coralText : colorScheme.onSurfaceVariant,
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
        'imagePaths': allImages.map((e) => e.path).toList(),
        'heroTags': allImages.map((e) => e.heroTag).toList(),
        'initialIndex': index,
      },
    );
  }
}

/// 列表视图里的单个模块指标格：色点 + 模块名 + 值 / 状态
class _MetricTile extends StatelessWidget {
  final double width;
  final Color color;
  final IconData icon;
  final String label;
  /// null 表示未记录，显示灰色「—」
  final String? value;
  final Color valueColor;

  const _MetricTile({
    required this.width,
    required this.color,
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.glowColors;
    final hasValue = value != null;
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.sunken,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    hasValue ? value! : '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: hasValue ? FontWeight.w600 : FontWeight.w500,
                      color: hasValue ? valueColor : c.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 圆环记录指示器绘制器
class _RecordRingPainter extends CustomPainter {
  final DailySummary? summary;
  final bool hasFasting;
  final Color ringColor;

  _RecordRingPainter({
    this.summary,
    this.hasFasting = false,
    required this.ringColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;
    const strokeWidth = 2.2;
    const gapAngle = 0.16; // 弧段之间的间隙（弧度）

    final s = summary;
    // 每记了一类画一段弧：体重（棕）、睡眠（深棕褐）、饮水（橄榄）、
    // 餐（珊瑚）、运动（绿）、断食（蜂蜜）。一眼能分辨「只记了体重」
    // 和「五类记全」，而不再是有记录就画同一整环。
    final recordTypes = <({bool hasRecord, Color color})>[
      (hasRecord: s?.hasWeight ?? false, color: GlowColors.weight),
      (hasRecord: s?.hasSleep ?? false, color: GlowColors.sleep),
      (hasRecord: s?.hasWater ?? false, color: GlowColors.water),
      (hasRecord: s?.hasMeals ?? false, color: GlowColors.meal),
      (hasRecord: s?.hasExercises ?? false, color: GlowColors.exercise),
      (hasRecord: hasFasting, color: GlowColors.honey),
    ];

    final activeRecords = recordTypes.where((r) => r.hasRecord).toList();
    if (activeRecords.isEmpty) return;

    if (activeRecords.length == 1) {
      // 只记录了一类：画整环，并用该类自己的颜色
      final paint = Paint()
        ..color = activeRecords.first.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawCircle(center, radius, paint);
      return;
    }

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
    return oldDelegate.summary != summary ||
        oldDelegate.hasFasting != hasFasting ||
        oldDelegate.ringColor != ringColor;
  }
}
