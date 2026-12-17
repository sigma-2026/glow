import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/health_sync_service.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/data/models/weight_record.dart';
import 'package:glow_app/data/repositories/weight_repository.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/core/services/widget_bridge.dart';
import 'package:glow_app/core/utils/date_utils.dart';

/// 体重仓库 Provider
final weightRepositoryProvider = Provider<WeightRepository>((ref) {
  return WeightRepository();
});

/// 健康平台同步服务 Provider
final healthSyncServiceProvider = Provider<HealthSyncService>((ref) {
  return HealthSyncService();
});

/// 减重目标 Provider（设置变更后需 invalidate 刷新）
final weightGoalProvider = FutureProvider<WeightGoal?>((ref) async {
  await PreferencesService.instance.init();
  return PreferencesService.instance.getWeightGoal();
});

/// 所有体重记录 Provider
final allWeightRecordsProvider = FutureProvider<List<WeightRecord>>((ref) async {
  final repository = ref.watch(weightRepositoryProvider);
  return repository.getAllRecords();
});

/// 今日体重记录 Provider
final todayWeightProvider = FutureProvider<WeightRecord?>((ref) async {
  final repository = ref.watch(weightRepositoryProvider);
  return repository.getTodayRecord();
});

/// 最新体重记录 Provider
///
/// 从 allWeightRecordsProvider 派生，而不是自己再查一次库。
/// 首页同时用了 latest / previous / all 三个 provider，
/// 原来它们各发一条 SQL，冷启动时同一张表被查了三遍。
/// 现在只有 all 真正查库，另外两个是纯计算。
final latestWeightProvider = FutureProvider<WeightRecord?>((ref) async {
  final records = await ref.watch(allWeightRecordsProvider.future);
  return records.isEmpty ? null : records.first;
});

/// 上一次体重记录 Provider（获取最近两条记录）
final previousWeightProvider = FutureProvider<WeightRecord?>((ref) async {
  final records = await ref.watch(allWeightRecordsProvider.future);
  if (records.length < 2) return null;
  return records[1]; // 第二条即为上一次记录
});

/// 体重统计 Provider
final weightStatisticsProvider = FutureProvider<Map<String, double?>>((ref) async {
  final repository = ref.watch(weightRepositoryProvider);
  return repository.getStatistics();
});

/// 指定日期体重记录 Provider
final weightByDateProvider = FutureProvider.family<WeightRecord?, String>((ref, date) async {
  final repository = ref.watch(weightRepositoryProvider);
  return repository.getRecordByDate(date);
});

/// 体重记录状态通知器
class WeightNotifier extends StateNotifier<AsyncValue<List<WeightRecord>>> {
  final WeightRepository _repository;
  final Ref _ref;

  /// 同步进行中标记：页面切前台、日期变化、用户手动触发都可能撞在一起，
  /// 没有这个锁就会并发读 Health Connect 并重复写库。
  bool _syncingFromHealth = false;

  /// Notifier 是否已销毁。
  ///
  /// 需要的场景：同步是长任务（读 Health Connect 可能要几秒），
  /// 期间用户可能退出 App 导致 Notifier dispose。此时再写 state 或
  /// invalidate provider 会抛 StateError。同步结果本身已经落库了，
  /// 直接放弃 UI 更新即可 —— 下次启动会读到正确数据。
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  WeightNotifier(this._repository, _ref)
      : _ref = _ref,
        super(const AsyncValue.loading()) {
    _loadRecords();
  }

  Future<void> _loadRecords({bool silent = false}) async {
    try {
      if (_disposed) return;
      if (!silent && !state.hasValue) {
        state = const AsyncValue.loading();
      }
      final records = await _repository.getAllRecords();
      if (_disposed) return;
      state = AsyncValue.data(records);
    } catch (e, st) {
      if (_disposed) return;
      state = AsyncValue.error(e, st);
    }
  }

  /// 刷新数据
  Future<void> refresh() async {
    if (_disposed) return;
    await _loadRecords(silent: true);
    if (_disposed) return;
    // 同时刷新相关 provider
    _ref.invalidate(todayWeightProvider);
    _ref.invalidate(latestWeightProvider);
    _ref.invalidate(weightStatisticsProvider);
    _ref.invalidate(previousWeightProvider);
    _ref.invalidate(weightByDateProvider);
    // 首页「近7天习惯」的体重变化 watch 的是 allWeightRecordsProvider。
    // 之前这里漏了它，保存体重后该卡片要重启 App 才更新。
    _ref.invalidate(allWeightRecordsProvider);
    // 刷新数据总览相关 provider
    _ref.invalidate(allDailySummariesProvider);
    _ref.invalidate(todaySummaryProvider);
    _ref.invalidate(summaryByDateProvider);
    // 桌面小组件读的是同一张表，数据变了要叫它重画。
    // 放在这里而不是每个保存方法里：refresh 是所有写入路径的汇合点。
    WidgetBridge.refresh();
  }

