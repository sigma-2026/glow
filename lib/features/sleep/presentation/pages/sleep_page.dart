import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/services/date_change_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:glow_app/core/widgets/habit_history_grid.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';

/// 睡眠打卡页面：暖调二选一 + 近 30 天可交互热力格
class SleepPage extends ConsumerStatefulWidget {
  final DateTime? initialDate;

  const SleepPage({super.key, this.initialDate});

  @override
  ConsumerState<SleepPage> createState() => _SleepPageState();
}

class _SleepPageState extends ConsumerState<SleepPage> {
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

    final rawToday = ref.watch(sleepNotifierProvider).valueOrNull;
    final todayStr = AppDateUtils.today;
    final allSleep = ref.watch(allSleepRecordsProvider).valueOrNull ?? const [];
    final selectedDateStr = AppDateUtils.dateToString(_selectedDate);
    final isSelectedToday = selectedDateStr == todayStr;
    final selectedSleep = isSelectedToday
        ? (rawToday != null && rawToday.date == todayStr ? rawToday : null)
        : allSleep.where((r) => r.date == selectedDateStr).firstOrNull;
    final targets = ref.watch(habitTargetsProvider).valueOrNull ??
        (sleepHour: 0.0, waterLiters: 1.0);
    final targetLabel = formatSleepTargetTime(targets.sleepHour);

    final statusByDate = {
      for (final r in allSleep) r.date: r.isEarlySleep,
    };

    final now = DateTime.now();
    final cutoff = AppDateUtils.dateToString(
      DateTime(now.year, now.month, now.day - 29),
    );
    final achievedCount = allSleep
        .where((r) => r.isEarlySleep && r.date.compareTo(cutoff) >= 0)
        .length;

    Future<void> selectForDate(bool value) async {
      if (_saving) return;
      _saving = true;
      try {
        final previous = selectedSleep;
        final notifier = ref.read(sleepNotifierProvider.notifier);
        final repo = ref.read(sleepRepositoryProvider);
        if (previous != null && previous.isEarlySleep == value) {
          if (isSelectedToday) {
            await notifier.restoreToday(null);
          } else {
            await notifier.deleteSleep(previous.id);
          }
          if (!context.mounted) return;
          showUndoSnackBar(
            context,
            message: l10n.commonDeleted,
            onUndo: () => isSelectedToday
                ? notifier.restoreToday(previous)
                : notifier.saveSleep(selectedDateStr, previous.isEarlySleep),
          );
          return;
        }
        await notifier.saveSleep(selectedDateStr, value);
        if (!context.mounted) return;
        showUndoSnackBar(
          context,
          message: l10n.recordSleepSaved,
          onUndo: () async {
            if (isSelectedToday) {
              await notifier.restoreToday(previous);
            } else if (previous == null) {
              final created = await repo.getRecordByDate(selectedDateStr);
              if (created != null) { await notifier.deleteSleep(created.id); }
            } else {
              await notifier.saveSleep(selectedDateStr, previous.isEarlySleep);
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
                        l10n.sleepCheckInTitle,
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
                  label: l10n.settingsSleepGoal,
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
                          color: c.sleepSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          selectedSleep?.isEarlySleep == true
                              ? Icons.check_circle_rounded
                              : Icons.bedtime_outlined,
                          color: selectedSleep?.isEarlySleep == true
                              ? c.yesSelected
                              : GlowColors.sleep,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.sleepQuestion(targetLabel),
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
                        child: _ChoiceCard(
                          label: l10n.commonYes,
                          icon: Icons.check_rounded,
                          selected: selectedSleep?.isEarlySleep == true,
                          selectedColor: c.yesSelected,
                          onTap: () => selectForDate(true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ChoiceCard(
                          label: l10n.commonNo,
                          icon: Icons.close_rounded,
                          selected: selectedSleep != null && !selectedSleep.isEarlySleep,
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

            // 近 30 天热力格（点任意天：未记 → 达标 → 未达标 → 删除）
            HabitHistoryGrid(
              title: l10n.sleepHistory30Days(achievedCount),
              statusByDate: statusByDate,
              achievedColor: c.yesSelected,
              selectedDateStr: selectedDateStr,
              onTapDate: (dateStr) async {
                if (_saving) return;
                _saving = true;
                try {
                  final notifier = ref.read(sleepNotifierProvider.notifier);
                  final repo = ref.read(sleepRepositoryProvider);
                  final existing = allSleep
                      .where((r) => r.date == dateStr)
                      .firstOrNull;
                  final String statusText;
                  if (existing == null) {
                    await notifier.saveSleep(dateStr, true);
                    statusText = l10n.commonAchieved;
                  } else if (existing.isEarlySleep) {
                    await notifier.saveSleep(dateStr, false);
                    statusText = l10n.commonNotAchieved;
                  } else {
                    await notifier.deleteSleep(existing.id);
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
                          await notifier.deleteSleep(created.id);
                        }
                      } else {
                        await notifier.saveSleep(dateStr, existing.isEarlySleep);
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
                    color: GlowColors.sleep,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.sleepTip(targetLabel),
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

class _ChoiceCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;

  const _ChoiceCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    // 两个大按钮是二选一：读屏要能听出「是否选中」，否则不知道今天记的是哪项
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
