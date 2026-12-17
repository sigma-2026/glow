import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/features/garden/models/garden_state.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';

/// 一次生长结算的结果。
///
/// 把「算出来」和「写回去」分开：纯函数便于测试，
/// 写库的副作用留给 provider。
class GrowthResult {
  /// 结算后的植物（高水位已更新）
  final PlantedPlant plant;

  /// 这一轮是否刚好在今天长成
  final bool justMatured;

  /// 因为长成而新收进标本册的那一枚（未长成为 null）
  final PlantSpecimen? newSpecimen;

  const GrowthResult({
    required this.plant,
    this.justMatured = false,
    this.newSpecimen,
  });
}

/// 计算本轮已经长到第几天。
///
/// 规则（来自 `docs/plant-garden-spec.md`，改动前务必读）：
/// - 只数 `roundStart`（含）到 `today`（含）之间、**有任意模块记录**的日期
/// - 同一天记 5 次也只算 1 天
/// - 未来日期不计入
/// - 结果与存下来的高水位取 **max**：用户删记录不该让植物缩回去
///   （「永不枯萎、永不倒退」是硬约束）
///
/// 为什么按「有任意记录」而不是「五项全达标」：
/// 五项全达标多数人做不到，植物会长期停在幼苗，反而挫败。
/// 这也与首页已有的 streak 口径一致（都不区分记录来源）。
int computeGrownDays({
  required List<DailySummary> summaries,
  required String roundStart,
  required String today,
  int highWater = 0,
}) {
  if (roundStart.isEmpty) return highWater;

  final recorded = <String>{};
  for (final s in summaries) {
    if (!s.hasAnyRecord) continue;
    final d = s.date;
    if (d.isEmpty) continue;
    // 字符串比较对 yyyy-MM-dd 有效，没有时区歧义
    if (d.compareTo(roundStart) < 0) continue;
    if (d.compareTo(today) > 0) continue;
    recorded.add(d);
  }

  final counted = recorded.length;
  final next = counted > highWater ? counted : highWater;
  return next > kPlantRoundTarget ? kPlantRoundTarget : next;
}

/// 结算生长，并在刚好长成时产出标本。
///
/// 幂等：同一天重复调用不会重复生成标本（高水位已到 30 就不再产出）。
GrowthResult settleGrowth({
  required GardenState state,
  required List<DailySummary> summaries,
  required String today,
}) {
  final plant = state.planted;
  if (plant == null) {
    return const GrowthResult(plant: _noPlant);
  }

  final grown = computeGrownDays(
    summaries: summaries,
    roundStart: plant.roundStart,
    today: today,
    highWater: plant.highWater,
  );

  final updated = plant.copyWith(highWater: grown);

  // 长成只在「跨过门槛的那一次结算」产出标本
  final crossedNow =
      plant.highWater < kPlantRoundTarget && grown >= kPlantRoundTarget;
  if (!crossedNow) {
    return GrowthResult(plant: updated);
  }

  // 标本区间：从种下到长成那天。
  // 用 lastRecordedDate 而不是 today，因为长成可能是补录旧日期触发的，
  // 写成 today 会让区间看起来比实际长。
  final end = _lastRecordedDateInRound(summaries, plant.roundStart, today) ??
      today;
  final settledPlant = updated.copyWith(maturedEndDate: end);

  return GrowthResult(
    plant: settledPlant,
    justMatured: true,
    newSpecimen: PlantSpecimen(
      species: plant.species,
      start: plant.roundStart,
      end: end,
      days: grown,
    ),
  );
}

/// 兜底用的「没有植物」占位，调用方在 plant == null 时不会读它的字段。
const PlantedPlant _noPlant = PlantedPlant(
  species: PlantSpecies.basil,
  roundStart: '',
);

String? _lastRecordedDateInRound(
  List<DailySummary> summaries,
  String roundStart,
  String today,
) {
  String? latest;
  for (final s in summaries) {
    if (!s.hasAnyRecord) continue;
    final d = s.date;
    if (d.isEmpty) continue;
    if (d.compareTo(roundStart) < 0) continue;
    if (d.compareTo(today) > 0) continue;
    if (latest == null || d.compareTo(latest) > 0) latest = d;
  }
  return latest;
}

/// 本轮最常记录的是哪个模块；没有记录时返回 null。
///
/// 只用于面板上的一句话，不影响生长，所以按「条目数」粗算即可。
String? dominantModuleLabel(
  List<DailySummary> summaries,
  String roundStart,
  String today,
) {
  var weight = 0, meal = 0, exercise = 0, sleep = 0, water = 0;
  for (final s in summaries) {
    final d = s.date;
    if (d.isEmpty) continue;
    if (d.compareTo(roundStart) < 0) continue;
    if (d.compareTo(today) > 0) continue;
    if (s.hasWeight) weight++;
    if (s.hasMeals) meal += s.meals.length;
    if (s.hasExercises) exercise += s.exercises.length;
    if (s.hasSleep) sleep++;
    if (s.hasWater) water++;
  }

  final counts = <String, int>{
    'weight': weight,
    'meal': meal,
    'exercise': exercise,
    'sleep': sleep,
    'water': water,
  };
  final best = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
  return best.value == 0 ? null : best.key;
}

/// 今天是否已经在本轮记过（用于面板上「今天还没记」这类轻提示）。
bool hasRecordedToday(List<DailySummary> summaries) {
  final today = AppDateUtils.today;
  for (final s in summaries) {
    if (s.date == today && s.hasAnyRecord) return true;
  }
  return false;
}
