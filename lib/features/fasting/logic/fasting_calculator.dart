import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';

/// 轻断食当前阶段
enum FastingPhase { disabled, fasting, eating }

/// 某个时刻下的轻断食实时快照（纯函数计算）
class FastingSnapshot {
  final FastingPhase phase;
  final DateTime windowStart;
  final DateTime windowEnd;
  final Duration elapsed;
  final Duration remaining;
  final Duration targetDuration;
  final double progress;
  final bool isManual;
  final bool isGoalReached;

  const FastingSnapshot({
    required this.phase,
    required this.windowStart,
    required this.windowEnd,
    required this.elapsed,
    required this.remaining,
    required this.targetDuration,
    required this.progress,
    required this.isManual,
    required this.isGoalReached,
  });

  factory FastingSnapshot.disabled(DateTime now) => FastingSnapshot(
        phase: FastingPhase.disabled,
        windowStart: now,
        windowEnd: now,
        elapsed: Duration.zero,
        remaining: Duration.zero,
        targetDuration: Duration.zero,
        progress: 0,
        isManual: false,
        isGoalReached: false,
      );
}

({DateTime start, DateTime end}) _scheduledWindowForDayOffset(
  DateTime today,
  int dayOffset,
  int startMinutes,
  int endMinutes,
) {
  final startHour = startMinutes ~/ 60;
  final startMin = startMinutes % 60;
  final endHour = endMinutes ~/ 60;
  final endMin = endMinutes % 60;
  final endDayOffset = endMinutes <= startMinutes ? dayOffset + 1 : dayOffset;

  final start = DateTime(
    today.year,
    today.month,
    today.day + dayOffset,
    startHour,
    startMin,
  );
  final end = DateTime(
    today.year,
    today.month,
    today.day + endDayOffset,
    endHour,
    endMin,
  );
  return (start: start, end: end);
}

/// 根据配置与当前时刻计算断食/进食窗口、进度与剩余时长
FastingSnapshot computeFastingSnapshot(FastingConfig config, DateTime now) {
  if (!config.enabled) {
    return FastingSnapshot.disabled(now);
  }

  // 1. 手动提前开始 / 按最后一餐开始（超过 48 小时未结束视为过期，退回计划窗口）
  final manualStart = config.manualFastStartAt;
  if (manualStart != null &&
      now.difference(manualStart) <= const Duration(hours: 48)) {
    final target = config.fastingDuration;
    final windowEnd = manualStart.add(target);
    // 结束时可能出现 now 略早于 manualStart（时钟取整/陈旧快照），按 0 处理而不是退回固定计划。
    final elapsed = now.isAfter(manualStart) ? now.difference(manualStart) : Duration.zero;
    final reached = elapsed >= target;
    final remaining = reached ? Duration.zero : target - elapsed;
    final progress = target.inSeconds <= 0
        ? 1.0
        : (elapsed.inSeconds / target.inSeconds).clamp(0.0, 1.0).toDouble();

    return FastingSnapshot(
      phase: FastingPhase.fasting,
      windowStart: manualStart,
      windowEnd: windowEnd,
      elapsed: elapsed,
      remaining: remaining,
      targetDuration: target,
      progress: progress,
      isManual: true,
      isGoalReached: reached,
    );
  }

  // 2. 按每日固定计划窗口计算
  final today = DateTime(now.year, now.month, now.day);
  final windows = [
    for (var offset = -2; offset <= 2; offset++)
      _scheduledWindowForDayOffset(
        today,
        offset,
        config.startMinutes,
        config.endMinutes,
      ),
  ];

  for (var i = 0; i < windows.length; i++) {
    final w = windows[i];
    if (!now.isBefore(w.start) && now.isBefore(w.end)) {
      final endedAt = config.manualFastEndedAt;
      if (endedAt != null &&
          !endedAt.isBefore(w.start) &&
          endedAt.isBefore(w.end) &&
          !endedAt.isAfter(now)) {
        // 本轮断食已被用户提前结束 → 切入进食窗口直到下一轮开始
        final nextStart = windows[i + 1].start;
        final total = nextStart.difference(endedAt);
        final elapsed = now.difference(endedAt);
        final remaining = nextStart.difference(now);
        final progress = total.inSeconds <= 0
            ? 1.0
            : (elapsed.inSeconds / total.inSeconds).clamp(0.0, 1.0).toDouble();
        return FastingSnapshot(
          phase: FastingPhase.eating,
          windowStart: endedAt,
          windowEnd: nextStart,
          elapsed: elapsed,
          remaining: remaining,
          targetDuration: total,
          progress: progress,
          isManual: false,
          isGoalReached: false,
        );
      }

      final target = w.end.difference(w.start);
      final elapsed = now.difference(w.start);
      final remaining = w.end.difference(now);
      final progress = target.inSeconds <= 0
          ? 1.0
          : (elapsed.inSeconds / target.inSeconds).clamp(0.0, 1.0).toDouble();
      return FastingSnapshot(
        phase: FastingPhase.fasting,
        windowStart: w.start,
        windowEnd: w.end,
        elapsed: elapsed,
        remaining: remaining,
        targetDuration: target,
        progress: progress,
        isManual: false,
        isGoalReached: false,
      );
    }
  }

  // 3. 当前不在任何断食窗口内 → 进食窗口
  DateTime eatingStart = windows.first.end;
  for (final w in windows) {
    if (!w.end.isAfter(now)) {
      eatingStart = w.end;
    }
  }
  final endedAt = config.manualFastEndedAt;
  if (endedAt != null && !endedAt.isAfter(now) && endedAt.isAfter(eatingStart)) {
    eatingStart = endedAt;
  }

  DateTime nextFastStart = windows.last.start;
  for (final w in windows) {
    if (w.start.isAfter(now)) {
      nextFastStart = w.start;
      break;
    }
  }

  final total = nextFastStart.difference(eatingStart);
  final elapsed = now.difference(eatingStart);
  final remaining = nextFastStart.difference(now);
  final progress = total.inSeconds <= 0
      ? 1.0
      : (elapsed.inSeconds / total.inSeconds).clamp(0.0, 1.0).toDouble();

  return FastingSnapshot(
    phase: FastingPhase.eating,
    windowStart: eatingStart,
    windowEnd: nextFastStart,
    elapsed: elapsed,
    remaining: remaining,
    targetDuration: total,
    progress: progress,
    isManual: false,
    isGoalReached: false,
  );
}

