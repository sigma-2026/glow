import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/services/date_change_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:glow_app/core/widgets/habit_history_grid.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';

/// 饮水打卡页面：暖调二选一 + 近 30 天可交互热力格
class WaterPage extends ConsumerStatefulWidget {
  final DateTime? initialDate;

  const WaterPage({super.key, this.initialDate});

  @override
  ConsumerState<WaterPage> createState() => _WaterPageState();
}

class _WaterPageState extends ConsumerState<WaterPage> {
  bool _saving = false;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final init = widget.initialDate;
    if (init != null) {
      final normalized = DateTime(init.year, init.month, init.day);
      _selectedDate = normalized.isAfter(today) ? today : normalized;
    } else {
      _selectedDate = today;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dateChangeEventProvider);
    final c = context.glowColors;
    final gt = context.glowText;
    final l10n = context.l10n;

    final rawToday = ref.watch(waterNotifierProvider).valueOrNull;
    final todayStr = AppDateUtils.today;
    final allWater = ref.watch(allWaterRecordsProvider).valueOrNull ?? const [];
    final selectedDateStr = AppDateUtils.dateToString(_selectedDate);
    final isSelectedToday = selectedDateStr == todayStr;
    final selectedWater = isSelectedToday
        ? (rawToday != null && rawToday.date == todayStr ? rawToday : null)
        : allWater.where((r) => r.date == selectedDateStr).firstOrNull;
    final targets = ref.watch(habitTargetsProvider).valueOrNull ??
        (sleepHour: 0.0, waterLiters: 1.0);
    final targetLabel =
        l10n.waterLiters(AppNumberFormat.compact(targets.waterLiters));

    final statusByDate = {
      for (final r in allWater) r.date: r.isEnoughWater,
    };

    final now = DateTime.now();
    final cutoff = AppDateUtils.dateToString(
      DateTime(now.year, now.month, now.day - 29),
    );
    final achievedCount = allWater
        .where((r) => r.isEnoughWater && r.date.compareTo(cutoff) >= 0)
        .length;

    Future<void> selectForDate(bool value) async {
      if (_saving) return;
      _saving = true;
      try {
        final previous = selectedWater;
        final notifier = ref.read(waterNotifierProvider.notifier);
        final repo = ref.read(waterRepositoryProvider);
        if (previous != null && previous.isEnoughWater == value) {
          if (isSelectedToday) {
            await notifier.restoreToday(null);
          } else {
            await notifier.deleteWater(previous.id);
          }
          if (!context.mounted) return;
          showUndoSnackBar(
            context,
            message: l10n.commonDeleted,
            onUndo: () => isSelectedToday
                ? notifier.restoreToday(previous)
                : notifier.saveWater(selectedDateStr, previous.isEnoughWater),
          );
          return;
        }
        await notifier.saveWater(selectedDateStr, value);
        if (!context.mounted) return;
        showUndoSnackBar(
          context,
          message: l10n.recordWaterSaved,
          onUndo: () async {
            if (isSelectedToday) {
              await notifier.restoreToday(previous);
            } else if (previous == null) {
              final created = await repo.getRecordByDate(selectedDateStr);
              if (created != null) { await notifier.deleteWater(created.id); }
            } else {
              await notifier.saveWater(selectedDateStr, previous.isEnoughWater);
            }
          },
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.commonSaveFailed('$e')),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      } finally {
        _saving = false;
      }
    }

    return Scaffold(
      backgroundColor: c.canvas,
      bottomNavigationBar: const GlowThumbBar(),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          physics: const BouncingScrollPhysics(),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.waterCheckInTitle,
                        style: TextStyle(
                          fontFamily: GlowFonts.display,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppDateUtils.formatFullDate(_selectedDate),
                        style: gt.caption,
                      ),
                    ],
                  ),
                ),
                Semantics(
                  button: true,
                  label: l10n.settingsWaterGoal,
                  child: GlowPressable(
                    onTap: () => Navigator.pushNamed(context, AppRouter.settings),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: c.sunken,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.tune_rounded,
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
            const SizedBox(height: 16),

            // 今日打卡卡
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(GlowRadius.lg),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.waterSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          selectedWater?.isEnoughWater == true
                              ? Icons.check_circle_rounded
                              : Icons.water_drop_outlined,
                          color: selectedWater?.isEnoughWater == true
                              ? c.yesSelected
                              : GlowColors.water,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.waterQuestion(targetLabel),
                          style: gt.sectionTitle.copyWith(
                            fontSize: 16,
                            color: c.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _WaterChoiceCard(
                          label: l10n.commonYes,
                          icon: Icons.check_rounded,
                          selected: selectedWater?.isEnoughWater == true,
                          selectedColor: c.yesSelected,
                          onTap: () => selectForDate(true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _WaterChoiceCard(
                          label: l10n.commonNo,
                          icon: Icons.close_rounded,
                          selected:
                              selectedWater != null && !selectedWater.isEnoughWater,
                          selectedColor: GlowColors.coralText,
                          onTap: () => selectForDate(false),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            HabitHistoryGrid(
              title: l10n.waterHistory30Days(achievedCount),
              statusByDate: statusByDate,
              achievedColor: c.yesSelected,
              selectedDateStr: selectedDateStr,
              onTapDate: (dateStr) async {
                if (_saving) return;
                _saving = true;
                try {
                  final notifier = ref.read(waterNotifierProvider.notifier);
                  final repo = ref.read(waterRepositoryProvider);
                  final existing = allWater
                      .where((r) => r.date == dateStr)
                      .firstOrNull;
                  final String statusText;
                  if (existing == null) {
                    await notifier.saveWater(dateStr, true);
                    statusText = l10n.commonAchieved;
                  } else if (existing.isEnoughWater) {
                    await notifier.saveWater(dateStr, false);
                    statusText = l10n.commonNotAchieved;
                  } else {
                    await notifier.deleteWater(existing.id);
                    statusText = l10n.commonNotRecorded;
                  }
                  if (!context.mounted) return;
                  final dateLabel = AppDateUtils.formatDisplayDate(
                    AppDateUtils.stringToDate(dateStr),
                  );
                  showUndoSnackBar(
                    context,
                    message: l10n.habitDayUpdated(dateLabel, statusText),
                    onUndo: () async {
                      if (existing == null) {
                        final created = await repo.getRecordByDate(dateStr);
                        if (created != null) {
                          await notifier.deleteWater(created.id);
                        }
                      } else {
                        await notifier.saveWater(dateStr, existing.isEnoughWater);
                      }
                    },
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.commonSaveFailed('$e')),
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: Theme.of(context).colorScheme.error,
                    ),
                  );
                } finally {
                  _saving = false;
                }
              },
            ),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.sunkener,
                borderRadius: BorderRadius.circular(GlowRadius.md),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: GlowColors.water,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.waterTip(targetLabel),
                      style: gt.caption.copyWith(color: c.inkSecondary),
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

class _WaterChoiceCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;

  const _WaterChoiceCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GlowPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? selectedColor : c.sunkener,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? Colors.white : c.inkOnWarm,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : c.inkOnWarm,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
