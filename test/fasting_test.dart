import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/data/repositories/meal_repository.dart';
import 'package:glow_app/features/fasting/logic/fasting_calculator.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';

class _TestMealRepo extends MealRepository {
  final List<MealRecord> items = [];

  @override
  Future<List<MealRecord>> getTodayRecords() async =>
      items.where((e) => e.date == AppDateUtils.today).toList();

  @override
  Future<MealRecord> addRecord({
    required String date,
    required MealType mealType,
    required String imagePath,
    String? note,
  }) async {
    final now = DateTime.now();
    final record = MealRecord(
      id: 'meal-${items.length + 1}',
      date: date,
      mealType: mealType,
      imagePath: imagePath,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    items.insert(0, record);
    return record;
  }

  @override
  Future<void> deleteRecord(String id) async {
    items.removeWhere((e) => e.id == id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FastingConfig 模型与序列化', () {
    test('默认关闭且为 20:00 → 12:00 (16:8)', () {
      const cfg = FastingConfig.defaults;
      expect(cfg.enabled, isFalse);
      expect(cfg.startMinutes, 20 * 60);
      expect(cfg.endMinutes, 12 * 60);
      expect(cfg.crossesMidnight, isTrue);
      expect(cfg.fastingMinutes, 16 * 60);
      expect(cfg.eatingMinutes, 8 * 60);
      expect(cfg.ratioLabel, '16:8');
      expect(cfg.startTimeText, '20:00');
      expect(cfg.endTimeText, '12:00');
    });

    test('isValidSchedule 边界校验 (1h..23h 且不相等)', () {
      expect(FastingConfig.isValidSchedule(1200, 1200), isFalse);
      expect(FastingConfig.isValidSchedule(1200, 1230), isFalse); // 30m
      expect(FastingConfig.isValidSchedule(1200, 1260), isTrue); // 1h
      expect(FastingConfig.isValidSchedule(1200, 1140), isTrue); // 23h 跨午夜
      expect(FastingConfig.isValidSchedule(1200, 1170), isFalse); // 23.5h
    });

    test('encode / decode 往返与损坏 JSON 回退', () {
      final orig = FastingConfig(
        enabled: true,
        startMinutes: 19 * 60 + 30,
        endMinutes: 11 * 60 + 30,
        enabledAt: DateTime(2026, 12, 10, 18, 0),
        history: [
          FastingLogEntry(
            date: '2026-12-11',
            startAt: DateTime(2026, 12, 10, 19, 30),
            endAt: DateTime(2026, 12, 11, 11, 30),
            targetMinutes: 16 * 60,
            reached: true,
          ),
        ],
      );

      final decoded = FastingConfig.decode(orig.encode());
      expect(decoded.enabled, isTrue);
      expect(decoded.startMinutes, 19 * 60 + 30);
      expect(decoded.endMinutes, 11 * 60 + 30);
      expect(decoded.enabledAt, DateTime(2026, 12, 10, 18, 0));
      expect(decoded.history.length, 1);
      expect(decoded.history.first.date, '2026-12-11');
      expect(decoded.history.first.reached, isTrue);

      expect(FastingConfig.decode('not json').enabled, isFalse);
      expect(FastingConfig.decode('{"startMinutes":10,"endMinutes":10}').startMinutes,
          20 * 60);
    });
  });

  group('computeFastingSnapshot 计算窗口与状态', () {
    test('未开启时返回 disabled', () {
      final snap = computeFastingSnapshot(
        FastingConfig.defaults,
        DateTime(2026, 12, 16, 22, 0),
      );
      expect(snap.phase, FastingPhase.disabled);
    });

    test('跨午夜方案 20:00 → 12:00 的断食与进食时段判定', () {
      const cfg = FastingConfig(
        enabled: true,
        startMinutes: 20 * 60,
        endMinutes: 12 * 60,
      );

      // 当晚 22:00 → 已断食 2h，剩 14h
      final night = computeFastingSnapshot(cfg, DateTime(2026, 12, 16, 22, 0));
      expect(night.phase, FastingPhase.fasting);
      expect(night.elapsed, const Duration(hours: 2));
      expect(night.remaining, const Duration(hours: 14));
      expect(night.progress, closeTo(2 / 16, 1e-6));

      // 次日 08:00 → 属于昨晚 20:00 开启的窗口，已断食 12h，剩 4h
      final morning = computeFastingSnapshot(cfg, DateTime(2026, 12, 17, 8, 0));
      expect(morning.phase, FastingPhase.fasting);
      expect(morning.windowStart, DateTime(2026, 12, 16, 20, 0));
      expect(morning.windowEnd, DateTime(2026, 12, 17, 12, 0));
      expect(morning.elapsed, const Duration(hours: 12));
      expect(morning.remaining, const Duration(hours: 4));

      // 下午 15:00 → 进食窗口 12:00..20:00，剩 5h
      final afternoon =
          computeFastingSnapshot(cfg, DateTime(2026, 12, 17, 15, 0));
      expect(afternoon.phase, FastingPhase.eating);
      expect(afternoon.elapsed, const Duration(hours: 3));
      expect(afternoon.remaining, const Duration(hours: 5));
    });

    test('同日方案 06:00 → 18:00 判定正确', () {
      const cfg = FastingConfig(
        enabled: true,
        startMinutes: 6 * 60,
        endMinutes: 18 * 60,
      );

      final daytime = computeFastingSnapshot(cfg, DateTime(2026, 12, 16, 10, 0));
      expect(daytime.phase, FastingPhase.fasting);
      expect(daytime.elapsed, const Duration(hours: 4));
      expect(daytime.remaining, const Duration(hours: 8));

      final evening = computeFastingSnapshot(cfg, DateTime(2026, 12, 16, 22, 0));
      expect(evening.phase, FastingPhase.eating);
      expect(evening.remaining, const Duration(hours: 8));

      final earlyMorning =
          computeFastingSnapshot(cfg, DateTime(2026, 12, 17, 3, 0));
      expect(earlyMorning.phase, FastingPhase.eating);
      expect(earlyMorning.remaining, const Duration(hours: 3));
    });

    test('手动开始支持超目标达标标记；手动结束只覆盖当前轮，下一轮自动恢复', () {
      final manualStartCfg = FastingConfig(
        enabled: true,
        startMinutes: 20 * 60,
        endMinutes: 12 * 60,
        manualFastStartAt: DateTime(2026, 12, 16, 18, 0),
      );
      final beforeGoal = computeFastingSnapshot(
          manualStartCfg, DateTime(2026, 12, 17, 8, 0));
      expect(beforeGoal.isManual, isTrue);
      expect(beforeGoal.isGoalReached, isFalse);

      final afterGoal = computeFastingSnapshot(
          manualStartCfg, DateTime(2026, 12, 17, 11, 30));
      expect(afterGoal.isGoalReached, isTrue);
      expect(afterGoal.remaining, Duration.zero);
      expect(afterGoal.progress, 1.0);

      // 在 20:00..12:00 窗口内于 09:00 手动结束 → 09:30 处于进食窗口；当晚 20:30 自动开始下一轮
      final manualEndCfg = FastingConfig(
        enabled: true,
        startMinutes: 20 * 60,
        endMinutes: 12 * 60,
        manualFastEndedAt: DateTime(2026, 12, 17, 9, 0),
      );
      final sameMorning = computeFastingSnapshot(
          manualEndCfg, DateTime(2026, 12, 17, 9, 30));
      expect(sameMorning.phase, FastingPhase.eating);
      expect(sameMorning.windowEnd, DateTime(2026, 12, 17, 20, 0));

      final nextNight = computeFastingSnapshot(
          manualEndCfg, DateTime(2026, 12, 17, 20, 30));
      expect(nextNight.phase, FastingPhase.fasting);
    });

    test('手动开始时刻因时钟取整略晚于 now 时仍按手动断食计算，不退回固定计划窗口', () {
      // 回归：点「开始断食」瞬间 now 可能比写入的 manualFastStartAt 早几毫秒，
      // 旧逻辑会掉进 20:00..12:00 的固定窗口分支，显示成已断食 7 小时多。
      final cfg = FastingConfig(
        enabled: true,
        startMinutes: 20 * 60,
        endMinutes: 12 * 60,
        manualFastStartAt: DateTime(2026, 12, 17, 3, 26, 0, 5),
      );
      final snap = computeFastingSnapshot(cfg, DateTime(2026, 12, 17, 3, 26));
      expect(snap.phase, FastingPhase.fasting);
      expect(snap.isManual, isTrue);
      expect(snap.elapsed, Duration.zero);
      expect(snap.remaining, const Duration(hours: 16));
    });
  });

  group('settleFastingHistory 结算契约', () {
    test('不追记开启前的历史窗口；开启后自然完成则幂等记一次；手动结束不记自动达标', () {
      // 开启时间晚于昨晚 20:00，今天 12:00 不应追记昨晚开始的窗口
      final openedLate = FastingConfig(
        enabled: true,
        startMinutes: 20 * 60,
        endMinutes: 12 * 60,
        enabledAt: DateTime(2026, 12, 17, 9, 0),
      );
      expect(
        settleFastingHistory(openedLate, DateTime(2026, 12, 17, 13, 0)).history,
        isEmpty,
      );

      // 开启在窗口之前，12:00 后幂等记一次
      final openedBefore = FastingConfig(
        enabled: true,
        startMinutes: 20 * 60,
        endMinutes: 12 * 60,
        enabledAt: DateTime(2026, 12, 16, 18, 0),
      );
      final settledOnce =
          settleFastingHistory(openedBefore, DateTime(2026, 12, 17, 13, 0));
      expect(settledOnce.history.length, 1);
      expect(settledOnce.history.first.date, '2026-12-17');

      final settledTwice =
          settleFastingHistory(settledOnce, DateTime(2026, 12, 17, 14, 0));
      expect(settledTwice.history.length, 1);

      // 若该窗口内手动提前结束，则不自动记为完整达标
      final endedEarly = openedBefore.copyWith(
        manualFastEndedAt: DateTime(2026, 12, 17, 10, 0),
      );
      expect(
        settleFastingHistory(endedEarly, DateTime(2026, 12, 17, 13, 0)).history,
        isEmpty,
      );
    });
  });

  group('FastingNotifier 状态流转', () {
    test('开关、改时段、开始/结束(>=60m 记录历史)、重置与清除', () async {
      final notifier = FastingNotifier(PreferencesService.instance);

      await notifier.setEnabled(true, now: DateTime(2026, 12, 16, 18, 0));
      expect(notifier.state.enabled, isTrue);

      final invalid = await notifier.setSchedule(
        startMinutes: 1200,
        endMinutes: 1200,
      );
      expect(invalid, isFalse);

      final valid = await notifier.setSchedule(
        startMinutes: 19 * 60,
        endMinutes: 11 * 60,
      );
      expect(valid, isTrue);
      expect(notifier.state.startMinutes, 19 * 60);
      expect(notifier.state.endMinutes, 11 * 60);

      final startAt = DateTime(2026, 12, 16, 20, 0);
      await notifier.startFastNow(at: startAt);
      expect(notifier.state.manualFastStartAt, startAt);

      await notifier.endFastNow(at: DateTime(2026, 12, 17, 12, 30));
      expect(notifier.state.manualFastStartAt, isNull);
      expect(notifier.state.history.length, 1);
      expect(notifier.state.history.first.reached, isTrue);

      await notifier.resetToSchedule();
      expect(notifier.state.manualFastEndedAt, isNull);

      await notifier.clear();
      expect(notifier.state.enabled, isFalse);
      expect(notifier.state.history, isEmpty);
    });

    test('记录今日饮食自动结束进行中的轻断食，撤销恢复原状态，补录历史日期不误结束',
        () async {
      final repo = _TestMealRepo();
      final container = ProviderContainer(
        overrides: [mealRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      // 确保先初始化并启动一个确定处于断食期的状态
      final fastingNotifier = container.read(fastingNotifierProvider.notifier);
      final now = DateTime.now();
      await fastingNotifier.setEnabled(
        true,
        now: now.subtract(const Duration(hours: 2)),
      );
      await fastingNotifier.startFastNow(
        at: now.subtract(const Duration(hours: 1)),
      );
      final beforeMeal = container.read(fastingNotifierProvider);
      expect(
        computeFastingSnapshot(beforeMeal, now).phase,
        FastingPhase.fasting,
      );

      // 初始化 MealNotifier
      container.read(mealNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      // 补录昨天饮食不应结束今天正在进行的轻断食
      final yesterday = AppDateUtils.dateToString(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      await container.read(mealNotifierProvider.notifier).addMealByText(
            mealType: MealType.dinner,
            note: 'Yesterday',
            date: yesterday,
          );
      expect(
        computeFastingSnapshot(
          container.read(fastingNotifierProvider),
          DateTime.now(),
        ).phase,
        FastingPhase.fasting,
      );

      // 记录今日饮食应自动结束轻断食
      await container.read(mealNotifierProvider.notifier).addMealByText(
            mealType: MealType.breakfast,
            note: 'Oats',
          );
      final afterTodayMeal = container.read(fastingNotifierProvider);
      expect(afterTodayMeal.manualFastStartAt, isNull);
      expect(afterTodayMeal.manualFastEndedAt, isNotNull);
      expect(
        computeFastingSnapshot(afterTodayMeal, DateTime.now()).phase,
        FastingPhase.eating,
      );

      // 撤销恢复断食原状态
      await fastingNotifier.restoreConfig(beforeMeal);
      final restored = container.read(fastingNotifierProvider);
      expect(restored.manualFastStartAt, beforeMeal.manualFastStartAt);
      expect(restored.manualFastEndedAt, isNull);
      expect(
        computeFastingSnapshot(restored, DateTime.now()).phase,
        FastingPhase.fasting,
      );

      await fastingNotifier.clear();
    });

    test('settleFastingHistory 追补近 30 天内漏结算窗口且忽略超过 48 小时的过期手动断食', () {
      final enabledAt = DateTime(2026, 12, 10, 18, 0);
      final config = FastingConfig(
        enabled: true,
        startMinutes: 20 * 60,
        endMinutes: 12 * 60,
        enabledAt: enabledAt,
      );
      final settled = settleFastingHistory(config, DateTime(2026, 12, 15, 14, 0));
      expect(
        settled.history.map((e) => e.date).toList(),
        ['2026-12-11', '2026-12-12', '2026-12-13', '2026-12-14', '2026-12-15'],
      );

      final staleManual = config.copyWith(
        manualFastStartAt: DateTime(2026, 12, 10, 20, 0),
      );
      final settledStale =
          settleFastingHistory(staleManual, DateTime(2026, 12, 14, 15, 0));
      expect(settledStale.manualFastStartAt, isNull);
      expect(settledStale.history, isNotEmpty);
    });

    test('FastingNotifier.endFastNow 不会把当天已达标记录降级为未达标', () async {
      final notifier = FastingNotifier(PreferencesService.instance);
      final today = AppDateUtils.dateToString(DateTime(2026, 12, 17, 10, 0));
      await notifier.restoreConfig(
        FastingConfig(
          enabled: true,
          startMinutes: 20 * 60,
          endMinutes: 12 * 60,
          enabledAt: DateTime(2026, 12, 15, 10, 0),
          manualFastStartAt: DateTime(2026, 12, 17, 8, 0),
          history: [
            FastingLogEntry(
              date: today,
              startAt: DateTime(2026, 12, 16, 18, 0),
              endAt: DateTime(2026, 12, 17, 10, 0),
              targetMinutes: 16 * 60,
              reached: true,
            ),
          ],
        ),
      );
      await notifier.endFastNow(at: DateTime(2026, 12, 17, 9, 30));
      expect(notifier.state.history.single.reached, isTrue);
      await notifier.clear();
    });
  });
}
