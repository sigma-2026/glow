import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/data/repositories/meal_repository.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/features/fasting/logic/fasting_calculator.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/core/services/widget_bridge.dart';

/// 饮食仓库 Provider
final mealRepositoryProvider = Provider<MealRepository>((ref) {
  return MealRepository();
});

/// 所有饮食记录 Provider
final allMealRecordsProvider = FutureProvider<List<MealRecord>>((ref) async {
  final repository = ref.watch(mealRepositoryProvider);
  return repository.getAllRecords();
});

/// 今日饮食记录 Provider
final todayMealRecordsProvider = FutureProvider<List<MealRecord>>((ref) async {
  final repository = ref.watch(mealRepositoryProvider);
  return repository.getTodayRecords();
});

/// 指定日期饮食记录 Provider
final mealsByDateProvider = FutureProvider.family<List<MealRecord>, String>((ref, date) async {
  final repository = ref.watch(mealRepositoryProvider);
  return repository.getRecordsByDate(date);
});

/// 饮食记录状态通知器
class MealNotifier extends StateNotifier<AsyncValue<List<MealRecord>>> {
  final MealRepository _repository;
  final Ref _ref;
  final Map<String, Future<MealRecord>> _pendingSaves = {};

  MealNotifier(this._repository, this._ref) : super(const AsyncValue.loading()) {
    _loadTodayRecords();
  }

