import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/features/fasting/logic/fasting_calculator.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';
import 'package:glow_app/features/fasting/presentation/fasting_sheet.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';

/// 格式化轻断食时长（例如「12小时30分」或「45分钟」）
String formatFastingDuration(BuildContext context, Duration duration) {
  final totalMinutes = duration.inMinutes.clamp(0, 999 * 60);
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) {
    return context.l10n.fastingDurationM(minutes);
  }
  return context.l10n.fastingDurationHm(hours, minutes);
}

/// 首页轻断食状态卡片（仅在用户开启轻断食时展示）
class FastingHomeCard extends ConsumerStatefulWidget {
  const FastingHomeCard({super.key});

  @override
  ConsumerState<FastingHomeCard> createState() => _FastingHomeCardState();
}

class _FastingHomeCardState extends ConsumerState<FastingHomeCard>
    with WidgetsBindingObserver {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTicker(ref.read(fastingNotifierProvider).enabled);
    Future.microtask(() {
      if (!mounted) return;
      ref.read(fastingNotifierProvider.notifier).settleIfNeeded();
    });
  }

  void _syncTicker(bool enabled) {
    if (enabled && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!mounted) return;
        final config = ref.read(fastingNotifierProvider);
        if (config.enabled) {
          setState(() => _now = DateTime.now());
          ref.read(fastingNotifierProvider.notifier).settleIfNeeded(now: _now);
        } else {
          _ticker?.cancel();
          _ticker = null;
        }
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<FastingConfig>(fastingNotifierProvider, (prev, next) {
      _syncTicker(next.enabled);
      if (mounted && prev != next) {
        setState(() => _now = DateTime.now());
      }
    });
    final config = ref.watch(fastingNotifierProvider);
    if (!config.enabled) return const SizedBox.shrink();

    final c = context.glowColors;
    final gt = context.glowText;
    final l10n = context.l10n;
    final snap = computeFastingSnapshot(config, _now);
    final isLargeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final honeyTextColor =
        isDark ? GlowColors.honey : const Color(0xFF9A6B32);

    final isFasting = snap.phase == FastingPhase.fasting;
    final ringColor = !isFasting
        ? c.successText
        : (snap.isGoalReached ? c.successText : honeyTextColor);
    final ringTrackColor =
        isFasting ? c.weightSoft : c.successSoft;

    final statusTitle = !isFasting
        ? l10n.fastingPhaseEating
        : (snap.isGoalReached
            ? l10n.fastingGoalReached
            : l10n.fastingPhaseFasting);

    // 窗口时间段放在副标题里：标题行还要拉开/关闭按钮，两个 Flexible
    // 平分宽度时 "Eating window" 会被裁成 "Eating win..."。
    final windowRange = ltrNumber(
      '${FastingConfig.formatMinutes(snap.windowStart.hour * 60 + snap.windowStart.minute)}'
      '–'
      '${FastingConfig.formatMinutes(snap.windowEnd.hour * 60 + snap.windowEnd.minute)}',
    );
    final subtitle = !isFasting
        ? '${l10n.fastingPhaseEating} · $windowRange · '
            '${l10n.fastingUntilFastStarts(formatFastingDuration(context, snap.remaining))}'
        : '${snap.isGoalReached
                ? l10n.fastingElapsedReached(formatFastingDuration(context, snap.elapsed))
                : l10n.fastingElapsedAndLeft(
                    formatFastingDuration(context, snap.elapsed),
                    formatFastingDuration(context, snap.remaining),
                  )}';

    final actionButton = _FastingPillButton(
      label: isFasting ? l10n.fastingEndShort : l10n.fastingStartShort,
      filled: !isFasting,
      accentColor: isFasting ? honeyTextColor : c.coralText,
      onTap: () async {
        HapticFeedback.mediumImpact();
        final previous = config;
        final notifier = ref.read(fastingNotifierProvider.notifier);
        final tapAt = DateTime.now();
        if (isFasting) {
          final counted = await notifier.endFastNow(at: tapAt);
          if (!context.mounted || !mounted) return;
          // 时钟是 30 秒一跳的缓存值：不立刻刷新的话，新写入的手动开始/结束时间
          // 会晚于 _now，界面要过最多 30 秒才切到正确状态。
          setState(() => _now = DateTime.now());
          showUndoSnackBar(
            context,
            message: counted
                ? l10n.fastingEndedToast
                : l10n.fastingEndedShortToast,
            onUndo: () => notifier.restoreConfig(previous),
          );
        } else {
          await notifier.startFastNow(at: tapAt);
          if (!context.mounted || !mounted) return;
          setState(() => _now = DateTime.now());
          showUndoSnackBar(
            context,
            message: l10n.fastingStartedToast,
            onUndo: () => notifier.restoreConfig(previous),
          );
        }
      },
    );

    final leftContent = Row(
      children: [
        SizedBox(
          width: 46,
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 46,
                height: 46,
                child: CircularProgressIndicator(
                  value: snap.progress.clamp(0.0, 1.0),
                  strokeWidth: 4,
                  backgroundColor: ringTrackColor,
                  valueColor: AlwaysStoppedAnimation(ringColor),
                  strokeCap: StrokeCap.round,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    ltrNumber(config.ratioLabel),
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: GlowFonts.display,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: ringColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                statusTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gt.sectionTitle.copyWith(color: c.ink),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: gt.caption.copyWith(color: c.inkSecondary),
              ),
            ],
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Semantics(
        button: true,
        label: '$statusTitle, $subtitle',
        child: GlowPressable(
          onTap: () {
            HapticFeedback.selectionClick();
            showFastingSheet(context);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(GlowRadius.lg),
            ),
            child: isLargeText
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      leftContent,
                      const SizedBox(height: 10),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: actionButton,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: leftContent),
                      const SizedBox(width: 10),
                      actionButton,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _FastingPillButton extends StatelessWidget {
  final String label;
  final bool filled;
  final Color accentColor;
  final VoidCallback onTap;

  const _FastingPillButton({
    required this.label,
    required this.filled,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Semantics(
      button: true,
      label: label,
      child: GlowPressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: filled ? accentColor : c.sunken,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: filled ? Colors.white : c.inkOnWarm,
            ),
          ),
        ),
      ),
    );
  }
}
