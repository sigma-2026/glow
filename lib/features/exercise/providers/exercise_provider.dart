import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/data/models/exercise_record.dart';
import 'package:glow_app/data/repositories/exercise_repository.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/core/services/widget_bridge.dart';

/// 运动仓库 Provider
final exerciseRepositoryProvider = Provider<ExerciseRepository>((ref) {
  return ExerciseRepository();
});

/// 所有运动记录 Provider
final allExerciseRecordsProvider = FutureProvider<List<ExerciseRecord>>((ref) async {
  final repository = ref.watch(exerciseRepositoryProvider);
  return repository.getAllRecords();
});

/// 今日运动记录 Provider
final todayExerciseRecordsProvider = FutureProvider<List<ExerciseRecord>>((ref) async {
  final repository = ref.watch(exerciseRepositoryProvider);
  return repository.getTodayRecords();
});

/// 指定日期运动记录 Provider
final exercisesByDateProvider = FutureProvider.family<List<ExerciseRecord>, String>((ref, date) async {
  final repository = ref.watch(exerciseRepositoryProvider);
  return repository.getRecordsByDate(date);
});

/// 运动记录状态通知器
class ExerciseNotifier extends StateNotifier<AsyncValue<List<ExerciseRecord>>> {
  final ExerciseRepository _repository;
  final Ref _ref;
  final Map<String, Future<ExerciseRecord>> _pendingSaves = {};

  ExerciseNotifier(this._repository, this._ref) : super(const AsyncValue.loading()) {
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
    _ref.invalidate(allExerciseRecordsProvider);
    _ref.invalidate(todayExerciseRecordsProvider);
    // 清除所有日期的缓存，确保 exercisesByDateProvider 也能刷新
    _ref.invalidate(exercisesByDateProvider);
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

  Future<ExerciseRecord> _saveOptimistic({
    required String actualDate,
    required String previewPath,
    required String? note,
    required Future<ExerciseRecord> Function() persist,
  }) async {
    final previous = state;
    final isToday = actualDate == AppDateUtils.today;
    String? pendingId;
    Completer<ExerciseRecord>? completer;

    if (isToday) {
      final now = DateTime.now();
      pendingId = 'pending_${now.microsecondsSinceEpoch}';
      completer = Completer<ExerciseRecord>();
      unawaited(completer.future.then<void>((_) {}, onError: (_) {}));
      _pendingSaves[pendingId] = completer.future;

      final pending = ExerciseRecord(
        id: pendingId,
        date: actualDate,
        imagePath: previewPath,
        note: note,
        createdAt: now,
        updatedAt: now,
      );
      state = AsyncValue.data([pending, ...?(previous.valueOrNull)]);
    }

    try {
      final record = await persist();
      completer?.complete(record);
      await refresh();
      return record;
    } catch (e, st) {
      completer?.completeError(e, st);
      if (isToday) {
        state = previous;
      }
      rethrow;
    } finally {
      if (pendingId != null) {
        _pendingSaves.remove(pendingId);
      }
    }
  }

  /// 通过相机拍照添加运动记录（乐观更新）
  Future<ExerciseRecord> addExerciseFromCamera(
    File imageFile, {
    String? note,
    String? date,
  }) {
    final actualDate = date ?? AppDateUtils.today;
    return _saveOptimistic(
      actualDate: actualDate,
      previewPath: imageFile.path,
      note: note,
      persist: () async {
        final imagePath = await FileService.instance.saveImage(
          imageFile,
          prefix: 'exercise',
        );
        return _repository.addRecord(
          date: actualDate,
          imagePath: imagePath,
          note: note,
        );
      },
    );
  }

  /// 从相册选择添加运动记录（乐观更新）
  Future<ExerciseRecord> addExerciseFromGallery(
    File imageFile, {
    String? note,
    String? date,
  }) {
    final actualDate = date ?? AppDateUtils.today;
    return _saveOptimistic(
      actualDate: actualDate,
      previewPath: imageFile.path,
      note: note,
      persist: () async {
        final imagePath = await FileService.instance.saveImage(
          imageFile,
          prefix: 'exercise',
        );
        return _repository.addRecord(
          date: actualDate,
          imagePath: imagePath,
          note: note,
        );
      },
    );
  }

  /// 同一笔无图打卡的去重窗口：连点/双击产生的第二条直接并回第一条。
  static const Duration _checkInDedupeWindow = Duration(seconds: 60);

  /// 一键无图运动打卡（乐观更新）。
  ///
  /// 同一天 60 秒内重复调用会返回已创建的那条（含仍在写盘的乐观记录），
  /// 而不是再插一条一模一样的空记录。
  Future<ExerciseRecord> addExerciseCheckIn({
    String? note,
    String? date,
  }) async {
    final actualDate = date ?? AppDateUtils.today;
    final existing = _recentCheckInFor(actualDate);
    if (existing != null) {
      final pending = _pendingSaves[existing.id];
      if (pending != null) {
        try {
          return await pending;
        } catch (_) {
          // 上一次写盘失败：让本次调用照常新建，把真实错误暴露出来。
        }
      } else {
        return existing;
      }
    }
    return _saveOptimistic(
      actualDate: actualDate,
      previewPath: '',
      note: note,
      persist: () => _repository.addRecord(
        date: actualDate,
        imagePath: '',
        note: note,
      ),
    );
  }

  ExerciseRecord? _recentCheckInFor(String date) {
    final records = state.valueOrNull;
    if (records == null || records.isEmpty) return null;
    final now = DateTime.now();
    for (final r in records) {
      if (r.date != date || r.imagePath.isNotEmpty) continue;
      if (now.difference(r.createdAt).abs() <= _checkInDedupeWindow) {
        // 只合并同一秒级窗口里刚点出来的那条；已持久化的记录时间戳
        // 来自数据库（createdAt 单调递增），更早的记录不会命中。
        return r;
      }
    }
    return null;
  }

  /// 删除运动记录
  Future<void> deleteExercise(String id) async {
    final realId = await _resolveId(id);
    await _repository.deleteRecord(realId);
    await refresh();
  }

  /// 可撤销删除：先删数据库行、保留照片文件，返回快照给撤销用。
  /// 撤销/收尾用法同 [MealNotifier.deleteMealUndoable]。
  Future<ExerciseRecord?> deleteExerciseUndoable(String id) async {
    final realId = await _resolveId(id);
    final snapshot = await _repository.getRecordById(realId);
    if (snapshot == null) return null;
    await _repository.deleteRecordKeepingImage(realId);
    await refresh();
    return snapshot;
  }

  /// 撤销 [deleteExerciseUndoable]：把快照原样写回。
  Future<void> restoreExerciseDeleted(ExerciseRecord snapshot) async {
    await _repository.restoreRecord(snapshot);
    await refresh();
  }

  /// 撤销窗口结束：清理已删除记录的照片文件（若已恢复则自动跳过）。
  Future<void> finalizeExerciseDeleted(ExerciseRecord snapshot) async {
    await _repository.deleteImageIfOrphaned(snapshot.id, snapshot.imagePath);
  }

  /// 更新运动记录备注
  Future<void> updateExerciseNote(String recordId, String? note) async {
    final realId = await _resolveId(recordId);
    await _repository.updateNote(realId, note);
    await refresh();
  }
}

/// 今日运动状态 Provider
final exerciseNotifierProvider = StateNotifierProvider<ExerciseNotifier, AsyncValue<List<ExerciseRecord>>>((ref) {
  final repository = ref.watch(exerciseRepositoryProvider);
  return ExerciseNotifier(repository, ref);
});
