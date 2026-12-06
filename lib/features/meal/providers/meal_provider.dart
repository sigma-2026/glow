import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/data/repositories/meal_repository.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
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

  MealNotifier(this._repository, this._ref) : super(const AsyncValue.loading()) {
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

  /// 通过相机拍照添加饮食记录
  Future<void> addMealFromCamera(
    File imageFile, {
    MealType? mealType,
    String? note,
    String? date,
  }) async {
    try {
      // 自动判断餐别
      final actualMealType = mealType ?? MealUtils.getCurrentMealType();
      final actualDate = date ?? AppDateUtils.today;
      
      // 直接保存图片（不添加水印）
      final imagePath = await FileService.instance.saveImage(
        imageFile,
        prefix: 'meal_${actualMealType.name}',
      );
      
      // 保存记录
      await _repository.addRecord(
        date: actualDate,
        mealType: actualMealType,
        imagePath: imagePath,
        note: note,
      );
      
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 纯文字记录一餐（不拍照）。
  ///
  /// 拍照记录要走系统相机/相册，实测 4 秒以上，
  /// 是「2 秒内完成记录」的最大障碍之一；
  /// 文字快记让「今天吃了什么」可以一步记完。
  Future<void> addMealByText({
    required MealType mealType,
    required String note,
    String? date,
  }) async {
    final actualDate = date ?? AppDateUtils.today;
    await _repository.addRecord(
      date: actualDate,
      mealType: mealType,
      imagePath: '',
      note: note,
    );
    await refresh();
  }

  /// 从相册选择添加饮食记录
  Future<void> addMealFromGallery(
    File imageFile, {
    MealType? mealType,
    String? note,
    String? date,
  }) async {
    try {
      final actualMealType = mealType ?? MealUtils.getCurrentMealType();
      final actualDate = date ?? AppDateUtils.today;
      
      // 直接保存图片（不添加水印）
      final imagePath = await FileService.instance.saveImage(
        imageFile,
        prefix: 'meal_${actualMealType.name}',
      );
      
      await _repository.addRecord(
        date: actualDate,
        mealType: actualMealType,
        imagePath: imagePath,
        note: note,
      );
      
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 更新饮食记录（修改餐别）
  Future<void> updateMealType(String recordId, MealType newMealType) async {
    try {
      // 直接通过仓库按 id 更新，避免依赖仅含今日数据的内存状态
      await _repository.updateMealTypeById(recordId, newMealType);
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 删除饮食记录
  Future<void> deleteMeal(String id) async {
    try {
      await _repository.deleteRecord(id);
      await refresh();
    } catch (e) {
      rethrow;
    }
  }

  /// 更新饮食记录的健康标签
  Future<void> updateHealthTag(String recordId, HealthTag? tag) async {
    try {
      await _repository.updateHealthTag(recordId, tag);
      await refresh();
    } catch (e) {
      rethrow;
    }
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