  Future<void> _loadTodayRecords({bool silent = false}) async {
    try {
      if (!silent && !state.hasValue) {
        state = const AsyncValue.loading();
      }
      final records = await _repository.getTodayRecords();
      state = AsyncValue.data(records);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// 刷新数据
  Future<void> refresh() async {
    await _loadTodayRecords(silent: true);
    _ref.invalidate(allMealRecordsProvider);
    _ref.invalidate(todayMealRecordsProvider);
    // 清除所有日期的缓存，确保 mealsByDateProvider 也能刷新
    _ref.invalidate(mealsByDateProvider);
    // 图表页「零食控制 / 饮料控制」用的 30 天统计。
    // 漏掉它们时，记完一条零食再回图表页，百分比还是旧值
    // （睡眠/饮水都刷新了自己的统计，只有这两个被落下）。
    _ref.invalidate(snackLast30DaysStatsProvider);
    _ref.invalidate(beverageLast30DaysStatsProvider);
    // 刷新数据总览相关 provider
    _ref.invalidate(allDailySummariesProvider);
    _ref.invalidate(todaySummaryProvider);
    _ref.invalidate(summaryByDateProvider);
    // 桌面小组件读的是同一张表，数据变了要叫它重画。
    // 放在这里而不是每个保存方法里：refresh 是所有写入路径的汇合点。
    WidgetBridge.refresh();
  }

  Future<String> _resolveId(String id) async {
    final pending = _pendingSaves[id];
    if (pending == null) return id;
    final persisted = await pending;
    return persisted.id;
  }

  /// 记录今日饮食时，若正处于轻断食窗口内则自动结束本轮断食（饮料除外，黑咖啡/茶/水不打断轻断食）
  Future<FastingConfig?> _autoEndFastIfActive(
    String actualDate,
    MealType mealType,
  ) async {
    if (mealType == MealType.beverage) return null;
    if (actualDate != AppDateUtils.today) return null;
    final current = _ref.read(fastingNotifierProvider);
    if (!current.enabled) return null;
    final snap = computeFastingSnapshot(current, DateTime.now());
    if (snap.phase != FastingPhase.fasting) return null;
    await _ref.read(fastingNotifierProvider.notifier).endFastNow();
    return current;
  }

  Future<MealRecord> _saveOptimistic({
    required String actualDate,
    required MealType mealType,
    required String previewPath,
    required String? note,
    required Future<MealRecord> Function() persist,
  }) async {
    final previous = state;
    final isToday = actualDate == AppDateUtils.today;
    String? pendingId;
    Completer<MealRecord>? completer;

    if (isToday) {
      final now = DateTime.now();
      pendingId = 'pending_${now.microsecondsSinceEpoch}';
      completer = Completer<MealRecord>();
      unawaited(completer.future.then<void>((_) {}, onError: (_) {}));
      _pendingSaves[pendingId] = completer.future;

      final pending = MealRecord(
        id: pendingId,
        date: actualDate,
        mealType: mealType,
        imagePath: previewPath,
        note: note,
        createdAt: now,
        updatedAt: now,
      );
      state = AsyncValue.data([pending, ...?(previous.valueOrNull)]);
    }

    FastingConfig? prevFasting;
    try {
      prevFasting = await _autoEndFastIfActive(actualDate, mealType);
      final record = await persist();
      completer?.complete(record);
      await refresh();
      return record;
    } catch (e, st) {
      completer?.completeError(e, st);
      if (isToday) {
        state = previous;
      }
      if (prevFasting != null) {
        await _ref.read(fastingNotifierProvider.notifier).restoreConfig(prevFasting);
      }
      rethrow;
    } finally {
      if (pendingId != null) {
        _pendingSaves.remove(pendingId);
      }
    }
  }

  /// 通过相机拍照添加饮食记录（乐观更新：先立刻上屏，再后台压缩落盘）
  Future<MealRecord> addMealFromCamera(
    File imageFile, {
    MealType? mealType,
    String? note,
    String? date,
  }) {
    final actualMealType = mealType ?? MealUtils.getCurrentMealType();
    final actualDate = date ?? AppDateUtils.today;
    return _saveOptimistic(
      actualDate: actualDate,
      mealType: actualMealType,
      previewPath: imageFile.path,
      note: note,
      persist: () async {
        final imagePath = await FileService.instance.saveImage(
          imageFile,
          prefix: 'meal_${actualMealType.name}',
        );
        return _repository.addRecord(
          date: actualDate,
          mealType: actualMealType,
          imagePath: imagePath,
          note: note,
        );
      },
    );
  }

  /// 纯文字记录一餐（不拍照）。
  Future<MealRecord> addMealByText({
    required MealType mealType,
    required String note,
    String? date,
  }) {
    final actualDate = date ?? AppDateUtils.today;
    return _saveOptimistic(
      actualDate: actualDate,
      mealType: mealType,
      previewPath: '',
      note: note,
      persist: () => _repository.addRecord(
        date: actualDate,
        mealType: mealType,
        imagePath: '',
        note: note,
      ),
    );
  }

  /// 从相册选择添加饮食记录（乐观更新）
  Future<MealRecord> addMealFromGallery(
    File imageFile, {
    MealType? mealType,
    String? note,
    String? date,
  }) {
    final actualMealType = mealType ?? MealUtils.getCurrentMealType();
    final actualDate = date ?? AppDateUtils.today;
    return _saveOptimistic(
      actualDate: actualDate,
      mealType: actualMealType,
      previewPath: imageFile.path,
      note: note,
      persist: () async {
        final imagePath = await FileService.instance.saveImage(
          imageFile,
          prefix: 'meal_${actualMealType.name}',
        );
        return _repository.addRecord(
          date: actualDate,
          mealType: actualMealType,
          imagePath: imagePath,
          note: note,
        );
      },
    );
  }

  /// 更新饮食记录（修改餐别）
  Future<void> updateMealType(String recordId, MealType newMealType) async {
    final realId = await _resolveId(recordId);
    await _repository.updateMealTypeById(realId, newMealType);
    await refresh();
  }

  /// 删除饮食记录
  Future<void> deleteMeal(String id) async {
    final realId = await _resolveId(id);
    await _repository.deleteRecord(realId);
    await refresh();
  }

  /// 可撤销删除：先删数据库行、保留照片文件，返回快照给撤销用。
  ///
  /// 撤销请调用 [restoreMealDeleted]；用户没撤销（SnackBar 关闭）时调用
  /// [finalizeMealDeleted] 清理照片文件。记录已不存在时返回 null。
  Future<MealRecord?> deleteMealUndoable(String id) async {
    final realId = await _resolveId(id);
    final snapshot = await _repository.getRecordById(realId);
    if (snapshot == null) return null;
    await _repository.deleteRecordKeepingImage(realId);
    await refresh();
    return snapshot;
  }

  /// 撤销 [deleteMealUndoable]：把快照原样写回（id、时间戳不变）。
  Future<void> restoreMealDeleted(MealRecord snapshot) async {
    await _repository.restoreRecord(snapshot);
    await refresh();
  }

  /// 撤销窗口结束：清理已删除记录的照片文件（若已恢复则自动跳过）。
  Future<void> finalizeMealDeleted(MealRecord snapshot) async {
    await _repository.deleteImageIfOrphaned(snapshot.id, snapshot.imagePath);
  }

  /// 更新饮食记录的健康标签
  Future<void> updateHealthTag(String recordId, HealthTag? tag) async {
    final realId = await _resolveId(recordId);
    await _repository.updateHealthTag(realId, tag);
    await refresh();
  }

  /// 更新饮食记录备注
  Future<void> updateMealNote(String recordId, String? note) async {
    final realId = await _resolveId(recordId);
    await _repository.updateNote(realId, note);
    await refresh();
  }
}

/// 今日饮食状态 Provider
final mealNotifierProvider = StateNotifierProvider<MealNotifier, AsyncValue<List<MealRecord>>>((ref) {
  final repository = ref.watch(mealRepositoryProvider);
  return MealNotifier(repository, ref);
});

/// 过去 30 天零食统计 Provider
final snackLast30DaysStatsProvider = FutureProvider<Map<String, int>>((ref) async {
  final repository = ref.watch(mealRepositoryProvider);
  return repository.getLast30DaysStatsByType(MealType.snack);
});

/// 过去 30 天饮料统计 Provider
final beverageLast30DaysStatsProvider = FutureProvider<Map<String, int>>((ref) async {
  final repository = ref.watch(mealRepositoryProvider);
  return repository.getLast30DaysStatsByType(MealType.beverage);
});
