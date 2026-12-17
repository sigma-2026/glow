import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/features/fasting/logic/fasting_calculator.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';

/// 轻断食状态管理
class FastingNotifier extends StateNotifier<FastingConfig> {
  final PreferencesService _prefs;
  bool _dirty = false;

  FastingNotifier([PreferencesService? prefs])
      : _prefs = prefs ?? PreferencesService.instance,
        super(FastingConfig.defaults) {
    _load();
  }

  void _load() {
    _prefs.init().then((_) {
      if (!mounted || _dirty) return;
      state = _prefs.getFastingConfig();
    });
  }

  Future<void> _persist(FastingConfig next) async {
    _dirty = true;
    state = next;
    await _prefs.setFastingConfig(next);
  }

  /// 开启或关闭轻断食（保留用户的时段设置与历史，不丢配置）
  Future<void> setEnabled(bool enabled, {DateTime? now}) async {
    final current = now ?? DateTime.now();
    if (enabled) {
      await _persist(
        state.copyWith(
          enabled: true,
          enabledAt: current,
          clearManualStart: true,
          clearManualEnd: true,
        ),
      );
    } else {
      await _persist(
        state.copyWith(
          enabled: false,
          clearManualStart: true,
          clearManualEnd: true,
        ),
      );
    }
  }

  /// 设定轻断食时间段（从 [startMinutes] 到 [endMinutes]，支持跨午夜与当日窗口）
  Future<bool> setSchedule({
    required int startMinutes,
    required int endMinutes,
  }) async {
    if (!FastingConfig.isValidSchedule(startMinutes, endMinutes)) {
      return false;
    }
    await _persist(
      state.copyWith(
        startMinutes: startMinutes,
        endMinutes: endMinutes,
        clearManualEnd: true,
      ),
    );
    return true;
  }

  /// 应用预设方案（12:12 / 14:10 / 16:8 / 18:6）
  Future<void> applyPreset(FastingPreset preset) async {
    await setSchedule(
      startMinutes: preset.startMinutes,
      endMinutes: preset.endMinutes,
    );
  }

  /// 手动立即开始本次断食（或从最后一餐时间开始）
  Future<void> startFastNow({DateTime? at}) async {
    final when = at ?? DateTime.now();
    await _persist(
      state.copyWith(
        enabled: true,
        enabledAt: state.enabledAt ?? when,
        manualFastStartAt: when,
        clearManualEnd: true,
      ),
    );
  }

  /// 手动结束当前断食（超过 60 分钟时计入历史，避免误触污染数据）。
  ///
  /// 返回本次是否计入了达成历史：不到 60 分钟就结束的断食不计入，
  /// 界面据此换一句提示，避免用户以为「明明结束了却没记上」。
  Future<bool> endFastNow({DateTime? at}) async {
    final now = at ?? DateTime.now();
    final snap = computeFastingSnapshot(state, now);
    var nextHistory = state.history;
    final wasFasting = snap.phase == FastingPhase.fasting;
    final counted = wasFasting && snap.elapsed.inMinutes >= 60;

    if (counted) {
      final dateStr = AppDateUtils.dateToString(now);
      final entry = FastingLogEntry(
        date: dateStr,
        startAt: snap.windowStart,
        endAt: now,
        targetMinutes: snap.targetDuration.inMinutes,
        reached: snap.elapsed >= snap.targetDuration,
      );
      final existingIdx = state.history.indexWhere((e) => e.date == dateStr);
      // 若当天已有一次达标记录，而本次未达标，不把当天的达标降级为未达标
      if (existingIdx < 0 || entry.reached || !state.history[existingIdx].reached) {
        final filtered = state.history.where((e) => e.date != dateStr).toList();
        filtered.add(entry);
        nextHistory = filtered.length > FastingConfig.maxHistoryEntries
            ? filtered.sublist(filtered.length - FastingConfig.maxHistoryEntries)
            : filtered;
      }
    }

    await _persist(
      state.copyWith(
        clearManualStart: true,
        manualFastEndedAt: now,
        history: nextHistory,
      ),
    );
    return counted || !wasFasting;
  }

  /// 清除单次手动调整，恢复按每日固定时间表自动运行
  Future<void> resetToSchedule() async {
    await _persist(
      state.copyWith(
        clearManualStart: true,
        clearManualEnd: true,
      ),
    );
  }

  /// 撤销用：恢复到指定快照
  Future<void> restoreConfig(FastingConfig previous) async {
    await _persist(previous);
  }

  /// 幂等结算自然完成的计划窗口
  Future<void> settleIfNeeded({DateTime? now}) async {
    final settled = settleFastingHistory(state, now ?? DateTime.now());
    if (!listEquals(settled.history, state.history) ||
        settled.manualFastStartAt != state.manualFastStartAt) {
      await _persist(settled);
    }
  }

  /// 清除所有数据时重置
  Future<void> clear() async {
    _dirty = true;
    await _prefs.resetFasting();
    state = FastingConfig.defaults;
  }
}

final fastingNotifierProvider =
    StateNotifierProvider<FastingNotifier, FastingConfig>((ref) {
  return FastingNotifier();
});
