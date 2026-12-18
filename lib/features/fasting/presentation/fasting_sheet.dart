import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/features/fasting/logic/fasting_calculator.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';
import 'package:glow_app/features/fasting/presentation/widgets/fasting_home_card.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';

/// 打开轻断食底部半屏面板
Future<void> showFastingSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    barrierLabel: context.l10n.sheetDismissLabel,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xC7000000),
    isDismissible: true,
    enableDrag: true,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    builder: (_) => const FastingSheet(),
  );
}

/// 轻断食设置与实时操作面板
class FastingSheet extends ConsumerStatefulWidget {
  const FastingSheet({super.key});

  @override
  ConsumerState<FastingSheet> createState() => _FastingSheetState();
}

class _FastingSheetState extends ConsumerState<FastingSheet>
    with WidgetsBindingObserver {
  Timer? _ticker;
  Timer? _toastTimer;
  DateTime _now = DateTime.now();
  String? _inlineError;
  String? _toastMessage;
  FutureOr<void> Function()? _toastOnUndo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTicker(ref.read(fastingNotifierProvider).enabled);
  }

  void _showInlineUndoToast({
    required String message,
    required FutureOr<void> Function() onUndo,
  }) {
    _toastTimer?.cancel();
    setState(() {
      _toastMessage = message;
      _toastOnUndo = onUndo;
    });
    _toastTimer = Timer(kUndoSnackBarDuration, () {
      if (mounted) {
        setState(() {
          _toastMessage = null;
          _toastOnUndo = null;
        });
      }
    });
  }

  void _dismissToast() {
    _toastTimer?.cancel();
    if (_toastMessage != null && mounted) {
      setState(() {
        _toastMessage = null;
        _toastOnUndo = null;
      });
    }
  }

  void _syncTicker(bool enabled) {
    if (enabled && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!mounted) return;
        if (!ref.read(fastingNotifierProvider).enabled) {
          _ticker?.cancel();
          _ticker = null;
          return;
        }
        setState(() => _now = DateTime.now());
      });
    } else if (!enabled && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final now = DateTime.now();
      setState(() => _now = now);
      ref.read(fastingNotifierProvider.notifier).settleIfNeeded(now: now);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _toastTimer?.cancel();
    super.dispose();
  }

  Future<void> _pickTime({
    required bool isStart,
    required FastingConfig config,
  }) async {
    final currentMinutes = isStart ? config.startMinutes : config.endMinutes;
    final pickedMinutes = await showModalBottomSheet<int>(
      context: context,
      barrierLabel: context.l10n.sheetDismissLabel,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x99000000),
      builder: (_) => _GlowTimeWheelSheet(
        title: isStart ? context.l10n.fastingStartLabel : context.l10n.fastingEndLabel,
        initialMinutes: currentMinutes,
      ),
    );
    if (pickedMinutes == null || !mounted) return;

    final currentDuration = config.fastingMinutes;
    var nextStart = isStart ? pickedMinutes : config.startMinutes;
    var nextEnd = isStart ? config.endMinutes : pickedMinutes;
    if (!FastingConfig.isValidSchedule(nextStart, nextEnd)) {
      if (isStart) {
        nextEnd = (nextStart + currentDuration) % 1440;
      } else {
        nextStart = (nextEnd - currentDuration + 1440) % 1440;
      }
    }

    final ok = await ref.read(fastingNotifierProvider.notifier).setSchedule(
          startMinutes: nextStart,
          endMinutes: nextEnd,
        );
    if (!mounted) return;

    setState(() {
      _inlineError = ok ? null : context.l10n.fastingScheduleInvalid;
    });
    if (ok) {
      HapticFeedback.selectionClick();
    }
  }

  DateTime? _latestTodayMealTime() {
    final meals = ref.watch(mealNotifierProvider).valueOrNull;
    if (meals == null || meals.isEmpty) return null;
    DateTime? latest;
    for (final meal in meals) {
      if (meal.mealType == MealType.beverage) continue;
      if (meal.createdAt.isAfter(_now)) continue;
      if (latest == null || meal.createdAt.isAfter(latest)) {
        latest = meal.createdAt;
      }
    }
    return latest;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<FastingConfig>(fastingNotifierProvider, (_, next) {
      _syncTicker(next.enabled);
    });
    final c = context.glowColors;
    final gt = context.glowText;
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final honeyColor = isDark ? GlowColors.honey : const Color(0xFF9A6B32);
    final config = ref.watch(fastingNotifierProvider);
    final notifier = ref.read(fastingNotifierProvider.notifier);
    final snap = computeFastingSnapshot(config, _now);
    final latestMealAt = _latestTodayMealTime();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(GlowRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 顶部拖拽条
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: c.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // 标题 + 总开关 + 关闭
            Padding(
              padding: const EdgeInsets.fromLTRB(
                GlowSpace.page,
                0,
                GlowSpace.page,
                12,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.fastingTitle,
                      style: TextStyle(
                        fontFamily: GlowFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: config.enabled,
                    activeTrackColor: GlowColors.coral,
                    onChanged: (value) {
                      HapticFeedback.selectionClick();
                      setState(() => _inlineError = null);
                      notifier.setEnabled(value);
                    },
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: l10n.recordCloseSheet,
                    child: GlowPressable(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: c.sunken,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: c.inkOnWarm,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_toastMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  GlowSpace.page,
                  0,
                  GlowSpace.page,
                  10,
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                  decoration: BoxDecoration(
                    color: isDark ? c.sunken : GlowColors.ink,
                    borderRadius: BorderRadius.circular(14),
                    border: isDark ? Border.all(color: c.hairline) : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _toastMessage!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: isDark ? c.ink : Colors.white,
                          ),
                        ),
                      ),
                      if (_toastOnUndo != null)
                        TextButton(
                          onPressed: () async {
                            HapticFeedback.selectionClick();
                            final undo = _toastOnUndo;
                            _dismissToast();
                            if (undo != null) {
                              await undo();
                              if (mounted) {
                                setState(() => _now = DateTime.now());
                              }
                            }
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: isDark
                                ? c.coralText
                                : GlowColors.coralSoft,
                            minimumSize: const Size(48, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: Text(
                            l10n.commonUndo,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  GlowSpace.page,
                  0,
                  GlowSpace.page,
                  GlowSpace.page,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. 实时状态与一键操作（开启后展示）
                    if (config.enabled) ...[
                      _buildStatusCard(
                        context,
                        config: config,
                        snap: snap,
                        latestMealAt: latestMealAt,
                        notifier: notifier,
                      ),
                      const SizedBox(height: 16),
                    ],

                    // 2. 方案预设 + 「从几点到几点」时间窗设定
                    Row(
                      children: [
                        for (final preset in kFastingPresets)
                          Expanded(
                            child: _PresetChip(
                              label: ltrNumber(preset.id),
                              selected:
                                  config.startMinutes == preset.startMinutes &&
                                      config.endMinutes == preset.endMinutes,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _inlineError = null);
                                notifier.applyPreset(preset);
                              },
                              isLast: preset == kFastingPresets.last,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 开始 / 结束时间卡片
                    Row(
                      children: [
                        Expanded(
                          child: _TimePickerCard(
                            label: l10n.fastingStartLabel,
                            value: ltrNumber(config.startTimeText),
                            onTap: () => _pickTime(isStart: true, config: config),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _TimePickerCard(
                            label: l10n.fastingEndLabel,
                            value: config.crossesMidnight
                                ? l10n.fastingNextDayTime(
                                    ltrNumber(config.endTimeText),
                                  )
                                : ltrNumber(config.endTimeText),
                            onTap: () =>
                                _pickTime(isStart: false, config: config),
                          ),
                        ),
                      ],
                    ),

                    if (_inlineError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: c.chartNotAchieved.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _inlineError!,
                          style: gt.caption.copyWith(
                            color: c.chartNotAchieved,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // 3. 24 小时视觉时间条
                    _DayWindowBar(
                      startMinutes: config.startMinutes,
                      endMinutes: config.endMinutes,
                      fastColor: honeyColor,
                      eatColor: GlowColors.exercise.withValues(alpha: 0.3),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Text(
                        l10n.fastingScheduleSummary(
                          FastingConfig.formatHoursValue(config.fastingMinutes),
                          FastingConfig.formatHoursValue(config.eatingMinutes),
                        ),
                        style: gt.caption.copyWith(color: c.inkTertiary),
                      ),
                    ),

                    // 4. 近 7 天轻断食脚印
                    if (config.enabled) ...[
                      const SizedBox(height: 18),
                      _RecentSevenDaysSection(config: config, now: _now),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(
    BuildContext context, {
    required FastingConfig config,
    required FastingSnapshot snap,
    required DateTime? latestMealAt,
    required FastingNotifier notifier,
  }) {
    final c = context.glowColors;
    final gt = context.glowText;
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final honeyColor = isDark ? GlowColors.honey : const Color(0xFF9A6B32);
    final isFasting = snap.phase == FastingPhase.fasting;
    final ringColor = !isFasting
        ? c.successText
        : (snap.isGoalReached ? c.successText : honeyColor);

    final title = !isFasting
        ? l10n.fastingPhaseEating
        : (snap.isGoalReached
            ? l10n.fastingGoalReached
            : l10n.fastingPhaseFasting);

    final detail = !isFasting
        ? l10n.fastingUntilFastStarts(
            formatFastingDuration(context, snap.remaining),
          )
        : (snap.isGoalReached
            ? l10n.fastingElapsedReached(
                formatFastingDuration(context, snap.elapsed),
              )
            : l10n.fastingElapsedAndLeft(
                formatFastingDuration(context, snap.elapsed),
                formatFastingDuration(context, snap.remaining),
              ));

    final windowSpan = ltrNumber(
      '${FastingConfig.formatMinutes(snap.windowStart.hour * 60 + snap.windowStart.minute)}'
      ' → '
      '${FastingConfig.formatMinutes(snap.windowEnd.hour * 60 + snap.windowEnd.minute)}',
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.sunkener,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 54,
                height: 54,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 54,
                      height: 54,
                      child: CircularProgressIndicator(
                        value: snap.progress.clamp(0.0, 1.0),
                        strokeWidth: 5,
                        backgroundColor:
                            isFasting ? c.weightSoft : c.successSoft,
                        valueColor: AlwaysStoppedAnimation(ringColor),
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          ltrNumber('${(snap.progress * 100).round()}%'),
                          style: TextStyle(
                            fontFamily: GlowFonts.display,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: ringColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: gt.sectionTitle.copyWith(
                              fontSize: 16,
                              color: c.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            windowSpan,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: gt.label.copyWith(color: c.inkTertiary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: gt.secondary.copyWith(color: c.inkSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 主操作按钮：开始断食 / 结束本次断食
          Semantics(
            button: true,
            label: isFasting ? l10n.fastingEndNow : l10n.fastingStartNow,
            child: GlowPressable(
              onTap: () async {
                HapticFeedback.mediumImpact();
                final previous = config;
                final tapAt = DateTime.now();
                var counted = true;
                if (isFasting) {
                  counted = await notifier.endFastNow(at: tapAt);
                } else {
                  await notifier.startFastNow(at: tapAt);
                }
                if (!context.mounted || !mounted) return;
                // 与首页卡片相同：立刻用当前时刻重算，不等 30 秒 ticker。
                setState(() => _now = DateTime.now());
                _showInlineUndoToast(
                  message: isFasting
                      ? (counted
                          ? l10n.fastingEndedToast
                          : l10n.fastingEndedShortToast)
                      : l10n.fastingStartedToast,
                  onUndo: () => notifier.restoreConfig(previous),
                );
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: isFasting ? null : GlowDecorations.coralGradient,
                  color: isFasting ? c.surface : null,
                  borderRadius: BorderRadius.circular(16),
                  border: isFasting ? Border.all(color: c.hairline) : null,
                  boxShadow: isFasting ? null : GlowDecorations.coralGlow(),
                ),
                child: Center(
                  child: Text(
                    isFasting ? l10n.fastingEndNow : l10n.fastingStartNow,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isFasting ? c.ink : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 进食窗口内且今日已有餐食记录：提供「从最后一餐开始」一键同步
          if (!isFasting && latestMealAt != null) ...[
            const SizedBox(height: 8),
            Semantics(
              button: true,
              label: l10n.fastingStartFromLastMeal(
                ltrNumber(FastingConfig.formatMinutes(
                  latestMealAt.hour * 60 + latestMealAt.minute,
                )),
              ),
              child: GlowPressable(
                onTap: () async {
                  HapticFeedback.selectionClick();
                  final previous = config;
                  final tapAt = DateTime.now();
                  if (latestMealAt.isAfter(tapAt)) {
                    // 记录时间因时钟误差略晚于当前时刻时按当前时刻起算，避免被当成未开始。
                    await notifier.startFastNow(at: tapAt);
                  } else {
                    await notifier.startFastNow(at: latestMealAt);
                  }
                  if (!context.mounted || !mounted) return;
                  setState(() => _now = DateTime.now());
                  _showInlineUndoToast(
                    message: l10n.fastingStartedToast,
                    onUndo: () => notifier.restoreConfig(previous),
                  );
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    vertical: 11,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      l10n.fastingStartFromLastMeal(
                        ltrNumber(FastingConfig.formatMinutes(
                          latestMealAt.hour * 60 + latestMealAt.minute,
                        )),
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.inkOnWarm,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],

          if (snap.isManual || config.manualFastEndedAt != null) ...[
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: () async {
                  HapticFeedback.selectionClick();
                  final previous = config;
                  await notifier.resetToSchedule();
                  if (!context.mounted || !mounted) return;
                  setState(() => _now = DateTime.now());
                  _showInlineUndoToast(
                    message: l10n.fastingResetSchedule,
                    onUndo: () => notifier.restoreConfig(previous),
                  );
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                ),
                child: Text(
                  l10n.fastingResetSchedule,
                  style: TextStyle(fontSize: 12, color: c.inkTertiary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool isLast;

  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: GlowPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minHeight: 44),
          margin: EdgeInsetsDirectional.only(end: isLast ? 0 : 7),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            // 选中胶囊承载白字：用加深珊瑚，白字对比度 ≥5:1
            color: selected ? GlowColors.coralText : c.sunkener,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : c.inkOnWarm,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimePickerCard extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _TimePickerCard({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final gt = context.glowText;
    return Semantics(
      button: true,
      label: '$label: $value',
      child: GlowPressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: c.sunkener,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gt.label.copyWith(color: c.inkTertiary),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: GlowFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.schedule_rounded, size: 16, color: c.inkTertiary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 24 小时断食 / 进食分布条（固定 LTR 对应 00:00 → 24:00）
class _DayWindowBar extends StatelessWidget {
  final int startMinutes;
  final int endMinutes;
  final Color fastColor;
  final Color eatColor;

  const _DayWindowBar({
    required this.startMinutes,
    required this.endMinutes,
    required this.fastColor,
    required this.eatColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              width: double.infinity,
              child: CustomPaint(
                painter: _DayWindowPainter(
                  startMinutes: startMinutes,
                  endMinutes: endMinutes,
                  fastColor: fastColor,
                  eatColor: eatColor,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final tick in const ['00', '06', '12', '18', '24'])
                Text(
                  tick,
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 10,
                    color: c.inkTertiary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // 图例：不标颜色含义的话，这条双色条只能靠猜哪段是断食
          Row(
            children: [
              _legendDot(context, fastColor, context.l10n.fastingPhaseFasting),
              const SizedBox(width: 14),
              _legendDot(context, eatColor, context.l10n.fastingPhaseEating),
            ],
          ),
        ],
      ),
    );
  }
}

Widget _legendDot(BuildContext context, Color color, String label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: TextStyle(
          fontFamily: GlowFonts.body,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: context.glowColors.inkSecondary,
        ),
      ),
    ],
  );
}

class _DayWindowPainter extends CustomPainter {
  final int startMinutes;
  final int endMinutes;
  final Color fastColor;
  final Color eatColor;

  const _DayWindowPainter({
    required this.startMinutes,
    required this.endMinutes,
    required this.fastColor,
    required this.eatColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final eatPaint = Paint()..color = eatColor;
    final fastPaint = Paint()..color = fastColor;

    canvas.drawRect(Offset.zero & size, eatPaint);

    final startX = (startMinutes / 1440) * size.width;
    final endX = (endMinutes / 1440) * size.width;

    if (endMinutes > startMinutes) {
      canvas.drawRect(
        Rect.fromLTRB(startX, 0, endX, size.height),
        fastPaint,
      );
    } else {
      // 跨午夜：[start..24:00] 与 [00:00..end]
      canvas.drawRect(
        Rect.fromLTRB(startX, 0, size.width, size.height),
        fastPaint,
      );
      canvas.drawRect(
        Rect.fromLTRB(0, 0, endX, size.height),
        fastPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DayWindowPainter oldDelegate) =>
      oldDelegate.startMinutes != startMinutes ||
      oldDelegate.endMinutes != endMinutes ||
      oldDelegate.fastColor != fastColor ||
      oldDelegate.eatColor != eatColor;
}

class _RecentSevenDaysSection extends StatelessWidget {
  final FastingConfig config;
  final DateTime now;

  const _RecentSevenDaysSection({
    required this.config,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final gt = context.glowText;
    final days = recentSevenDaysFasting(config, now);
    final completedCount = days.where((d) => d.completed).length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.sunkener,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.fastingRecent7Days(completedCount),
            style: gt.caption.copyWith(
              color: c.inkSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final day in days)
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: day.completed
                              ? GlowColors.success
                              : Colors.transparent,
                          border: day.completed
                              ? null
                              : Border.all(
                                  color: day.isToday
                                      ? GlowColors.coral
                                      : c.hairline,
                                  width: day.isToday ? 1.8 : 1.3,
                                ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        AppDateUtils.weekdayShortNameByNumber(
                          AppDateUtils.stringToDate(day.date).weekday,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 10,
                          fontWeight:
                              day.isToday ? FontWeight.w600 : FontWeight.w400,
                          color: day.isToday ? c.coralText : c.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GlowTimeWheelSheet extends StatefulWidget {
  final String title;
  final int initialMinutes;

  const _GlowTimeWheelSheet({
    required this.title,
    required this.initialMinutes,
  });

  @override
  State<_GlowTimeWheelSheet> createState() => _GlowTimeWheelSheetState();
}

class _GlowTimeWheelSheetState extends State<_GlowTimeWheelSheet> {
  late int _hour;
  late int _minute;
  late final FixedExtentScrollController _hourController;
  late final FixedExtentScrollController _minController;

  @override
  void initState() {
    super.initState();
    _hour = (widget.initialMinutes ~/ 60).clamp(0, 23);
    _minute = (widget.initialMinutes % 60).clamp(0, 59);
    _hourController = FixedExtentScrollController(initialItem: _hour);
    _minController = FixedExtentScrollController(initialItem: _minute);
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final l10n = context.l10n;
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(GlowRadius.sheet),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Semantics(
                button: true,
                label: l10n.commonCancel,
                child: GlowPressable(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    child: Text(
                      l10n.commonCancel,
                      style: TextStyle(
                        fontSize: 14,
                        color: c.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: l10n.commonDone,
                child: GlowPressable(
                  onTap: () => Navigator.of(context).pop(_hour * 60 + _minute),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: GlowColors.coralText,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      l10n.commonDone,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 176,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Expanded(
                    child: CupertinoPicker(
                      scrollController: _hourController,
                      itemExtent: 40,
                      useMagnifier: true,
                      magnification: 1.1,
                      onSelectedItemChanged: (idx) {
                        HapticFeedback.selectionClick();
                        _hour = idx;
                      },
                      children: [
                        for (var h = 0; h < 24; h++)
                          Center(
                            child: Text(
                              h.toString().padLeft(2, '0'),
                              style: TextStyle(
                                fontFamily: GlowFonts.display,
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                                color: c.ink,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    ':',
                    style: TextStyle(
                      fontFamily: GlowFonts.display,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: c.inkSecondary,
                    ),
                  ),
                  Expanded(
                    child: CupertinoPicker(
                      scrollController: _minController,
                      itemExtent: 40,
                      useMagnifier: true,
                      magnification: 1.1,
                      onSelectedItemChanged: (idx) {
                        HapticFeedback.selectionClick();
                        _minute = idx;
                      },
                      children: [
                        for (var m = 0; m < 60; m++)
                          Center(
                            child: Text(
                              m.toString().padLeft(2, '0'),
                              style: TextStyle(
                                fontFamily: GlowFonts.display,
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                                color: c.ink,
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
        ],
      ),
    );
  }
}
