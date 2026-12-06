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
    HapticFeedback.lightImpact();
  }

  void _onTapUp(TapUpDetails details) {
    _pressController.reverse();
  }

  void _onTapCancel() {
    _pressController.reverse();
  }

  void _onTap() {
    HapticFeedback.mediumImpact();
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
                        // 右侧同时给出两条路：加号=记一笔，箭头=看趋势。
                        // 只用箭头的话，用户在首页没有「快速记体重」的入口了。
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: _onRecordTap,
                              behavior: HitTestBehavior.opaque,
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: context.glowColors.coralSoft,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.add_rounded,
                                    size: 18, color: GlowColors.coral),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: colorScheme.onSurfaceVariant,
                              // RTL 下箭头应指向左侧
                              textDirection: Directionality.of(context),
                            ),
                          ],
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
                        colorScheme,
                        theme,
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
                        context, theme, colorScheme, goal, current, recent,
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
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: AnimationConfig.medium,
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
      child: Text(
        context.l10n.commonNoData,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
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
    ColorScheme colorScheme,
    ThemeData theme,
  ) {
    // 计算涨跌
    double? change;
    if (previousWeight != null) {
      change = weight - previousWeight;
    }
    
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
                tween: Tween(begin: 0.0, end: weight),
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
                  'kg',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            // 涨跌指示
            if (change != null && change != 0) ...[
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildChangeIndicator(change, theme),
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
            // 涨跌徽标是「较上次」的差值，必须写清楚比较对象，
            // 否则「0.2 kg」和主数字并排，看起来像当前体重。
            //
            // 日期在库里是 yyyy-MM-dd，直接显示会漏到界面上
            // （中文界面里混一个 2026-11-23，阿语下还会方向反转）。
            // 统一走 formatDisplayDate，与首页其它日期同一套写法。
            change != null && change != 0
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

  Widget _buildChangeIndicator(double change, ThemeData theme) {
    final isIncrease = change > 0;
    final color = isIncrease ? Colors.red : Colors.green;
    final icon = isIncrease ? Icons.arrow_upward : Icons.arrow_downward;
    final sign = isIncrease ? '+' : '';
    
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
          ltrNumber('$sign${AppNumberFormat.decimal1(change.abs())} kg'),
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
  ) {
    final diff = current - goal.target; // >0 表示还需减重
    final reached = diff <= 0.05;
    final daysRemaining = goal.daysRemaining;
    final expired = goal.isExpired;

    // 构建趋势数据（按日期升序，最多取最近 30 条）
    final sorted = [...recentRecords]
      ..sort((a, b) => (a.date as String).compareTo(b.date as String));
    final weights = sorted.map<double>((r) => (r.weight as num).toDouble()).toList();
    final trend = weights.length > 30
        ? weights.sublist(weights.length - 30)
        : weights;

    // 剩余天数 / 状态 标签
    Widget statusChip;
    if (reached) {
      statusChip = _goalChip(context.l10n.commonAchieved, Colors.green);
    } else if (daysRemaining != null) {
      if (expired) {
        statusChip = _goalChip(context.l10n.weightGoalExpired, Colors.red);
      } else {
        statusChip = _goalChip(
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
                  '${AppNumberFormat.decimal1(current)} kg',
                  colorScheme.onSurface),
            ),
            Expanded(
              child: _goalStat(theme, context.l10n.weightGoalTargetLabel,
                  '${AppNumberFormat.decimal1(goal.target)} kg',
                  colorScheme.primary),
            ),
            Expanded(
              child: _goalStat(
                theme,
                reached ? context.l10n.weightGoalStatus : context.l10n.weightGoalToLose,
                reached
                    ? context.l10n.commonAchieved
                    : '${AppNumberFormat.decimal1(diff)} kg',
                reached ? Colors.green : Colors.orange,
              ),
            ),
          ],
          ),
        ),
        const SizedBox(height: 14),
        // 趋势图
        if (trend.length >= 2)
          _MiniWeightTrend(
            weights: trend,
            target: goal.target,
            lineColor: colorScheme.primary,
            targetColor: Colors.green,
          )
        else
          Text(
            context.l10n.weightRecordMoreForTrend,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  Widget _goalChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.4)),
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
  final List<double> weights; // 按日期升序
  final double target;
  final Color lineColor;
  final Color targetColor;

  const _MiniWeightTrend({
    required this.weights,
    required this.target,
    required this.lineColor,
    required this.targetColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: AnimationConfig.slow,
      curve: AnimationConfig.standardCurve,
      builder: (context, progress, _) {
        return SizedBox(
          height: 64,
          width: double.infinity,
          child: CustomPaint(
            painter: _WeightTrendPainter(
              weights: weights,
              target: target,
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
  final Color lineColor;
  final Color targetColor;
  final Color gridColor;
  final double progress;

  _WeightTrendPainter({
    required this.weights,
    required this.target,
    required this.lineColor,
    required this.targetColor,
    required this.gridColor,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (weights.length < 2) return;

    // 计算数值范围（包含目标线），并留出 padding
    var minV = weights.reduce((a, b) => a < b ? a : b);
    var maxV = weights.reduce((a, b) => a > b ? a : b);
    minV = minV < target ? minV : target;
    maxV = maxV > target ? maxV : target;
    final range = (maxV - minV).abs() < 0.001 ? 1.0 : (maxV - minV);
    final pad = range * 0.15;
    final lo = minV - pad;
    final hi = maxV + pad;

    double yFor(double v) => size.height - ((v - lo) / (hi - lo)) * size.height;
    double xFor(int i) => weights.length == 1
        ? size.width / 2
        : (i / (weights.length - 1)) * size.width;

    // 目标参考线（虚线）
    final targetY = yFor(target);
    final dashPaint = Paint()
      ..color = targetColor.withOpacity(0.7)
      ..strokeWidth = 1.5;
    const dashW = 6.0;
    const gapW = 4.0;
    double dx = 0;
    while (dx < size.width) {
      canvas.drawLine(
        Offset(dx, targetY),
        Offset((dx + dashW).clamp(0, size.width), targetY),
        dashPaint,
      );
      dx += dashW + gapW;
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
