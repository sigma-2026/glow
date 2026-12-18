import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/services/date_change_service.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:glow_app/data/models/weight_record.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';

/// 体重页
///
/// 用户来这里只想知道一个问题：我在变轻还是变重。
/// 所以趋势图是主角，日历不该占掉上半屏 ——
/// 上半屏恰恰是单手最难够到的地方。
class WeightPage extends ConsumerStatefulWidget {
  final DateTime? initialDate;

  const WeightPage({super.key, this.initialDate});

  @override
  ConsumerState<WeightPage> createState() => _WeightPageState();
}

enum _Range {
  week(7),
  month(30),
  quarter(90),
  all(0);

  final int days;
  const _Range(this.days);

  String get label {
    switch (this) {
      case _Range.week:
        return AppLocales.current.weightRange7;
      case _Range.month:
        return AppLocales.current.weightRange30;
      case _Range.quarter:
        return AppLocales.current.weightRange90;
      case _Range.all:
        return AppLocales.current.weightRangeAll;
    }
  }
}

class _WeightPageState extends ConsumerState<WeightPage> {
  _Range _range = _Range.month;
  bool _showAllHistory = false;
  String? _highlightedDateStr;

  @override
  void initState() {
    super.initState();
    if (widget.initialDate != null) {
      _highlightedDateStr = AppDateUtils.dateToString(widget.initialDate!);
      _showAllHistory = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dateChangeEventProvider);
    final gc = context.glowColors;
    final async = ref.watch(weightNotifierProvider);

    return Scaffold(
      // 跟随主题：深色下是暖调深色，不是纯白
      backgroundColor: gc.canvas,
      body: SafeArea(
        bottom: false,
        child: async.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation(GlowColors.coral),
            ),
          ),
          error: (_, __) =>
              Center(child: Text(context.l10n.commonLoadFailed)),
          data: (records) => _buildBody(records),
        ),
      ),
      bottomNavigationBar: GlowThumbBar(
        primaryAction: GlowPrimaryAction(
          icon: Icons.add_rounded,
          label: context.l10n.weightRecordButton,
          onTap: () => showGlowRecordSheet(
            context,
            initialType: GlowRecordType.weight,
            initialDate: widget.initialDate,
          ),
        ),
      ),
    );
  }

  List<WeightRecord> _filtered(List<WeightRecord> records) {
    // records 从仓库出来是最新在前
    if (_range == _Range.all) return records.reversed.toList();
    final cutoff = DateTime.now().subtract(Duration(days: _range.days - 1));
    return records
        .where((r) => AppDateUtils.stringToDate(r.date).isAfter(cutoff) ||
            AppDateUtils.dateToString(cutoff) == r.date)
        .toList()
        .reversed
        .toList();
  }

  Widget _buildBody(List<WeightRecord> all) {
    final list = _filtered(all);
    final latest = all.isNotEmpty ? all.first : null;
    final unit = ref.watch(weightUnitProvider);
    final goal = ref.watch(weightGoalProvider).valueOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      physics: const BouncingScrollPhysics(),
      children: [
        _buildNav(),
        const SizedBox(height: 16),
        _buildHero(latest, list, unit, goal),
        const SizedBox(height: 12),
        _buildChartCard(list, unit, goal),
        const SizedBox(height: 12),
        // 少于 3 条时平均/最高/最低基本是同一个数，纯属凑数
        if (list.length >= 3) _buildStats(list, unit),
        const SizedBox(height: 20),
        _buildHistory(all, unit),
      ],
    );
  }

  Widget _buildNav() {
    final gc = context.glowColors;
    // 只放标题。返回按钮移到底部操作条 ——
    // 左上角单手够不到，和「操作都在拇指区」的原则冲突。
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        context.l10n.weightTitle,
        style: TextStyle(
          fontFamily: GlowFonts.display,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: gc.ink,
        ),
      ),
    );
  }

  Widget _buildHero(
    WeightRecord? latest,
    List<WeightRecord> list,
    WeightUnit unit,
    WeightGoal? goal,
  ) {
    final gc = context.glowColors;
    final gt = context.glowText;
    double? displayDelta;
    if (list.length >= 2) {
      final firstRounded = (unit.fromKg(list.first.weight) * 10).round();
      final lastRounded = (unit.fromKg(list.last.weight) * 10).round();
      displayDelta = (lastRounded - firstRounded) / 10.0;
    }
    final isGainGoal = goal != null &&
        list.isNotEmpty &&
        goal.target > list.first.weight + 0.05;
    final isPositiveTrend = displayDelta == null
        ? true
        : (isGainGoal ? displayDelta >= 0 : displayDelta <= 0);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: gc.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.weightCurrent, style: gt.label),
          const SizedBox(height: 4),
          // 数值 + 单位整体 LTR：阿语下 bidi 会把「60.1 kg」重排成
          // 「kg 60.1」，读数顺序与 LTR 用户不一致。
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      latest == null ? '--' : unit.formatValue(latest.weight),
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: GlowFonts.display,
                        fontSize: 46,
                        fontWeight: FontWeight.w600,
                        color: gc.ink,
                        height: 1.02,
                        letterSpacing: -1.2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6, bottom: 7),
                  child: Text(unit.localizedSymbol, style: gt.secondary),
                ),
              ],
            ),
          ),
          if (displayDelta != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: isPositiveTrend ? gc.successSoft : gc.mealSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                context.l10n.weightCompareHintUnit(
                  _range.label,
                  AppNumberFormat.signed1(displayDelta),
                  unit.localizedSymbol,
                ),
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isPositiveTrend ? gc.successText : gc.coralText,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChartCard(
    List<WeightRecord> list,
    WeightUnit unit,
    WeightGoal? goal,
  ) {
    final gc = context.glowColors;
    final gt = context.glowText;
    final targetDisplay = goal != null ? unit.fromKg(goal.target) : null;
    final displayWeights = [
      for (final r in list) unit.fromKg(r.weight),
    ];
    final minSpan = unit == WeightUnit.lb ? 1.8 : 0.8;
    final dataMin = displayWeights.isEmpty
        ? 0.0
        : displayWeights.reduce((a, b) => a < b ? a : b);
    final dataMax = displayWeights.isEmpty
        ? 0.0
        : displayWeights.reduce((a, b) => a > b ? a : b);
    final dataSpan = (dataMax - dataMin).abs() < minSpan
        ? minSpan
        : (dataMax - dataMin);
    final includeGoalInScale = targetDisplay != null &&
        (targetDisplay - dataMax) <= dataSpan * 3 &&
        (dataMin - targetDisplay) <= dataSpan * 3;
    final rawValues = [
      ...displayWeights,
      if (includeGoalInScale) targetDisplay,
    ];
    final rawMin =
        rawValues.isEmpty ? 0.0 : rawValues.reduce((a, b) => a < b ? a : b);
    final rawMax =
        rawValues.isEmpty ? 0.0 : rawValues.reduce((a, b) => a > b ? a : b);
    final double axisMin;
    final double axisMax;
    if ((rawMax - rawMin).abs() < minSpan) {
      final mid = (rawMin + rawMax) / 2;
      axisMin = mid - minSpan / 2;
      axisMax = mid + minSpan / 2;
    } else {
      axisMin = rawMin;
      axisMax = rawMax;
    }
    final yAxisWidth = unit == WeightUnit.lb ? 54.0 : 44.0;
    final goalBadgeText = targetDisplay != null
        ? '${context.l10n.weightGoalTargetLabel} ${unit.format(goal!.target)}'
        : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: gc.surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _range.days == 0
                        ? context.l10n.weightChartAll
                        : context.l10n.weightChartRecent(_range.days),
                    style: gt.sectionTitle,
                  ),
                  if (goalBadgeText != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: gc.successSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        goalBadgeText,
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: gc.successText,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              _buildRangeChips(),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 140,
            child: list.length < 2
                ? Center(
                    child:
                        Text(context.l10n.weightNoTrendHint, style: gt.caption),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: yAxisWidth,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ltrNumber(AppNumberFormat.decimal1(axisMax)),
                                maxLines: 1,
                                style: gt.label,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                ltrNumber(AppNumberFormat.decimal1(axisMin)),
                                maxLines: 1,
                                style: gt.label,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _WeightChartPainter(
                            weights: displayWeights,
                            axisMin: axisMin,
                            axisMax: axisMax,
                            targetValue:
                                includeGoalInScale ? targetDisplay : null,
                            goalLabel: includeGoalInScale
                                ? AppNumberFormat.decimal1(targetDisplay)
                                : null,
                            achievedColor: gc.chartAchieved,
                            gridColor: gc.sunken,
                            dotFill: gc.surface,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          if (list.length >= 2 && !includeGoalInScale && targetDisplay != null && goal != null) ...[
            const SizedBox(height: 8),
            Text(
              context.l10n.weightGoalToGo(
                unit.format(goal.target),
                unit.format((goal.target - list.last.weight).abs()),
              ),
              style: gt.caption,
            ),
          ],
          if (list.length >= 2) ...[
            const SizedBox(height: 8),
            // X 轴时间从左到右对应图表坐标，与纵轴对齐（左侧留出纵轴+间距+6px内边距）
            Directionality(
              textDirection: TextDirection.ltr,
              child: Padding(
                padding: EdgeInsets.only(left: yAxisWidth + 12, right: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        _shortDate(list.first.date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: gt.label,
                      ),
                    ),
                    if (list.length > 2)
                      Flexible(
                        child: Text(
                          _shortDate(list[list.length ~/ 2].date),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: gt.label,
                        ),
                      ),
                    Flexible(
                      child: Text(
                        list.last.date == AppDateUtils.today
                            ? context.l10n.commonToday
                            : _shortDate(list.last.date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: gc.coralText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRangeChips() {
    final gc = context.glowColors;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: gc.sunken,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in _Range.values)
            GlowPressable(
              onTap: () => setState(() => _range = r),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _range == r ? gc.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.label,
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 11,
                    fontWeight:
                        _range == r ? FontWeight.w600 : FontWeight.w500,
                    color: _range == r
                        ? gc.ink
                        : gc.inkOnWarm,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    );
  }

  Widget _buildStats(List<WeightRecord> list, WeightUnit unit) {
    final gc = context.glowColors;
    final gt = context.glowText;
    final weights = list.map((r) => r.weight).toList();
    final avg = weights.reduce((a, b) => a + b) / weights.length;
    final maxW = weights.reduce((a, b) => a > b ? a : b);
    final minW = weights.reduce((a, b) => a < b ? a : b);

    Widget tile(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
            decoration: BoxDecoration(
              color: gc.surface,
              borderRadius: BorderRadius.circular(GlowRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: GlowFonts.display,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: gc.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gt.label,
                ),
              ],
            ),
          ),
        );

    return Row(
      children: [
        tile(unit.formatValue(avg), context.l10n.weightAvgUnit(unit.localizedSymbol)),
        const SizedBox(width: 8),
        tile(unit.formatValue(maxW), context.l10n.weightMaxUnit(unit.localizedSymbol)),
        const SizedBox(width: 8),
        tile(unit.formatValue(minW), context.l10n.weightMinUnit(unit.localizedSymbol)),
      ],
    );
  }

  Widget _buildHistory(List<WeightRecord> all, WeightUnit unit) {
    final gc = context.glowColors;
    final gt = context.glowText;
    if (all.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 30),
          child: Text(context.l10n.weightEmpty, style: gt.caption),
        ),
      );
    }

    final visibleCount =
        _showAllHistory ? all.length : (all.length < 8 ? all.length : 8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(context.l10n.weightRecentRecords, style: gt.sectionTitle),
            const Spacer(),
            Text(
              context.l10n.weightRecentCount(visibleCount),
              style: gt.label,
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < visibleCount; i++) ...[
          _buildRow(all[i], unit, isLatest: i == 0),
          if (i < visibleCount - 1) const SizedBox(height: 8),
        ],
        if (all.length > 8) ...[
          const SizedBox(height: 12),
          Center(
            child: GlowPressable(
              onTap: () => setState(() => _showAllHistory = !_showAllHistory),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: gc.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: gc.hairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _showAllHistory
                          ? context.l10n.weightShowLess
                          : context.l10n.weightShowAll(all.length),
                      style: gt.label.copyWith(
                        color: gc.inkSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _showAllHistory
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: gc.inkSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRow(
    WeightRecord r,
    WeightUnit unit, {
    required bool isLatest,
  }) {
    final gc = context.glowColors;
    final gt = context.glowText;
    final dt = AppDateUtils.stringToDate(r.date);
    final isToday = r.date == AppDateUtils.today;
    final isHighlighted = _highlightedDateStr != null && r.date == _highlightedDateStr;

    return GlowPressable(
      onTap: () => showGlowRecordSheet(
        context,
        initialType: GlowRecordType.weight,
        initialDate: dt,
      ),
      // 长按删除：饮食、运动页都有这个入口，体重是唯一「一天一条」
      // 且参与趋势和减重目标计算的数据，录错一条却只能改成别的数字、
      // 没法移除，会长期污染曲线和「还需减」。这里补齐一致的删除能力。
      onLongPress: () => _confirmDelete(r, unit),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isHighlighted ? gc.coralSoft : gc.surface,
          borderRadius: BorderRadius.circular(GlowRadius.md),
          border: isHighlighted
              ? Border.all(color: GlowColors.coral.withValues(alpha: 0.6), width: 1.5)
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday
                        ? context.l10n.weightTodayAt(
                            AppDateUtils.formatClock(context, r.createdAt),
                          )
                        : context.l10n.weightDateAt(
                            AppDateUtils.formatMonthDay(dt),
                            AppDateUtils.formatClock(context, r.createdAt),
                          ),
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: gc.ink,
                    ),
                  ),
                  if (isLatest) ...[
                    const SizedBox(height: 2),
                    Text(
                      r.isSynced
                          ? context.l10n.weightFromHealthConnect
                          : context.l10n.weightLatest,
                      style: gt.label,
                    ),
                  ] else if (r.isSynced) ...[
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.weightFromHealthConnect,
                      style: gt.label,
                    ),
                  ],
                ],
              ),
            ),
            Text(
              unit.format(r.weight),
              style: TextStyle(
                fontFamily: GlowFonts.display,
                fontSize: 17,
                fontWeight: isLatest ? FontWeight.w600 : FontWeight.w500,
                color: isLatest ? gc.ink : gc.inkOnWarm,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 2),
            Semantics(
              button: true,
              label: context.l10n.mealMenuMore,
              child: GlowPressable(
                onTap: () => _showRowMenu(r, unit),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Icon(
                      Icons.more_horiz_rounded,
                      size: 20,
                      color: gc.inkTertiary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showRowMenu(WeightRecord r, WeightUnit unit) {
    final dt = AppDateUtils.stringToDate(r.date);
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      barrierLabel: context.l10n.sheetDismissLabel,
      backgroundColor: context.glowColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(sheetContext.l10n.weightRecordButton),
              onTap: () {
                Navigator.pop(sheetContext);
                showGlowRecordSheet(
                  context,
                  initialType: GlowRecordType.weight,
                  initialDate: dt,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: GlowColors.danger),
              title: Text(
                sheetContext.l10n.commonDelete,
                style: const TextStyle(color: GlowColors.danger),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _confirmDelete(r, unit);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// 删除单条体重记录（长按 / 菜单触发，二次确认，支持撤销）
  Future<void> _confirmDelete(WeightRecord r, WeightUnit unit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.weightDeleteTitle),
        // 删除后立刻可以撤销（底部提示条里有「撤销」），
        // 文案要和实际行为一致，不再写「无法恢复」。
        content: Text(context.l10n.weightDeleteConfirmUndo),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final notifier = ref.read(weightNotifierProvider.notifier);
      await notifier.deleteWeight(r.id);
      if (!mounted) return;
      showUndoSnackBar(
        context,
        message: context.l10n.commonDeleted,
        onUndo: () => notifier.restoreRecord(r),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.commonDeleteFailed('$e')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _shortDate(String date) {
    return AppDateUtils.formatMonthDay(AppDateUtils.stringToDate(date));
  }
}

/// 体重折线：只画线、渐变和最后一个点。
///
/// 不用第三方图表库 —— 这一页只要一条趋势线，
/// 自绘比引入依赖更轻，也更好控制它和暖色设计语言的一致。
class _WeightChartPainter extends CustomPainter {
  final List<double> weights;
  final double axisMin;
  final double axisMax;
  final double? targetValue;
  final String? goalLabel;
  final Color achievedColor;

  /// 网格与末点底色随主题变化，Painter 拿不到 context，
  /// 由调用方传进来。
  final Color gridColor;
  final Color dotFill;

  _WeightChartPainter({
    required this.weights,
    required this.axisMin,
    required this.axisMax,
    this.targetValue,
    this.goalLabel,
    required this.achievedColor,
    required this.gridColor,
    required this.dotFill,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (weights.length < 2) return;

    const pad = 6.0;
    final span = (axisMax - axisMin).abs() < 0.001 ? 1.0 : (axisMax - axisMin);
    final stepX = (size.width - pad * 2) / (weights.length - 1);

    double yForValue(double v) {
      final ratio = ((v - axisMin) / span).clamp(0.0, 1.0);
      return size.height - pad - ratio * (size.height - pad * 2);
    }

    Offset pointAt(int i) => Offset(pad + stepX * i, yForValue(weights[i]));

    // 网格
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // 目标虚线 + 数值标签
    if (targetValue != null) {
      final goalY = yForValue(targetValue!);
      final goalPaint = Paint()
        ..color = achievedColor.withValues(alpha: 0.85)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      const dashWidth = 5.0;
      const dashGap = 4.0;
      double x = 0;
      while (x < size.width) {
        final endX = (x + dashWidth) < size.width ? (x + dashWidth) : size.width;
        canvas.drawLine(Offset(x, goalY), Offset(endX, goalY), goalPaint);
        x += dashWidth + dashGap;
      }
      if (goalLabel != null) {
        final tp = TextPainter(
          text: TextSpan(
            text: goalLabel,
            style: TextStyle(
              fontFamily: GlowFonts.body,
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: achievedColor,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final labelY = (goalY - tp.height - 2) >= 2
            ? goalY - tp.height - 2
            : (goalY + 2).clamp(2.0, size.height - tp.height - 2);
        tp.paint(canvas, Offset(size.width - tp.width - 2, labelY));
      }
    }

    // 折线
    final path = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < weights.length; i++) {
      final p = pointAt(i);
      final prev = pointAt(i - 1);
      final midX = (prev.dx + p.dx) / 2;
      path.cubicTo(midX, prev.dy, midX, p.dy, p.dx, p.dy);
    }

    // 渐变面积
    final fill = Path.from(path)
      ..lineTo(size.width - pad, size.height)
      ..lineTo(pad, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            GlowColors.coral.withValues(alpha: 0.16),
            GlowColors.coral.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = GlowColors.coral
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // 末端高亮
    final last = pointAt(weights.length - 1);
    canvas.drawCircle(last, 5, Paint()..color = dotFill);
    canvas.drawCircle(last, 3.4, Paint()..color = GlowColors.coral);
  }

  @override
  bool shouldRepaint(covariant _WeightChartPainter old) =>
      old.weights != weights ||
      old.axisMin != axisMin ||
      old.axisMax != axisMax ||
      old.targetValue != targetValue ||
      old.goalLabel != goalLabel ||
      old.achievedColor != achievedColor ||
      old.gridColor != gridColor ||
      old.dotFill != dotFill;
}
