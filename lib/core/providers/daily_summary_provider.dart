import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/data/repositories/daily_summary_repository.dart';

/// 每日汇总仓库 Provider（跨模块共享基础设施）
final dailySummaryRepositoryProvider = Provider<DailySummaryRepository>((ref) {
  return DailySummaryRepository();
});

/// 所有每日汇总 Provider
final allDailySummariesProvider =
    FutureProvider<List<DailySummary>>((ref) async {
  final repository = ref.watch(dailySummaryRepositoryProvider);
  return repository.getAllSummaries();
});

/// 今日汇总 Provider
final todaySummaryProvider = FutureProvider<DailySummary>((ref) async {
  final repository = ref.watch(dailySummaryRepositoryProvider);
  return repository.getTodaySummary();
});

/// 最近 30 天汇总 Provider
final recentSummariesProvider =
    FutureProvider<List<DailySummary>>((ref) async {
  final repository = ref.watch(dailySummaryRepositoryProvider);
  return repository.getRecentSummaries(30);
});

/// 指定日期汇总 Provider
final summaryByDateProvider =
    FutureProvider.family<DailySummary, String>((ref, date) async {
  final repository = ref.watch(dailySummaryRepositoryProvider);
  return repository.getSummaryByDate(date);
});
