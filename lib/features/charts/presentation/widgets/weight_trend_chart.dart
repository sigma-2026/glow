import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/data/models/weight_record.dart';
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
    
    final weightRecords = ref.watch(weightNotifierProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 时间范围选择
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildRangeChip(context.l10n.chartsRange7, 7),
                  _buildRangeChip(context.l10n.chartsRange30, 30),
                  _buildRangeChip(context.l10n.chartsRange90, 90),
                  _buildRangeChip(context.l10n.chartsRangeAll, 0),
                ],
              ),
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
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                              ),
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
                  
                  return _buildChart(context, filteredRecords);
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
              
              return _buildStatistics(context, filteredRecords);
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildRangeChip(String label, int days) {
    return ChoiceChip(
      label: Text(label),
      selected: _selectedRange == days,
      onSelected: (selected) {
        if (selected) {
          setState(() => _selectedRange = days);
        }
      },
    );
  }

  List<WeightRecord> _filterRecords(List<WeightRecord> records) {
    if (_selectedRange == 0) {
      // 全部数据也需按日期升序排列，确保时间轴与变化值方向正确
      return [...records]..sort((a, b) => a.date.compareTo(b.date));
    }
    
    final cutoffDate = DateTime.now().subtract(Duration(days: _selectedRange));
    return records.where((r) => r.dateTime.isAfter(cutoffDate)).toList()
      ..sort((a, b) => a.date.compareTo(b.date)); // 按日期升序排列
  }

  Widget _buildChart(BuildContext context, List<WeightRecord> records) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    // 准备图表数据
    final spots = <FlSpot>[];
    for (int i = 0; i < records.length; i++) {
      spots.add(FlSpot(i.toDouble(), records[i].weight));
    }
    
    // 计算 Y 轴范围
    //
    // 关键：先按「好看的刻度」把上下界对齐到 interval 的整数倍，
    // 再让 fl_chart 只画这 5 个等距刻度。
    // 原来用 minWeight-2 / maxWeight+2 配 interval:2 会产生
    // 69/70/72/73 这种非等差、且中间刻度缺失的轴，读数不可信。
    final weights = records.map((r) => r.weight).toList();
    final rawMin = weights.reduce((a, b) => a < b ? a : b);
    final rawMax = weights.reduce((a, b) => a > b ? a : b);

    // 刻度密度按实际波动决定。
    //
    // 旧实现无论数据多平稳都强行留 4kg 高度：
    // 只有一条 62.0kg 的记录时，轴画成 61-65kg，数据点贴边，
    // 4/5 的绘图区是空白，看起来像「体重在剧烈波动」。
    // 现在先按真实波动取窗口（最小 ±1kg），再对齐到 0.5kg 步长。
    final dataSpan = rawMax - rawMin;
    final span = dataSpan < 2 ? 2.0 : dataSpan * 1.4;
    final rawStep = span / 4;
    final step = (rawStep * 2).ceil() / 2;
    final lowerAligned = (rawMin / step).floor() * step;
    final minWeight =
        (rawMin - lowerAligned).abs() < 0.001 ? lowerAligned - step : lowerAligned;
    final maxWeight = minWeight + step * 4;

    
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
                    reservedSize: 48,
                    getTitlesWidget: (value, meta) {
                      // 只显示落在轴上的整数刻度，避免 73.5 这种半档标签
                      // 'kg' 与数字之间留空格，与卡片里其它读数一致
                      return SideTitleWidget(
                        axisSide: meta.axisSide,
                        space: 6,
                        child: Text(
                          ltrNumber('${AppNumberFormat.decimal1(value)} kg'),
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
              minX: 0,
              maxX: (records.length - 1).toDouble(),
              minY: minWeight,
              maxY: maxWeight,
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
                        ltrNumber(
                            '$dateLabel\n${AppNumberFormat.decimal1(record.weight)} kg'),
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
        // X 轴日期：单独一行，用 spaceBetween 均匀铺开。
        // 左边距 48 与左轴刻度宽度对齐，右边距 8 给最后一个标签留位置；
        // 用 Flexible + FittedBox，任何语言/字号下都不会被裁掉。
        Padding(
          padding: const EdgeInsets.only(left: 48, right: 8, top: 8),
          // 标签数量按可用宽度自适应，保证**一行放得下**。
          //
          // 360dp 宽扣掉左右边距后约 300dp；一个 'Nov 29' 约 46dp，
          // 加 8dp 间距可放 5 个。6 个就必须换行，时间轴会出现
          // 「Nov 29 单独挂在第二行」的断层。所以这里按宽度算上限，
          // 超了就进一步抽稀（而不是换行或裁切）。
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final label in _axisLabels(context, records))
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
      ],
    );
  }

  /// 图上要显示的日期标签（与被跳过的刻度一一对应）。
  ///
  /// 与原来 fl_chart 的 `_getBottomInterval` 保持同一套间隔，
  /// 但由我们自己布局，首尾不会溢出、也不会互相重叠。
  List<String> _axisLabels(BuildContext context, List<WeightRecord> records) {
    // 可用宽度扣掉左轴 48dp 与右内边距 8dp
    final available = (MediaQuery.sizeOf(context).width - 16 * 2 - 48 - 8)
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

  Widget _buildStatistics(BuildContext context, List<WeightRecord> records) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final weights = records.map((r) => r.weight).toList();
    final minWeight = weights.reduce((a, b) => a < b ? a : b);
    final maxWeight = weights.reduce((a, b) => a > b ? a : b);
    final avgWeight = weights.reduce((a, b) => a + b) / weights.length;
    
    // 计算变化
    double change = 0;
    if (records.length >= 2) {
      change = records.last.weight - records.first.weight;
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
                    ltrNumber('${AppNumberFormat.decimal1(minWeight)} kg'),
                    Colors.green,
                    Icons.arrow_downward_rounded,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    context,
                    context.l10n.chartsAvg,
                    ltrNumber('${AppNumberFormat.decimal1(avgWeight)} kg'),
                    colorScheme.primary,
                    Icons.horizontal_rule_rounded,
                  ),
                ),
                Expanded(
                  child: _buildStatItem(
                    context,
                    context.l10n.chartsMax,
                    ltrNumber('${AppNumberFormat.decimal1(maxWeight)} kg'),
                    Colors.red,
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
                      change > 0
                          ? Icons.trending_up_rounded
                          : change < 0
                              ? Icons.trending_down_rounded
                              : Icons.trending_flat_rounded,
                      color: change > 0
                          ? Colors.red
                          : change < 0
                              ? Colors.green
                              : colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      // 符号必须与图标同源判断（都用 change 的正负）。
                      // 旧写法 `change >= 0 ? '+' : ''` 配上 `change.abs()`，
                      // 下降时会渲染成没有负号的 '+0.4'，和旁边的绿色
                      // 下降箭头自相矛盾（docs/audit-2026-11-29 B-3）。
                      ltrNumber(
                        '${change > 0 ? '+' : change < 0 ? '−' : ''}'
                        '${AppNumberFormat.decimal1(change.abs())} kg',
                      ),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: change > 0
                            ? Colors.red
                            : change < 0
                                ? Colors.green
                                : colorScheme.onSurface,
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
