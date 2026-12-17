import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/data/models/water_record.dart';
import 'package:glow_app/data/repositories/water_repository.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/core/services/widget_bridge.dart';

/// 饮水仓库 Provider
final waterRepositoryProvider = Provider<WaterRepository>((ref) {
  return WaterRepository();
});

/// 所有饮水记录 Provider
final allWaterRecordsProvider = FutureProvider<List<WaterRecord>>((ref) async {
  final repository = ref.watch(waterRepositoryProvider);
  return repository.getAllRecords();
});

/// 今日饮水记录 Provider
final todayWaterProvider = FutureProvider<WaterRecord?>((ref) async {
  final repository = ref.watch(waterRepositoryProvider);
  return repository.getTodayRecord();
});

/// 指定日期饮水记录 Provider
final waterByDateProvider = FutureProvider.family<WaterRecord?, String>((ref, date) async {
  final repository = ref.watch(waterRepositoryProvider);
  return repository.getRecordByDate(date);
});

/// 过去 30 天饮水达标统计 Provider
final waterLast30DaysStatsProvider = FutureProvider<Map<String, int>>((ref) async {
  final repository = ref.watch(waterRepositoryProvider);
  return repository.getLast30DaysStats();
});

/// 饮水达标率 Provider（过去 30 天）
final waterAchievementRateProvider = FutureProvider<double>((ref) async {
  final repository = ref.watch(waterRepositoryProvider);
  return repository.getAchievementRate(30);
});

/// 饮水记录状态通知器
class WaterNotifier extends StateNotifier<AsyncValue<WaterRecord?>> {
  final WaterRepository _repository;
  final Ref _ref;

  WaterNotifier(this._repository, this._ref) : super(const AsyncValue.loading()) {
    _loadTodayRecord();
  }

  Future<void> _loadTodayRecord({bool silent = false}) async {
    try {
      if (!silent && !state.hasValue) {
        state = const AsyncValue.loading();
      }
      final record = await _repository.getTodayRecord();
      state = AsyncValue.data(record);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// 刷新数据
  Future<void> refresh() async {
    await _loadTodayRecord(silent: true);
    _ref.invalidate(todayWaterProvider);
    _ref.invalidate(allWaterRecordsProvider);
    _ref.invalidate(waterLast30DaysStatsProvider);
    _ref.invalidate(waterAchievementRateProvider);
    _ref.invalidate(waterByDateProvider);
    // 刷新数据总览相关 provider
    _ref.invalidate(allDailySummariesProvider);
    _ref.invalidate(todaySummaryProvider);
    _ref.invalidate(summaryByDateProvider);
    // 桌面小组件读的是同一张表，数据变了要叫它重画。
    // 放在这里而不是每个保存方法里：refresh 是所有写入路径的汇合点。
    WidgetBridge.refresh();
  }

  /// 保存饮水打卡（乐观更新）
  Future<void> saveWater(String date, bool isEnoughWater) async {
    final previous = state;
    final isToday = date == AppDateUtils.today;
    if (isToday) {
      final now = DateTime.now();
      final existing = previous.valueOrNull;
      state = AsyncValue.data(
        existing?.copyWith(isEnoughWater: isEnoughWater, updatedAt: now) ??
            WaterRecord(
              id: 'pending_${now.microsecondsSinceEpoch}',
              date: date,
              isEnoughWater: isEnoughWater,
              createdAt: now,
              updatedAt: now,
            ),
      );
    }
    try {
      await _repository.saveRecord(date, isEnoughWater);
      await refresh();
    } catch (e) {
      if (isToday) {
        state = previous;
      }
      rethrow;
    }
  }

  /// 删除饮水记录
  Future<void> deleteWater(String id) async {
    await _repository.deleteRecord(id);
    await refresh();
  }

  /// 恢复今日饮水到指定历史快照（用于 1-tap 撤销）
  Future<void> restoreToday(WaterRecord? previous) async {
    await restoreDate(AppDateUtils.today, previous);
  }

  /// 把 [date] 的饮水打卡恢复到写入前的快照（null = 原本没有记录）
  Future<void> restoreDate(String date, WaterRecord? previous) async {
    final current = await _repository.getRecordByDate(date);
    if (current != null) {
      await _repository.deleteRecord(current.id);
    }
    if (previous != null) {
      await _repository.saveRecord(date, previous.isEnoughWater);
    }
    await refresh();
  }

  /// 切换今日饮水状态
  Future<void> toggleTodayWater() async {
    try {
      final currentRecord = state.value;
      final newStatus = !(currentRecord?.isEnoughWater ?? false);
      await _repository.saveRecord(
        AppDateUtils.today,
        newStatus,
      );
      await refresh();
    } catch (e) {
      rethrow;
    }
  }
}

/// 今日饮水状态 Provider
final waterNotifierProvider = StateNotifierProvider<WaterNotifier, AsyncValue<WaterRecord?>>((ref) {
  final repository = ref.watch(waterRepositoryProvider);
  return WaterNotifier(repository, ref);
});
