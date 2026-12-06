import 'package:glow_app/data/models/weight_record.dart';
import 'package:glow_app/data/models/sleep_record.dart';
import 'package:glow_app/data/models/water_record.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/data/models/exercise_record.dart';

/// 每日数据汇总模型
/// 用于数据总览表格展示
class DailySummary {
  final String date;
  final WeightRecord? weight;
  final SleepRecord? sleep;
  final WaterRecord? water;
  final List<MealRecord> meals;
  final List<ExerciseRecord> exercises;

  DailySummary({
    required this.date,
    this.weight,
    this.sleep,
    this.water,
    this.meals = const [],
    this.exercises = const [],
  });

  /// 是否有体重记录
  bool get hasWeight => weight != null;

  /// 是否有睡眠记录
  bool get hasSleep => sleep != null;

  /// 是否有饮水记录
  bool get hasWater => water != null;

  /// 是否有饮食记录
  bool get hasMeals => meals.isNotEmpty;

  /// 是否有运动记录
  bool get hasExercises => exercises.isNotEmpty;

  /// 是否有任何记录
  bool get hasAnyRecord =>
      hasWeight || hasSleep || hasWater || hasMeals || hasExercises;

  /// 睡眠是否达标
  bool? get isSleepAchieved => sleep?.isEarlySleep;

  /// 饮水是否达标
  bool? get isWaterAchieved => water?.isEnoughWater;

  /// 获取所有图片路径（过滤空路径）
  List<String> get allImagePaths {
    final paths = <String>[];
    for (final meal in meals) {
      if (meal.imagePath.isNotEmpty) {
        paths.add(meal.imagePath);
      }
    }
    for (final exercise in exercises) {
      if (exercise.imagePath.isNotEmpty) {
        paths.add(exercise.imagePath);
      }
    }
    return paths;
  }

  @override
  String toString() {
    return 'DailySummary(date: $date, weight: ${weight?.weight}, sleep: ${sleep?.isEarlySleep}, water: ${water?.isEnoughWater}, meals: ${meals.length}, exercises: ${exercises.length})';
  }
}