/// 幂等结算开启后的自然完成计划窗口（近 30 天内，绝不追记开启轻断食之前的历史天数）
FastingConfig settleFastingHistory(FastingConfig config, DateTime now) {
  final enabledAt = config.enabledAt;
  if (!config.enabled || enabledAt == null) {
    return config;
  }

  final manualStart = config.manualFastStartAt;
  final staleManual =
      manualStart != null && now.difference(manualStart) > const Duration(hours: 48);
  if (manualStart != null && !staleManual) {
    return config;
  }

  final today = DateTime(now.year, now.month, now.day);
  final existingDates = {for (final e in config.history) e.date};
  final endedAt = config.manualFastEndedAt;
  final added = <FastingLogEntry>[];

  for (var offset = -30; offset <= 0; offset++) {
    final w = _scheduledWindowForDayOffset(
      today,
      offset,
      config.startMinutes,
      config.endMinutes,
    );
    if (w.end.isAfter(now)) continue;
    if (w.start.isBefore(enabledAt)) continue;
    if (endedAt != null &&
        !endedAt.isBefore(w.start) &&
        endedAt.isBefore(w.end)) {
      continue;
    }

    final endDateStr = AppDateUtils.dateToString(w.end);
    if (existingDates.contains(endDateStr)) continue;
    existingDates.add(endDateStr);
    added.add(
      FastingLogEntry(
        date: endDateStr,
        startAt: w.start,
        endAt: w.end,
        targetMinutes: w.end.difference(w.start).inMinutes,
        reached: true,
      ),
    );
  }

  if (added.isEmpty && !staleManual) {
    return config;
  }

  final nextHistory = [...config.history, ...added];
  nextHistory.sort((a, b) => a.date.compareTo(b.date));
  final trimmed = nextHistory.length > FastingConfig.maxHistoryEntries
      ? nextHistory.sublist(nextHistory.length - FastingConfig.maxHistoryEntries)
      : nextHistory;
  return config.copyWith(
    history: trimmed,
    clearManualStart: staleManual,
  );
}

/// 生成近 7 天（含今天）轻断食达标状态列表
List<({String date, bool completed, bool isToday})> recentSevenDaysFasting(
  FastingConfig config,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final todayStr = AppDateUtils.dateToString(today);
  final completedDates = {
    for (final entry in config.history)
      if (entry.reached) entry.date,
  };

  return [
    for (var i = 6; i >= 0; i--)
      () {
        final d = DateTime(today.year, today.month, today.day - i);
        final s = AppDateUtils.dateToString(d);
        return (
          date: s,
          completed: completedDates.contains(s),
          isToday: s == todayStr,
        );
      }(),
  ];
}
