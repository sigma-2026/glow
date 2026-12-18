import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/data/models/weight_record.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';

/// 体重趋势图
class WeightTrendChart extends ConsumerStatefulWidget {
  const WeightTrendChart({super.key});

  @override
  ConsumerState<WeightTrendChart> createState() => _WeightTrendChartState();
}

class _WeightTrendChartState extends ConsumerState<WeightTrendChart> {
  int _selectedRange = 30; // 默认显示30天

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final gc = context.glowColors;

    final weightRecords = ref.watch(weightNotifierProvider);
    final weightUnit = ref.watch(weightUnitProvider);
    final goalAsync = ref.watch(weightGoalProvider);
    final goalTarget = goalAsync.valueOrNull != null
        ? weightUnit.fromKg(goalAsync.valueOrNull!.target)
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 时间范围选择（暖色分段胶囊）
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: gc.sunken,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: gc.hairline),
            ),
            child: Row(
              children: [
                _buildRangeChip(context.l10n.chartsRange7, 7),
                _buildRangeChip(context.l10n.chartsRange30, 30),
                _buildRangeChip(context.l10n.chartsRange90, 90),
                _buildRangeChip(context.l10n.chartsRangeAll, 0),
              ],
            ),
          ),
          const SizedBox(height: 16),
          
          // 图表
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: weightRecords.when(
                data: (records) {
                  if (records.isEmpty) {
                    return SizedBox(
                      height: 300,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.show_chart_rounded,
                              size: 48,
                              color: colorScheme.onSurfaceVariant.withOpacity(0.5),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              context.l10n.chartsNoWeightData,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              context.l10n.chartsRecordWeightHint,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => showGlowRecordSheet(
                                context,
                                initialType: GlowRecordType.weight,
                              ),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text(context.l10n.weightEmptyCta),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  
                  // 根据选择的范围过滤数据
                  final filteredRecords = _filterRecords(records);
                  
                  if (filteredRecords.isEmpty) {
                    return SizedBox(
                      height: 300,
                      child: Center(
                        child: Text(
                          context.l10n.chartsNoDataInRange,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }
                  
                  return _buildChart(
                    context,
                    filteredRecords,
                    weightUnit,
                    goalTarget,
                  );
                },
                loading: () => const SizedBox(
                  height: 300,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, __) => SizedBox(
                  height: 300,
                  child: Center(child: Text(context.l10n.commonLoadFailed)),
                ),
              ),
            ),
          ),
          
          const SizedBox(height: 16),
          
          // 统计信息
          weightRecords.when(
            data: (records) {
              final filteredRecords = _filterRecords(records);
              if (filteredRecords.isEmpty) return const SizedBox.shrink();

              return _buildStatistics(
                context,
                filteredRecords,
                weightUnit,
                goalAsync.valueOrNull?.target,
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildRangeChip(String label, int days) {
    final gc = context.glowColors;
    final theme = Theme.of(context);
    final selected = _selectedRange == days;
    return Expanded(
      child: GlowPressable(
        onTap: () => setState(() => _selectedRange = days),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? gc.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? gc.ink : gc.inkSecondary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  List<WeightRecord> _filterRecords(List<WeightRecord> records) {
    if (_selectedRange == 0) {
      // 全部数据也需按日期升序排列，确保时间轴与变化值方向正确
      return [...records]..sort((a, b) => a.date.compareTo(b.date));
    }

    final now = DateTime.now();
    final cutoff =
        DateTime(now.year, now.month, now.day - (_selectedRange - 1));
    return records
        .where((r) => !AppDateUtils.stringToDate(r.date).isBefore(cutoff))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date)); // 按日期升序排列
  }

  Widget _buildChart(
    BuildContext context,
    List<WeightRecord> records,
    WeightUnit unit,
    double? goalTarget,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // 准备图表数据
    final spots = <FlSpot>[];
    for (int i = 0; i < records.length; i++) {
      spots.add(FlSpot(i.toDouble(), unit.fromKg(records[i].weight)));
    }

    // 计算 Y 轴范围（目标过远时不挤压真实波动）
    final recordVals = [for (final r in records) unit.fromKg(r.weight)];
    final dataMin = recordVals.reduce((a, b) => a < b ? a : b);
    final dataMax = recordVals.reduce((a, b) => a > b ? a : b);
    final minSpan = unit == WeightUnit.lb ? 1.8 : 0.8;
    final actualDataSpan =
        (dataMax - dataMin).abs() < minSpan ? minSpan : (dataMax - dataMin);
    final includeGoalInScale = goalTarget != null &&
        (goalTarget - dataMax) <= actualDataSpan * 3 &&
        (dataMin - goalTarget) <= actualDataSpan * 3;
    final weights = [
      ...recordVals,
      if (includeGoalInScale) goalTarget,
    ];
    final rawMin = weights.reduce((a, b) => a < b ? a : b);
    final rawMax = weights.reduce((a, b) => a > b ? a : b);

    final dataSpan = rawMax - rawMin;
    final bool singlePoint = records.length <= 1 && !includeGoalInScale;
    final double step;
    final double minWeight;
    final double maxWeight;
    if (singlePoint) {
      step = 1.0;
      minWeight = ((rawMin / step).floor() * step) - step * 2;
      maxWeight = minWeight + step * 4;
    } else {
      final span = dataSpan < 2 ? 2.0 : dataSpan * 1.4;
      final rawStep = span / 4;
      step = (rawStep * 2).ceil() / 2;
      final lowerAligned = (rawMin / step).floor() * step;
      minWeight = (rawMin - lowerAligned).abs() < 0.001
          ? lowerAligned - step
          : lowerAligned;
      var top = minWeight + step * 4;
      while (top <= rawMax + 0.001) {
        top += step;
      }
      maxWeight = top;
    }
    final yAxisWidth = unit == WeightUnit.lb ? 62.0 : 54.0;

    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.chartsWeightTrend,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 250,
          child: LineChart(
            LineChartData(
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: step,
                getDrawingHorizontalLine: (value) {
                  return FlLine(
                    color: colorScheme.outlineVariant.withOpacity(0.5),
                    strokeWidth: 1,
                  );
                },
              ),
              titlesData: FlTitlesData(
                show: true,
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                // 底部日期标签不由 fl_chart 绘制。
                //
                // fl_chart 以刻度为锚点居中放标签，首尾那两个必然
                // 溢出绘图区被裁掉（'Nov 29' → 'Nov 2'）；改用
                // fitInside 推回来后又会和相邻标签叠成一坨
                // （实测 'Nov 2Nov 29'）。两轮都试过，见
                // docs/audit-2026-11-29 M-1。
                // 改成在图表下方单独排一行标签（_buildAxisLabels），
                // 布局完全由我们控制。
                bottomTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: step,
                    reservedSize: yAxisWidth,
                    getTitlesWidget: (value, meta) {
                      return SideTitleWidget(
                        axisSide: meta.axisSide,
                        space: 6,
                        child: Text(
                          ltrNumber(
                            '${AppNumberFormat.decimal1(value)} ${unit.localizedSymbol}',
                          ),
                          maxLines: 1,
                          softWrap: false,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              minX: records.length == 1 ? -0.5 : 0,
              maxX: records.length == 1 ? 0.5 : (records.length - 1).toDouble(),
              minY: minWeight,
              maxY: maxWeight,
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  if (includeGoalInScale)
                    HorizontalLine(
                      y: goalTarget,
                      color: context.glowColors.chartAchieved,
                      strokeWidth: 1.5,
                      dashArray: const [6, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: context.glowColors.chartAchieved,
                        ),
                        labelResolver: (_) => unit.formatValue(
                          unit.toKg(goalTarget),
                        ),
                      ),
                    ),
                ],
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  curveSmoothness: 0.3,
                  color: colorScheme.primary,
                  barWidth: 3,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: records.length <= 30,
                    getDotPainter: (spot, percent, barData, index) {
                      return FlDotCirclePainter(
                        radius: 4,
                        color: colorScheme.primary,
                        strokeWidth: 2,
                        strokeColor: colorScheme.surface,
                      );
                    },
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        colorScheme.primary.withOpacity(0.3),
                        colorScheme.primary.withOpacity(0.0),
                      ],
                    ),
                  ),
                ),
              ],
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  tooltipBgColor: colorScheme.inverseSurface,
                  tooltipRoundedRadius: 8,
                  getTooltipItems: (touchedSpots) {
                    return touchedSpots.map((spot) {
                      final record = records[spot.x.toInt()];
                      // tooltip 里也要本地化：库里是 yyyy-MM-dd，
                      // 直接显示会在德语界面露出「2026-11-18」，
                      // 阿语 RTL 下还会方向反转。
                      final dateLabel = AppDateUtils.formatDisplayDate(
                          AppDateUtils.stringToDate(record.date));
                      return LineTooltipItem(
                        '$dateLabel\n${unit.format(record.weight)}',
                        TextStyle(
                          color: colorScheme.onInverseSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
            ),
          ),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: EdgeInsets.only(left: yAxisWidth, right: 8, top: 8),
            child: Row(
              mainAxisAlignment: records.length == 1
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                for (final label in _axisLabels(context, records, yAxisWidth))
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (goalTarget != null && !includeGoalInScale) ...[
          const SizedBox(height: 10),
          Text(
            context.l10n.weightGoalToGo(
              unit.format(unit.toKg(goalTarget)),
              unit.format((unit.toKg(goalTarget) - records.last.weight).abs()),
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  /// 图上要显示的日期标签（与被跳过的刻度一一对应）。
  List<String> _axisLabels(
    BuildContext context,
    List<WeightRecord> records,
    double yAxisWidth,
  ) {
    final available =
        (MediaQuery.sizeOf(context).width - 16 * 2 - yAxisWidth - 8)
            .clamp(120.0, double.infinity);
    // 单个标签的保守估计宽度（'Nov 29' / '11月29日' 一类取较宽者）
    const labelWidth = 52.0;
    const gap = 8.0;
    final maxLabels = (available / (labelWidth + gap)).floor().clamp(2, 30);

    var interval = _getBottomInterval(records.length).toInt().clamp(1, 999);
    // 抽稀到不超过 maxLabels
    while (records.isNotEmpty &&
        ((records.length - 1) ~/ interval) + 1 > maxLabels) {
      interval++;
    }
    final labels = <String>[];
    for (var i = 0; i < records.length; i += interval) {
      labels.add(AppDateUtils.formatShortMonthDay(records[i].dateTime));
    }
    // 末条记录若不在间隔上，补一个，否则时间轴看起来「没截到最新」
    if (records.isNotEmpty &&
        (records.length - 1) % interval != 0 &&
        labels.isNotEmpty) {
      labels[labels.length - 1] =
          AppDateUtils.formatShortMonthDay(records.last.dateTime);
    }
    return labels;
  }

  double _getBottomInterval(int dataLength) {
    if (dataLength <= 7) return 1;
    if (dataLength <= 30) return 5;
    if (dataLength <= 90) return 15;
    return 30;
  }

  Widget _buildStatistics(
    BuildContext context,
    List<WeightRecord> records,
    WeightUnit unit,
    double? goalKg,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final gc = context.glowColors;

    if (records.length < 2) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.monitor_weight_outlined,
                  color: context.glowColors.coralText, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.chartsStatistics,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unit.format(records.first.weight),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Text(
                  context.l10n.chartsNeedTwoPoints,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final weights = records.map((r) => r.weight).toList();
    final minWeight = weights.reduce((a, b) => a < b ? a : b);
    final maxWeight = weights.reduce((a, b) => a > b ? a : b);
    final avgWeight = weights.reduce((a, b) => a + b) / weights.length;

    double? displayDelta;
    if (records.length >= 2) {
      final firstRounded = (unit.fromKg(records.first.weight) * 10).round();
      final lastRounded = (unit.fromKg(records.last.weight) * 10).round();
      displayDelta = (lastRounded - firstRounded) / 10.0;
    }
    final isGainGoal =
        goalKg != null && records.isNotEmpty && goalKg > records.first.weight + 0.05;
    final Color changeColor;
    if (displayDelta == null || displayDelta == 0) {
      changeColor = colorScheme.onSurfaceVariant;
    } else if (isGainGoal ? displayDelta > 0 : displayDelta < 0) {
      changeColor = gc.successText;
    } else {
      changeColor = gc.chartNotAchieved;
    }
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.chartsStatistics,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildStatItem(
                    context,
                    context.l10n.chartsMin,
                    unit.format(minWeight),
                    isGainGoal ? gc.chartNotAchieved : gc.successText,
                    Icons.arrow_downward_rounded,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    context,
                    context.l10n.chartsAvg,
                    unit.format(avgWeight),
                    colorScheme.primary,
                    Icons.horizontal_rule_rounded,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    context,
                    context.l10n.chartsMax,
                    unit.format(maxWeight),
                    isGainGoal ? gc.successText : gc.chartNotAchieved,
                    Icons.arrow_upward_rounded,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  context.l10n.chartsPeriodChange,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      displayDelta == null
                          ? Icons.trending_flat_rounded
                          : displayDelta > 0
                              ? Icons.trending_up_rounded
                              : displayDelta < 0
                                  ? Icons.trending_down_rounded
                                  : Icons.trending_flat_rounded,
                      color: changeColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      displayDelta == null
                          ? '—'
                          : ltrNumber(
                              '${AppNumberFormat.signed1(displayDelta)} ${unit.localizedSymbol}',
                            ),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: displayDelta == null
                            ? colorScheme.onSurfaceVariant
                            : displayDelta == 0
                                ? colorScheme.onSurface
                                : changeColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(
    BuildContext context,
    String label,
    String value,
    Color color,
    IconData icon,
  ) {
    final theme = Theme.of(context);
    
    return Column(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
