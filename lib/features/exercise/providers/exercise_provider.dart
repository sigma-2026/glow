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

  ExerciseNotifier(this._repository, this._ref) : super(const AsyncValue.loading()) {
    _loadTodayRecords();
  }

  Future<void> _loadTodayRecords() async {
    try {
      state = const AsyncValue.loading();
      final records = await _repository.getTodayRecords();
      state = AsyncValue.data(records);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// 刷新数据
  Future<void> refresh() async {
    await _loadTodayRecords();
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

  /// 通过相机拍照添加运动记录
  Future<void> addExerciseFromCamera(
    File imageFile, {
    String? note,
    String? date,
  }) async {
    try {
      final actualDate = date ?? AppDateUtils.today;
      
      // 直接保存图片（不添加水印）
      final imagePath = await FileService.instance.saveImage(
        imageFile,
        prefix: 'exercise',
      );
      
      await _repository.addRecord(
        date: actualDate,
        imagePath: imagePath,
        note: note,
      );
      
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 从相册选择添加运动记录
  Future<void> addExerciseFromGallery(
    File imageFile, {
    String? note,
    String? date,
  }) async {
    try {
      final actualDate = date ?? AppDateUtils.today;
      
      // 直接保存图片（不添加水印）
      final imagePath = await FileService.instance.saveImage(
        imageFile,
        prefix: 'exercise',
      );
      
      await _repository.addRecord(
        date: actualDate,
        imagePath: imagePath,
        note: note,
      );
      
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 删除运动记录
  Future<void> deleteExercise(String id) async {
    try {
      await _repository.deleteRecord(id);
      await refresh();
    } catch (e) {
      rethrow;
    }
  }
}

/// 今日运动状态 Provider
final exerciseNotifierProvider = StateNotifierProvider<ExerciseNotifier, AsyncValue<List<ExerciseRecord>>>((ref) {
  final repository = ref.watch(exerciseRepositoryProvider);
  return ExerciseNotifier(repository, ref);
});
