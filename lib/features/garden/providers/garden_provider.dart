import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';
import 'package:glow_app/features/garden/logic/plant_growth.dart';
import 'package:glow_app/features/garden/models/garden_state.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';

/// 花园状态（可变）。所有写入都走这里，保证高水位只增不减。
class GardenNotifier extends StateNotifier<GardenState> {
  GardenNotifier() : super(GardenState.empty) {
    _load();
  }

  /// 最近一次结算「刚刚长成」的物种，供 UI 播一次庆祝。
  /// 不持久化：它只服务一次性的情绪反馈，重启后没必要再提。
  ///
  /// 注意与 `archiveMatured` 的区别：那个是手动收进册子，
  /// 这个是系统在结算时自动长成的时刻，专门给首页一次视觉回报。
  PlantSpecies? justMaturedSpecies;

  /// UI 播完庆祝后调用，避免重建时重复播放
  ///
  /// 必须触发一次 state 变化：首页那一行在 build 里 `ref.read` 这个字段，
  /// 只把字段置空不会重建，行会一直显示「刚长成」的那株，
  /// 而花园其实已经归档、窗台空了 —— 直到下一次无关刷新才纠正。
  void clearJustMatured() {
    if (justMaturedSpecies == null) return;
    justMaturedSpecies = null;
    // 复制一份 state：值不变也能让监听者重建，
    // 这是唯一的目的（不是真的改了数据）。
    state = state.copyWith();
  }

  void _load() {
    PreferencesService.instance.init().then((_) {
      if (!mounted) return;
      state = PreferencesService.instance.getGardenState();
    });
  }

  Future<void> _persist(GardenState next) async {
    state = next;
    await PreferencesService.instance.setGardenState(next);
  }

  /// 种下一株。已长成但没收的旧植株不会被悄悄丢掉（见 [archiveMatured]）。
  Future<void> plant(PlantSpecies species) async {
    final today = AppDateUtils.today;
    await _persist(
      state.copyWith(
        planted: PlantedPlant(species: species, roundStart: today),
      ),
    );
  }

  /// 换一株：进度归零，从今天重新开始种。
  ///
  /// 这是**破坏性**操作，调用方必须先让用户确认。
  Future<void> replaceWith(PlantSpecies species) async {
    final today = AppDateUtils.today;
    await _persist(
      state.copyWith(
        planted: PlantedPlant(species: species, roundStart: today),
      ),
    );
  }

  /// 把已长成的植株收进标本册，并清空窗台（等用户选下一株）。
  Future<void> archiveMatured() async {
    final plant = state.planted;
    if (plant == null || !plant.isMature) return;

    final specimen = PlantSpecimen(
      species: plant.species,
      start: plant.roundStart,
      end: AppDateUtils.today,
      days: plant.highWater,
    );

    await _persist(
      GardenState(
        planted: null,
        specimens: [...state.specimens, specimen],
      ),
    );
    justMaturedSpecies = null;
  }

  /// 清空当前植株，回到选择态（用于「换一株」）。
  ///
  /// 刻意**不**归档：没长成的植株收进标本册，就等于给了「换株」
  /// 一条获取路径，标本册会慢慢变成进度条。
  Future<void> clearPlanted() async {
    await _persist(state.copyWith(clearPlanted: true));
  }

  /// 用最新的记录结算生长。
  ///
  /// 由 `gardenProvider` 在数据变化后调用；重复调用是幂等的，
  /// 不会一天长出两天，也不会重复产出标本。
  Future<void> settle(List<DailySummary> summaries) async {
    final plant = state.planted;
    if (plant == null) return;

    final result = settleGrowth(
      state: state,
      summaries: summaries,
      today: AppDateUtils.today,
    );

    // 长成即归档：不要求用户点按钮。
    //
    // 这是「轻记录」的硬要求 —— 如果要靠一次点击才算收进册子，
    // 那就多了一个必须记住的动作，植物反而变成了任务。
    // 归档和清空窗台在同一次写入里完成，进程被杀也不会出现
    // 「高水位 30 但标本没进册」的中间态。
    // 长成判定的入口可能被多次触发（记录变化、导入刷新都会调 settle），
    // 而「刚长成」的庆祝只应播一次：一旦已经归档，
    // 不要用返回 null 的 justMaturedSpecies 盖掉它，UI 会闪一下。
    if (result.justMatured &&
        result.newSpecimen != null &&
        justMaturedSpecies == null) {
      state = GardenState(
        planted: null,
        specimens: [...state.specimens, result.newSpecimen!],
      );
      justMaturedSpecies = plant.species;
      await PreferencesService.instance.setGardenState(state);
      return;
    }

    // 高水位没变就不写库：避免每次进入首页都做一次无意义的磁盘写入
    if (result.plant.highWater != plant.highWater) {
      state = state.copyWith(planted: result.plant);
      await PreferencesService.instance.setGardenState(state);
    }
  }

