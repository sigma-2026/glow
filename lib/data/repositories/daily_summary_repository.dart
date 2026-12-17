import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/data/repositories/weight_repository.dart';
import 'package:glow_app/data/repositories/sleep_repository.dart';
import 'package:glow_app/data/repositories/water_repository.dart';
import 'package:glow_app/data/repositories/meal_repository.dart';
import 'package:glow_app/data/repositories/exercise_repository.dart';

/// 每日数据汇总仓库
/// 聚合各类记录数据，用于数据总览展示
class DailySummaryRepository {
  final WeightRepository _weightRepository;
  final SleepRepository _sleepRepository;
  final WaterRepository _waterRepository;
  final MealRepository _mealRepository;
  final ExerciseRepository _exerciseRepository;

  DailySummaryRepository({
    WeightRepository? weightRepository,
    SleepRepository? sleepRepository,
    WaterRepository? waterRepository,
    MealRepository? mealRepository,
    ExerciseRepository? exerciseRepository,
  })  : _weightRepository = weightRepository ?? WeightRepository(),
        _sleepRepository = sleepRepository ?? SleepRepository(),
        _waterRepository = waterRepository ?? WaterRepository(),
        _mealRepository = mealRepository ?? MealRepository(),
        _exerciseRepository = exerciseRepository ?? ExerciseRepository();

  /// 获取指定日期的每日汇总
  Future<DailySummary> getSummaryByDate(String date) async {
    // 并行查询所有数据，减少 I/O 等待时间
    final results = await Future.wait([
      _weightRepository.getRecordByDate(date),
      _sleepRepository.getRecordByDate(date),
      _waterRepository.getRecordByDate(date),
      _mealRepository.getRecordsByDate(date),
      _exerciseRepository.getRecordsByDate(date),
    ]);

    return DailySummary(
      date: date,
      weight: results[0] as dynamic,
      sleep: results[1] as dynamic,
      water: results[2] as dynamic,
      meals: (results[3] as List).cast(),
      exercises: (results[4] as List).cast(),
    );
  }

  /// 获取今天的每日汇总
  Future<DailySummary> getTodaySummary() async {
    return getSummaryByDate(AppDateUtils.today);
  }

  /// 获取日期范围内的每日汇总列表
  Future<List<DailySummary>> getSummariesInRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    final summaries = <DailySummary>[];
    
    // 并行获取范围内所有数据
    final results = await Future.wait([
      _weightRepository.getRecordsInRange(startDate, endDate),
      _sleepRepository.getRecordsInRange(startDate, endDate),
      _waterRepository.getRecordsInRange(startDate, endDate),
      _mealRepository.getRecordsInRange(startDate, endDate),
      _exerciseRepository.getRecordsInRange(startDate, endDate),
    ]);
    
    final weights = results[0] as List;
    final sleeps = results[1] as List;
    final waters = results[2] as List;
    final meals = results[3] as List;
    final exercises = results[4] as List;
    
    // 创建日期到数据的映射
    final weightMap = {for (var w in weights) w.date: w};
    final sleepMap = {for (var s in sleeps) s.date: s};
    final waterMap = {for (var w in waters) w.date: w};
    final mealMap = <String, List<dynamic>>{};
    final exerciseMap = <String, List<dynamic>>{};
    
    for (final meal in meals) {
      mealMap.putIfAbsent(meal.date, () => []).add(meal);
    }
    for (final exercise in exercises) {
      exerciseMap.putIfAbsent(exercise.date, () => []).add(exercise);
    }
    
    // 收集所有有记录的日期
    final allDates = <String>{
      ...weightMap.keys,
      ...sleepMap.keys,
      ...waterMap.keys,
      ...mealMap.keys,
      ...exerciseMap.keys,
    };
    
    // 按日期降序排列
    final sortedDates = allDates.toList()..sort((a, b) => b.compareTo(a));
    
    // 构建每日汇总
    for (final date in sortedDates) {
      summaries.add(DailySummary(
        date: date,
        weight: weightMap[date],
        sleep: sleepMap[date],
        water: waterMap[date],
        meals: (mealMap[date] ?? []).cast(),
        exercises: (exerciseMap[date] ?? []).cast(),
      ));
    }
    
    return summaries;
  }

  /// 获取所有每日汇总（按日期降序，不截断历史）
  Future<List<DailySummary>> getAllSummaries() async {
    final results = await Future.wait([
      _weightRepository.getAllRecords(),
      _sleepRepository.getAllRecords(),
      _waterRepository.getAllRecords(),
      _mealRepository.getAllRecords(),
      _exerciseRepository.getAllRecords(),
    ]);

    final weights = results[0] as List;
    final sleeps = results[1] as List;
    final waters = results[2] as List;
    final meals = results[3] as List;
    final exercises = results[4] as List;

    final weightMap = {for (var w in weights) w.date: w};
    final sleepMap = {for (var s in sleeps) s.date: s};
    final waterMap = {for (var w in waters) w.date: w};
    final mealMap = <String, List<dynamic>>{};
    final exerciseMap = <String, List<dynamic>>{};

    for (final meal in meals) {
      mealMap.putIfAbsent(meal.date, () => []).add(meal);
    }
    for (final exercise in exercises) {
      exerciseMap.putIfAbsent(exercise.date, () => []).add(exercise);
    }

    final allDates = <String>{
      ...weightMap.keys,
      ...sleepMap.keys,
      ...waterMap.keys,
      ...mealMap.keys,
      ...exerciseMap.keys,
    };
    final sortedDates = allDates.toList()..sort((a, b) => b.compareTo(a));

    return [
      for (final date in sortedDates)
        DailySummary(
          date: date,
          weight: weightMap[date],
          sleep: sleepMap[date],
          water: waterMap[date],
          meals: (mealMap[date] ?? []).cast(),
          exercises: (exerciseMap[date] ?? []).cast(),
        ),
    ];
  }

  /// 获取最近 N 天的每日汇总
  Future<List<DailySummary>> getRecentSummaries(int days) async {
    final now = DateTime.now();
    final endDate = DateTime(now.year, now.month, now.day);
    final startDate = DateTime(now.year, now.month, now.day - (days - 1));

    return getSummariesInRange(startDate, endDate);
  }
}
