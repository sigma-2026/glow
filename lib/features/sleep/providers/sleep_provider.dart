import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/data/models/sleep_record.dart';
import 'package:glow_app/data/repositories/sleep_repository.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/core/services/widget_bridge.dart';

/// 睡眠仓库 Provider
final sleepRepositoryProvider = Provider<SleepRepository>((ref) {
  return SleepRepository();
});

/// 所有睡眠记录 Provider
final allSleepRecordsProvider = FutureProvider<List<SleepRecord>>((ref) async {
  final repository = ref.watch(sleepRepositoryProvider);
  return repository.getAllRecords();
});

/// 今日睡眠记录 Provider
final todaySleepProvider = FutureProvider<SleepRecord?>((ref) async {
  final repository = ref.watch(sleepRepositoryProvider);
  return repository.getTodayRecord();
});

/// 指定日期睡眠记录 Provider
final sleepByDateProvider = FutureProvider.family<SleepRecord?, String>((ref, date) async {
  final repository = ref.watch(sleepRepositoryProvider);
  return repository.getRecordByDate(date);
});

/// 过去 30 天睡眠达标统计 Provider
final sleepLast30DaysStatsProvider = FutureProvider<Map<String, int>>((ref) async {
  final repository = ref.watch(sleepRepositoryProvider);
  return repository.getLast30DaysStats();
});

/// 睡眠达标率 Provider（过去 30 天）
final sleepAchievementRateProvider = FutureProvider<double>((ref) async {
  final repository = ref.watch(sleepRepositoryProvider);
  return repository.getAchievementRate(30);
});

/// 睡眠记录状态通知器
class SleepNotifier extends StateNotifier<AsyncValue<SleepRecord?>> {
  final SleepRepository _repository;
  final Ref _ref;

  SleepNotifier(this._repository, this._ref) : super(const AsyncValue.loading()) {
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
    _ref.invalidate(todaySleepProvider);
    _ref.invalidate(allSleepRecordsProvider);
    _ref.invalidate(sleepLast30DaysStatsProvider);
    _ref.invalidate(sleepAchievementRateProvider);
    _ref.invalidate(sleepByDateProvider);
    // 刷新数据总览相关 provider
    _ref.invalidate(allDailySummariesProvider);
    _ref.invalidate(todaySummaryProvider);
    _ref.invalidate(summaryByDateProvider);
    // 桌面小组件读的是同一张表，数据变了要叫它重画。
    // 放在这里而不是每个保存方法里：refresh 是所有写入路径的汇合点。
    WidgetBridge.refresh();
  }

  /// 保存睡眠打卡（乐观更新）
  Future<void> saveSleep(String date, bool isEarlySleep) async {
    final previous = state;
    final isToday = date == AppDateUtils.today;
    if (isToday) {
      final now = DateTime.now();
      final existing = previous.valueOrNull;
      state = AsyncValue.data(
        existing?.copyWith(isEarlySleep: isEarlySleep, updatedAt: now) ??
            SleepRecord(
              id: 'pending_${now.microsecondsSinceEpoch}',
              date: date,
              isEarlySleep: isEarlySleep,
              createdAt: now,
              updatedAt: now,
            ),
      );
    }
    try {
      await _repository.saveRecord(date, isEarlySleep);
      await refresh();
    } catch (e) {
      if (isToday) {
        state = previous;
      }
      rethrow;
    }
  }

  /// 删除睡眠记录
  Future<void> deleteSleep(String id) async {
    await _repository.deleteRecord(id);
    await refresh();
  }

  /// 恢复今日睡眠到指定历史快照（用于 1-tap 撤销）
  Future<void> restoreToday(SleepRecord? previous) async {
    await restoreDate(AppDateUtils.today, previous);
  }

  /// 把 [date] 的睡眠打卡恢复到写入前的快照（null = 原本没有记录）
  Future<void> restoreDate(String date, SleepRecord? previous) async {
    final current = await _repository.getRecordByDate(date);
    if (current != null) {
      await _repository.deleteRecord(current.id);
    }
    if (previous != null) {
      await _repository.saveRecord(date, previous.isEarlySleep);
    }
    await refresh();
  }

  /// 切换今日睡眠状态
  Future<void> toggleTodaySleep() async {
    try {
      final currentRecord = state.value;
      final newStatus = !(currentRecord?.isEarlySleep ?? false);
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

/// 今日睡眠状态 Provider
final sleepNotifierProvider = StateNotifierProvider<SleepNotifier, AsyncValue<SleepRecord?>>((ref) {
  final repository = ref.watch(sleepRepositoryProvider);
  return SleepNotifier(repository, ref);
});