  /// 清除所有数据时调用
  Future<void> clear() async {
    await PreferencesService.instance.resetGarden();
    state = GardenState.empty;
    justMaturedSpecies = null;
  }
}

final gardenNotifierProvider =
    StateNotifierProvider<GardenNotifier, GardenState>((ref) {
  return GardenNotifier();
});

/// 花园的展示视图：把持久化状态和实时记录合成 UI 需要的形状。
///
/// 从 `allDailySummariesProvider` 派生 —— 首页本来就在用这个 provider，
/// 植物不引入任何新的数据库查询。
class GardenView {
  /// 当前物种；null = 空花盆
  final PlantSpecies? species;
  final int grownDays;
  final int stage;
  final bool isMature;
  final int daysRemaining;
  final double progress;

  /// 本轮最常记录的模块（'meal' / 'weight' / ...），无记录时 null
  final String? dominantModule;

  /// 本轮起始日期（yyyy-MM-dd）；无植物时为 null
  final String? roundStart;
  final bool recordedToday;
  final List<PlantSpecimen> specimens;

  /// 标本册累计记录天数
  final int specimenTotalDays;

  const GardenView({
    this.species,
    this.grownDays = 0,
    this.stage = 0,
    this.isMature = false,
    this.daysRemaining = kPlantRoundTarget,
    this.progress = 0,
    this.dominantModule,
    this.roundStart,
    this.recordedToday = false,
    this.specimens = const [],
    this.specimenTotalDays = 0,
  });

  bool get hasPlant => species != null;

  static const GardenView empty = GardenView();
}

final gardenViewProvider = Provider<GardenView>((ref) {
  final state = ref.watch(gardenNotifierProvider);
  final summaries =
      ref.watch(allDailySummariesProvider).valueOrNull ?? const <DailySummary>[];

  final plant = state.planted;
  final specimenTotalDays =
      state.specimens.fold<int>(0, (sum, s) => sum + s.days);

  if (plant == null) {
    return GardenView(
      specimens: state.specimens,
      specimenTotalDays: specimenTotalDays,
    );
  }

  final today = AppDateUtils.today;
  final grown = computeGrownDays(
    summaries: summaries,
    roundStart: plant.roundStart,
    today: today,
    highWater: plant.highWater,
  );

  return GardenView(
    species: plant.species,
    grownDays: grown,
    stage: PlantSpecies.stageForDays(grown),
    isMature: grown >= kPlantRoundTarget,
    daysRemaining: (kPlantRoundTarget - grown).clamp(0, kPlantRoundTarget),
    progress: (grown / kPlantRoundTarget).clamp(0.0, 1.0).toDouble(),
    dominantModule: dominantModuleLabel(summaries, plant.roundStart, today),
    roundStart: plant.roundStart,
    recordedToday: hasRecordedToday(summaries),
    specimens: state.specimens,
    specimenTotalDays: specimenTotalDays,
  );
});

/// 结算副作用：记录变化时推进高水位、产出标本。
///
/// 放在独立的 provider 里而不是 gardenViewProvider 内部，
/// 是因为 provider 的 body 必须是纯的 —— 写库会引发重建循环。
final gardenSettlementProvider = Provider<void>((ref) {
  final summaries = ref.watch(allDailySummariesProvider).valueOrNull;
  // 必须同时 watch 花园状态：
  // PreferencesService 是异步加载的，冷启动时第一次结算拿到的
  // 是空花园（planted == null），settle 会直接返回。
  // 只 watch 记录的话，状态到齐后结算不会重跑，
  // 高水位就永远停在 0（UI 看着正常，因为它是实时算的）。
  final garden = ref.watch(gardenNotifierProvider);
  if (summaries == null || garden.planted == null) return;

  final notifier = ref.read(gardenNotifierProvider.notifier);
  // 微任务里执行，避免在 build 期间同步改 state
  Future.microtask(() => notifier.settle(summaries));
});