  /// 保存体重记录
  Future<void> saveWeight(String date, double weight) async {
    try {
      await _repository.saveRecord(date, weight);
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 恢复今日体重到指定历史快照（用于首页内联记录撤销，保留原 source 与时间戳）
  Future<void> restoreToday(WeightRecord? previous) async {
    await restoreDate(AppDateUtils.today, previous);
  }

  /// 把 [date] 的体重记录恢复到写入前的快照（null = 那天原本没有记录）。
  ///
  /// 日期是 UNIQUE 的：先删掉该日现有行再按快照原样写回，避免覆盖已有行时
  /// 撞唯一约束，也让「撤销首次记录」等价于删除。
  Future<void> restoreDate(String date, WeightRecord? previous) async {
    final current = await _repository.getRecordByDate(date);
    if (current != null) {
      await _repository.deleteRecord(current.id);
    }
    if (previous != null) {
      await _repository.restoreRecord(previous);
    }
    await refresh();
  }

  /// 恢复被删除的体重记录（含解除同步忽略标记，用于历史列表删除撤销）
  Future<void> restoreRecord(WeightRecord record) async {
    await _repository.restoreRecord(record);
    if (record.isSynced) {
      await PreferencesService.instance.init();
      final ignored = PreferencesService.instance.getHealthSyncIgnoredDates();
      if (ignored.contains(record.date)) {
        final next = ignored.where((d) => d != record.date).toList();
        await PreferencesService.instance.setRaw(
          PreferencesService.keyHealthSyncIgnoredDates,
          next.join(','),
        );
      }
    }
    await refresh();
  }

  /// 删除体重记录
  ///
  /// 删的是同步记录时要记住这一天，否则下次同步会把它导回来 ——
  /// 用户刚删的记录自己长回来，看起来就是删除坏了。
  Future<void> deleteWeight(String id) async {
    try {
      // 直接按 id 查询单条记录，避免拉全表
      final target = await _repository.getRecordById(id);

      await _repository.deleteRecord(id);
      if (target != null && target.isSynced) {
        await PreferencesService.instance
            .addHealthSyncIgnoredDate(target.date);
      }
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 从系统健康平台同步体重（只读）。
  ///
  /// 返回给设置页用来展示「导入了 N 条」；失败/未授权一律静默。
  /// 同步是后台行为 —— 用户没在看的时候它也在跑（切前台、跨零点），
  /// 任何可见的失败弹窗都会变成骚扰。
  Future<HealthSyncResult?> syncFromHealth() async {
    // 必须先 init：PreferencesService 是内存缓存 + 懒加载。
    // 冷启动时它在首帧之后才由 _initializeAfterFirstFrame() 预热，
    // 而同步挂在首帧回调上 —— 不在这里显式 init 的话，
    // 缓存是空的，getHealthSyncEnabled() 永远返回 false，
    // 表现就是「冷启动从不同步，切后台回来才同步」。
    await PreferencesService.instance.init();
    if (_syncingFromHealth) return null;
    if (!PreferencesService.instance.getHealthSyncEnabled()) return null;

    _syncingFromHealth = true;
    try {
      final service = _ref.read(healthSyncServiceProvider);
      final result = await service.syncRecent();
      // 只要真的读成功了就记时间，哪怕这次一条都没导入。
      // 只在 importedAnything 时记会导致「健康平台里没数据」的用户
      // 永远看到「尚未同步过」，完全无法判断同步是否在正常工作。
      if (result.availability == HealthSyncAvailability.ready) {
        if (result.importedAnything) {
          await refresh();
        }
        await PreferencesService.instance.setHealthSyncLastAt(DateTime.now());
      }
      return result;
    } catch (_) {
      return null;
    } finally {
      _syncingFromHealth = false;
    }
  }

  /// 用户主动开启同步时调用：先要授权，再同步一次。
  ///
  /// 和 [syncFromHealth] 分开，是因为只有这条路径允许弹授权框 ——
  /// 后台自动同步时弹授权是骚扰，而且系统也不允许重复弹。
  Future<HealthSyncResult?> enableAndSyncFromHealth() async {
    final service = _ref.read(healthSyncServiceProvider);
    final preCheck = await service.checkAvailability();
    if (preCheck != HealthSyncAvailability.notAuthorized &&
        preCheck != HealthSyncAvailability.ready) {
      return HealthSyncResult(
        importedCount: 0,
        sampleCount: 0,
        availability: preCheck,
      );
    }
    final granted = await service.requestReadAccess();
    if (!granted) {
      return const HealthSyncResult(
        importedCount: 0,
        sampleCount: 0,
        availability: HealthSyncAvailability.notAuthorized,
      );
    }
    await PreferencesService.instance.setHealthSyncEnabled(true);
    // 不走 syncFromHealth：那条路径带并发锁，而这时若恰好有一次
    // 回前台触发的同步在跑，它会直接返回 null，用户看到「已是最新」，
    // 实际上一条都没导进来。这里直接执行并自己持有锁。
    if (_syncingFromHealth) return null;
    _syncingFromHealth = true;
    try {
      final result = await service.syncRecent();
      if (result.availability == HealthSyncAvailability.ready) {
        if (result.importedAnything) {
          await refresh();
        }
        await PreferencesService.instance.setHealthSyncLastAt(DateTime.now());
      }
      return result;
    } catch (_) {
      return null;
    } finally {
      _syncingFromHealth = false;
    }
  }
}

/// 体重记录状态 Provider
final weightNotifierProvider = StateNotifierProvider<WeightNotifier, AsyncValue<List<WeightRecord>>>((ref) {
  final repository = ref.watch(weightRepositoryProvider);
  return WeightNotifier(repository, ref);
});
