import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';

/// 体重概览卡片 - 带流畅动画
class WeightOverviewCard extends ConsumerStatefulWidget {
  const WeightOverviewCard({super.key});

  @override
  ConsumerState<WeightOverviewCard> createState() => _WeightOverviewCardState();
}

class _WeightOverviewCardState extends ConsumerState<WeightOverviewCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pressController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: AnimationConfig.fast,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.97,
    ).animate(CurvedAnimation(
      parent: _pressController,
      curve: AnimationConfig.springCurve,
    ));
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    _pressController.forward();
  }

  void _onTapUp(TapUpDetails details) {
    _pressController.reverse();
  }

  void _onTapCancel() {
    _pressController.reverse();
  }

  void _onTap() {
    HapticFeedback.selectionClick();
    // 点整张卡 = 看趋势（体重页）。
    // 原来点卡直接弹记录面板，导致体重页在整个 App 里没有任何入口；
    // 记录改用体重页右下角的主按钮，或卡片右侧的「+」。
    Navigator.pushNamed(context, AppRouter.weight);
  }

  void _onRecordTap() {
    HapticFeedback.mediumImpact();
    showGlowRecordSheet(context, initialType: GlowRecordType.weight);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final latestWeight = ref.watch(latestWeightProvider);
    final previousWeight = ref.watch(previousWeightProvider);
    final goalAsync = ref.watch(weightGoalProvider);
    final allWeights = ref.watch(allWeightRecordsProvider);
    final weightUnit = ref.watch(weightUnitProvider);

    // 使用 ScaleTransition 替代 AnimatedBuilder + Transform.scale
    return ScaleTransition(
      scale: _scaleAnimation,
      child: GestureDetector(
        onTapDown: _onTapDown,
        onTapUp: _onTapUp,
        onTapCancel: _onTapCancel,
        onTap: _onTap,
        // 使用 AnimatedBuilder 仅监听动画状态以显示阴影
        child: AnimatedBuilder(
          animation: _pressController,
          builder: (context, child) {
            final isPressed = _pressController.value > 0;
            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: isPressed
                    ? [
                        BoxShadow(
                          color: colorScheme.primary.withOpacity(0.2),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: child,
            );
          },
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 标题行
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: AnimationConfig.medium,
                            curve: AnimationConfig.springCurve,
                            builder: (context, value, child) {
                              return Transform.scale(
                                scale: value,
                                child: Transform.rotate(
                                  angle: (1 - value) * 0.5,
                                  child: child,
                                ),
                              );
                            },
                            child: Icon(
                              Icons.monitor_weight_outlined,
                              color: colorScheme.primary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            context.l10n.moduleWeight,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      // 箭头带动画 - 使用控制器值判断按压状态
                      AnimatedBuilder(
                        animation: _pressController,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(_pressController.value * 4, 0),
                            child: child,
                          );
                        },
                        // 首页第一张卡已提供体重就地步进，趋势卡右侧聚焦跳转趋势详情。
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: colorScheme.onSurfaceVariant,
                          textDirection: Directionality.of(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  // 当前体重
                  latestWeight.when(
                    data: (record) {
                      if (record == null) {
                        return _buildEmptyState(context, theme);
                      }
                      final prevRecord = previousWeight.valueOrNull;
                      return _buildWeightDisplay(
                        context,
                        record.weight,
                        record.date,
                        prevRecord?.weight,
                        goalAsync.valueOrNull,
                        colorScheme,
                        theme,
                        weightUnit,
                      );
                    },
                    loading: () => _buildLoadingState(theme),
                    error: (_, __) => Text(
                      context.l10n.commonLoadFailed,
                      style: TextStyle(color: colorScheme.error),
                    ),
                  ),
                  
                  // 减重目标区块
                  goalAsync.when(
                    data: (goal) {
                      if (goal == null) return const SizedBox.shrink();
                      final current = latestWeight.valueOrNull?.weight;
                      if (current == null) return const SizedBox.shrink();
                      final recent = allWeights.valueOrNull ?? const [];
                      return _buildGoalSection(
                        context,
                        theme,
                        colorScheme,
                        goal,
                        current,
                        recent,
                        weightUnit,
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ThemeData theme) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1.0 : 0.0, end: 1.0),
      duration: reduceMotion ? Duration.zero : AnimationConfig.medium,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - value)),
            child: child,
          ),
        );
      },
      // 空状态只是一句提示，不是这张卡的主数据：
      // 用正文字号。原来用 headlineMedium，系统大字号下
      // 一句「No data yet」会占满整屏。
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.commonNoData,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          GlowPressable(
            semanticLabel: context.l10n.weightEmptyCta,
            onTap: _onRecordTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: context.glowColors.coralSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                context.l10n.weightEmptyCta,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.glowColors.coralText,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return SizedBox(
      height: 48,
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildWeightDisplay(
    BuildContext context,
    double weight,
    String date,
    double? previousWeight,
    WeightGoal? goal,
    ColorScheme colorScheme,
    ThemeData theme,
    WeightUnit weightUnit,
  ) {
    // 使用显示单位四舍五入后求差值，避免 lb 展示时与两端数字不自洽
    double? displayDelta;
    if (previousWeight != null) {
      final currRounded = (weightUnit.fromKg(weight) * 10).round();
      final prevRounded = (weightUnit.fromKg(previousWeight) * 10).round();
      displayDelta = (currRounded - prevRounded) / 10.0;
    }
    final displayWeight = weightUnit.fromKg(weight);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 数值 + 单位整体强制 LTR：
        // 阿语 RTL 下，纯数字与 'kg' 混排会被 bidi 重排成「kg 74.4」，
        // 数字的阅读顺序必须与 LTR 用户一致（体重不是阿拉伯语词汇）。
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // 体重数值 - 带计数动画
            //
            // Flexible + FittedBox：系统字号放大后「59.5」「kg」「+0.2 kg」
            // 三者总宽会超过卡片，固定的 Row 只能溢出，涨跌徽章被挤到
            // 卡片外面（docs/audit-2026-11-29 B-2 复验时发现）。
            // 数值按可用宽度等比缩小，读数永远留在卡内。
            Flexible(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: displayWeight),
                duration: AnimationConfig.slow,
                curve: AnimationConfig.standardCurve,
                builder: (context, value, child) {
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      AppNumberFormat.decimal1(value),
                      maxLines: 1,
                      // 设计稿里体重数字是深墨色，不是品牌色：
                      // 珊瑚色只留给「可点的操作」，读数本身要安静。
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 40,
                        letterSpacing: -0.8,
                        color: theme.brightness == Brightness.dark
                            ? colorScheme.onSurface
                            : context.glowColors.ink,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 4),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: AnimationConfig.medium,
                curve: AnimationConfig.standardCurve,
                builder: (context, value, child) {
                  return Opacity(
                    opacity: value,
                    child: child,
                  );
                },
                child: Text(
                  weightUnit.localizedSymbol,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            // 涨跌指示
            if (displayDelta != null && displayDelta != 0) ...[
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildChangeIndicator(
                  displayDelta,
                  currentKg: weight,
                  goal: goal,
                  theme: theme,
                  weightUnit: weightUnit,
                ),
              ),
            ],
          ],
          ),
        ),
        const SizedBox(height: 4),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: AnimationConfig.medium,
          builder: (context, value, child) {
            return Opacity(
              opacity: value,
              child: child,
            );
          },
          child: Text(
            displayDelta != null && displayDelta != 0
                ? context.l10n.weightRecentAtCompare(_displayDate(date))
                : context.l10n.weightRecentAt(_displayDate(date)),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  /// 库里存的是 yyyy-MM-dd，展示前转成本地化日期。
  /// 解析失败时原样返回——宁可显示原始串，也不要空白。
  String _displayDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    return AppDateUtils.formatDisplayDate(parsed);
  }

  Widget _buildChangeIndicator(
    double displayDelta, {
    required double currentKg,
    required WeightGoal? goal,
    required ThemeData theme,
    required WeightUnit weightUnit,
  }) {
    final c = context.glowColors;
    final isGainGoal = goal != null && goal.target > currentKg + 0.05;
    final isPositive = isGainGoal ? displayDelta > 0 : displayDelta < 0;
    final color = isPositive ? c.successText : c.chartNotAchieved;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: AnimationConfig.medium,
      curve: AnimationConfig.springCurve,
      builder: (context, value, child) {
        // springCurve (easeOutBack) 会冲过 1.0 再回落，
        // 直接喂给 Opacity 会触发 opacity <= 1.0 断言；
        // 缩放保留弹性，透明度单独夹取到合法区间。
        return Transform.scale(
          scale: value,
          child: Opacity(
            opacity: value.clamp(0.0, 1.0),
            child: child,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: color.withOpacity(0.3),
            width: 1,
          ),
        ),
        // 只用正负号 + 颜色表达涨跌，不再叠加箭头图标
        //（原来会渲染成「↑ +0.1」，符号重复）
        child: Text(
          // 数值 + 单位整体 LTR：RTL 下会排成 'kg +0.2'
          ltrNumber('${AppNumberFormat.signed1(displayDelta)} ${weightUnit.localizedSymbol}'),
          style: theme.textTheme.labelMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  Widget _buildGoalSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme colorScheme,
    WeightGoal goal,
    double current,
    List<dynamic> recentRecords,
    WeightUnit weightUnit,
  ) {
    final diff = current - goal.target; // >0 表示还需减重
    final sorted = [...recentRecords]
      ..sort((a, b) => (a.date as String).compareTo(b.date as String));
    final weights = sorted.map<double>((r) => (r.weight as num).toDouble()).toList();
    final isGainGoal = weights.isNotEmpty && weights.first < goal.target - 0.05;
    final reached = isGainGoal ? current >= goal.target - 0.05 : diff <= 0.05;
    final daysRemaining = goal.daysRemaining;
    final expired = goal.isExpired;

    final recentDisplay = [
      for (final w in (weights.length > 30
          ? weights.sublist(weights.length - 30)
          : weights))
        weightUnit.fromKg(w),
    ];
    final targetDisplay = weightUnit.fromKg(goal.target);

    // 剩余天数 / 状态 标签
    Widget statusChip;
    if (reached) {
      statusChip = _goalChip(
          context, context.l10n.commonAchieved, context.glowColors.successText);
    } else if (daysRemaining != null) {
      if (expired) {
        statusChip = _goalChip(
            context, context.l10n.weightGoalExpired, context.glowColors.chartNotAchieved);
      } else {
        statusChip = _goalChip(context,
            context.l10n.weightGoalDaysLeft(daysRemaining), colorScheme.primary);
      }
    } else {
      statusChip = const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Row(
          children: [
            Icon(Icons.flag_rounded, size: 20, color: colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              context.l10n.settingsWeightGoal,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            statusChip,
          ],
        ),
        const SizedBox(height: 12),
        // 当前 / 目标 / 差值
        //
        // 「数值 + kg」必须整体 LTR：RTL 下 bidi 会把『68.0 kg』
        // 重排成『kg 68.0』，读数顺序与 LTR 用户不一致。
        // 标签（当前/目标/差值）仍走正常方向。
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            // 三项各自 Expanded + FittedBox：
            // 系统字号放大后「59.5 kg」与相邻项会挤在一起变成
            // '59.5 kg58.0 kg1'（docs/audit-2026-11-29 B-2）。
            Expanded(
              child: _goalStat(theme, context.l10n.weightGoalCurrent,
                  weightUnit.format(current),
                  colorScheme.onSurface),
            ),
            Expanded(
              child: _goalStat(theme, context.l10n.weightGoalTargetLabel,
                  weightUnit.format(goal.target),
                  colorScheme.primary),
            ),
            Expanded(
              child: _goalStat(
                theme,
                reached ? context.l10n.weightGoalStatus : context.l10n.weightGoalToLose,
                reached
                    ? context.l10n.commonAchieved
                    : weightUnit.format(diff.abs()),
                reached
                    ? context.glowColors.successText
                    : context.glowColors.weightText,
              ),
            ),
          ],
          ),
        ),
        const SizedBox(height: 14),
        // 趋势图
        if (recentDisplay.length >= 2)
          _MiniWeightTrend(
            weights: recentDisplay,
            target: targetDisplay,
            minSpan: weightUnit == WeightUnit.lb ? 1.8 : 0.8,
            lineColor: colorScheme.primary,
            targetColor: context.glowColors.chartAchieved,
          )
        else
          Text(
            context.l10n.weightRecordMoreForTrend,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        if (!reached && !expired && _paceLine(context, goal, current, sorted, weightUnit) != null) ...[
          const SizedBox(height: 8),
          Text(
            _paceLine(context, goal, current, sorted, weightUnit)!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  /// 近 7 天体重变化折算成周均速度，与剩余时间所需速度比较。
  /// 样本不足（跨度 < 2 天）或没有截止日期时返回 null，不显示。
  String? _paceLine(
    BuildContext context,
    WeightGoal goal,
    double current,
    List<dynamic> sortedRecords,
    WeightUnit weightUnit,
  ) {
    final daysRemaining = goal.daysRemaining;
    if (daysRemaining == null || daysRemaining <= 0) return null;
    final isGainGoal = goal.target > current + 0.05;
    final remaining = isGainGoal ? goal.target - current : current - goal.target;
    if (remaining <= 0.05) return null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cutoff = DateTime(today.year, today.month, today.day - 6);
    // sortedRecords 按日期升序：窗口内第一条即最早，最后一条即最新。
    DateTime? firstDay;
    double? firstW;
    DateTime? lastDay;
    double? lastW;
    for (final r in sortedRecords) {
      final parsed = DateTime.tryParse(r.date as String);
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      if (day.isBefore(cutoff) || day.isAfter(today)) continue;
      final w = (r.weight as num).toDouble();
      firstDay ??= day;
      firstW ??= w;
      lastDay = day;
      lastW = w;
    }
    if (firstDay == null || lastDay == null || firstW == null || lastW == null) {
      return null;
    }
    final spanDays = lastDay.difference(firstDay).inDays;
    if (spanDays < 2) return null;

    final weeklyKg = (lastW - firstW) / spanDays * 7;
    final towardGoalKg = isGainGoal ? weeklyKg : -weeklyKg;
    final rateDisplay = weightUnit.fromKg(weeklyKg.abs());
    final loc = context.l10n;
    if (towardGoalKg <= 0.01) {
      return loc.weightGoalPaceBehind(
        ltrNumber(AppNumberFormat.decimal1(rateDisplay)),
        weightUnit.localizedSymbol,
        ltrNumber(AppNumberFormat.decimal1(weightUnit.fromKg(remaining))),
      );
    }
    final projectedDays = (remaining / (towardGoalKg / 7)).ceil();
    if (projectedDays <= daysRemaining) {
      final eta = today.add(Duration(days: projectedDays));
      return loc.weightGoalPaceOnTrack(
        ltrNumber(AppNumberFormat.decimal1(rateDisplay)),
        weightUnit.localizedSymbol,
        ltrNumber(AppDateUtils.formatMonthDay(eta)),
      );
    }
    final gapKg = remaining - towardGoalKg / 7 * daysRemaining;
    return loc.weightGoalPaceBehind(
      ltrNumber(AppNumberFormat.decimal1(rateDisplay)),
      weightUnit.localizedSymbol,
      ltrNumber(AppNumberFormat.decimal1(weightUnit.fromKg(gapKg.clamp(0, double.infinity)))),
    );
  }

  Widget _goalChip(BuildContext context, String text, Color color) {
    // 底色只是提示：浅色主题下把状态色往白里拉淡；深色主题下用同色
    // 低透明度（16%）—— 直接把状态色本身当底色会让文字和底色同色消失。
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = isDark
        ? color.withValues(alpha: 0.16)
        : Color.lerp(color, Colors.white, 0.84)!;
    final border = isDark
        ? color.withOpacity(0.45)
        : Color.lerp(color, Colors.white, 0.55)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _goalStat(ThemeData theme, String label, String value, Color color) {
    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        // 数值在放不下时等比缩小，而不是溢出压到相邻格子上
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// 迷你减重趋势图（含目标参考线）
class _MiniWeightTrend extends StatelessWidget {
  final List<double> weights; // 按日期升序（已折算显示单位）
  final double target;
  final double minSpan;
  final Color lineColor;
  final Color targetColor;

  const _MiniWeightTrend({
    required this.weights,
    required this.target,
    required this.minSpan,
    required this.lineColor,
    required this.targetColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1.0 : 0.0, end: 1.0),
      duration: reduceMotion ? Duration.zero : AnimationConfig.slow,
      curve: AnimationConfig.standardCurve,
      builder: (context, progress, _) {
        return SizedBox(
          height: 64,
          width: double.infinity,
          child: CustomPaint(
            painter: _WeightTrendPainter(
              weights: weights,
              target: target,
              minSpan: minSpan,
              lineColor: lineColor,
              targetColor: targetColor,
              gridColor: theme.colorScheme.outlineVariant.withOpacity(0.4),
              progress: progress,
            ),
          ),
        );
      },
    );
  }
}

class _WeightTrendPainter extends CustomPainter {
  final List<double> weights;
  final double target;
  final double minSpan;
  final Color lineColor;
  final Color targetColor;
  final Color gridColor;
  final double progress;

  _WeightTrendPainter({
    required this.weights,
    required this.target,
    required this.minSpan,
    required this.lineColor,
    required this.targetColor,
    required this.gridColor,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (weights.length < 2) return;

    // 避免目标值过远把曲线压成直线
    final dataMin = weights.reduce((a, b) => a < b ? a : b);
    final dataMax = weights.reduce((a, b) => a > b ? a : b);
    final dataSpan =
        (dataMax - dataMin).abs() < minSpan ? minSpan : (dataMax - dataMin);
    final includeTarget =
        (target - dataMax) <= dataSpan * 3 && (dataMin - target) <= dataSpan * 3;
    var minV = includeTarget && target < dataMin ? target : dataMin;
    var maxV = includeTarget && target > dataMax ? target : dataMax;
    final range = (maxV - minV).abs() < minSpan ? minSpan : (maxV - minV);
    final pad = range * 0.15;
    final lo = minV - pad;
    final hi = maxV + pad;

    double yFor(double v) => size.height - ((v - lo) / (hi - lo)) * size.height;
    double xFor(int i) => weights.length == 1
        ? size.width / 2
        : (i / (weights.length - 1)) * size.width;

    // 目标参考线（仅当在纵轴范围内时绘制）
    if (includeTarget) {
      final targetY = yFor(target);
      final dashPaint = Paint()
        ..color = targetColor.withOpacity(0.75)
        ..strokeWidth = 1.5;
      const dashW = 6.0;
      const gapW = 4.0;
      double dx = 0;
      while (dx < size.width) {
        final endX = (dx + dashW) < size.width ? (dx + dashW) : size.width;
        canvas.drawLine(Offset(dx, targetY), Offset(endX, targetY), dashPaint);
        dx += dashW + gapW;
      }
    }

    // 趋势折线（按进度绘制）
    final visibleCount = (weights.length * progress).ceil().clamp(2, weights.length);
    final path = Path();
    for (int i = 0; i < visibleCount; i++) {
      final p = Offset(xFor(i), yFor(weights[i]));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }

    // 渐变填充
    final fillPath = Path.from(path)
      ..lineTo(xFor(visibleCount - 1), size.height)
      ..lineTo(xFor(0), size.height)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withOpacity(0.25),
          lineColor.withOpacity(0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // 末端圆点
    final lastIndex = visibleCount - 1;
    final lastPoint = Offset(xFor(lastIndex), yFor(weights[lastIndex]));
    canvas.drawCircle(lastPoint, 4, Paint()..color = lineColor);
    canvas.drawCircle(
      lastPoint,
      4,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _WeightTrendPainter oldDelegate) {
    return oldDelegate.weights != weights ||
        oldDelegate.target != target ||
        oldDelegate.progress != progress ||
        oldDelegate.lineColor != lineColor;
  }
}
