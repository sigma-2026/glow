import 'package:flutter_test/flutter_test.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/data/models/sleep_record.dart';
import 'package:glow_app/data/models/weight_record.dart';
import 'package:glow_app/features/garden/logic/plant_growth.dart';
import 'package:glow_app/features/garden/models/garden_state.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';

/// 造一条「有记录」的日汇总。用体重当代表，最轻量。
DailySummary day(String date, {bool recorded = true}) {
  final stamp = DateTime.parse(date);
  return DailySummary(
    date: date,
    weight: recorded
        ? WeightRecord(
            id: 'w_$date',
            date: date,
            weight: 70,
            createdAt: stamp,
            updatedAt: stamp,
          )
        : null,
  );
}

DailySummary sleepDay(String date) {
  final stamp = DateTime.parse(date);
  return DailySummary(
    date: date,
    sleep: SleepRecord(
      id: 's_$date',
      date: date,
      isEarlySleep: true,
      createdAt: stamp,
      updatedAt: stamp,
    ),
  );
}

void main() {
  group('computeGrownDays', () {
    test('只数区间内有记录的天，空白天不计', () {
      final days = computeGrownDays(
        summaries: [
          day('2026-11-01'),
          day('2026-11-02', recorded: false),
          day('2026-11-03'),
        ],
        roundStart: '2026-11-01',
        today: '2026-11-30',
      );
      expect(days, 2);
    });

    test('同一天多条记录只算一天', () {
      final days = computeGrownDays(
        summaries: [day('2026-11-01'), day('2026-11-01'), day('2026-11-01')],
        roundStart: '2026-11-01',
        today: '2026-11-30',
      );
      expect(days, 1);
    });

    test('早于 roundStart 的记录不计入本轮', () {
      final days = computeGrownDays(
        summaries: [day('2026-10-31'), day('2026-11-01')],
        roundStart: '2026-11-01',
        today: '2026-11-30',
      );
      expect(days, 1);
    });

    test('未来日期不计入', () {
      final days = computeGrownDays(
        summaries: [day('2026-11-01'), day('2026-12-05')],
        roundStart: '2026-11-01',
        today: '2026-11-30',
      );
      expect(days, 1);
    });

    test('删除记录后不倒退：高水位封底', () {
      // 本轮原本记了 10 天，用户删掉其中 6 天，只剩 4 天
      final remaining = [
        for (final d in ['2026-11-01', '2026-11-02', '2026-11-03', '2026-11-04'])
          day(d),
      ];
      final days = computeGrownDays(
        summaries: remaining,
        roundStart: '2026-11-01',
        today: '2026-11-30',
        highWater: 10,
      );
      expect(days, 10, reason: '植物永不倒退');
    });

    test('重新记回来可以超过高水位', () {
      final days = computeGrownDays(
        summaries: [for (var i = 1; i <= 12; i++) day('2026-11-${i.toString().padLeft(2, '0')}')],
        roundStart: '2026-11-01',
        today: '2026-11-30',
        highWater: 10,
      );
      expect(days, 12);
    });

    test('任何模块的记录都算一天，不要求五项全达标', () {
      final days = computeGrownDays(
        summaries: [sleepDay('2026-11-01'), day('2026-11-02')],
        roundStart: '2026-11-01',
        today: '2026-11-30',
      );
      expect(days, 2);
    });

    test('roundStart 为空时保持原值（防御脏数据）', () {
      final days = computeGrownDays(
        summaries: [day('2026-11-01')],
        roundStart: '',
        today: '2026-11-30',
        highWater: 7,
      );
      expect(days, 7);
    });
  });

  group('settleGrowth', () {
    test('未长成时只推进高水位，不产出标本', () {
      final state = GardenState(
        planted: const PlantedPlant(
          species: PlantSpecies.mint,
          roundStart: '2026-11-01',
        ),
      );

      final result = settleGrowth(
        state: state,
        summaries: [for (var i = 1; i <= 12; i++) day('2026-11-${i.toString().padLeft(2, '0')}')],
        today: '2026-11-30',
      );

      expect(result.justMatured, isFalse);
      expect(result.newSpecimen, isNull);
      expect(result.plant.highWater, 12);
      expect(result.plant.stage, 2); // 10 <= 12 < 19
    });

    test('跨过 30 天时恰好产出一次标本', () {
      final state = GardenState(
        planted: const PlantedPlant(
          species: PlantSpecies.basil,
          roundStart: '2026-11-01',
        ),
      );
      final summaries = [
        for (var i = 1; i <= 30; i++)
          day('2026-11-${i.toString().padLeft(2, '0')}'),
      ];

      final first = settleGrowth(
        state: state,
        summaries: summaries,
        today: '2026-11-30',
      );
      expect(first.justMatured, isTrue);
      expect(first.newSpecimen, isNotNull);
      expect(first.newSpecimen!.days, 30);
      expect(first.plant.isMature, isTrue);

      // 再结算一次（模拟重新进入 App）：不应重复产出
      final second = settleGrowth(
        state: GardenState(planted: first.plant),
        summaries: summaries,
        today: '2026-11-30',
      );
      expect(second.justMatured, isFalse);
      expect(second.newSpecimen, isNull);
    });

    test('没有植物时不产出任何东西', () {
      final result = settleGrowth(
        state: GardenState.empty,
        summaries: [day('2026-11-01')],
        today: '2026-11-30',
      );
      expect(result.justMatured, isFalse);
      expect(result.newSpecimen, isNull);
    });
  });

  group('阶段', () {
    test('阈值边界', () {
      expect(PlantSpecies.stageForDays(0), 0);
      expect(PlantSpecies.stageForDays(2), 0);
      expect(PlantSpecies.stageForDays(3), 1);
      expect(PlantSpecies.stageForDays(9), 1);
      expect(PlantSpecies.stageForDays(10), 2);
      expect(PlantSpecies.stageForDays(19), 3);
      expect(PlantSpecies.stageForDays(29), 3);
      expect(PlantSpecies.stageForDays(30), 4);
      expect(PlantSpecies.stageForDays(999), 4);
    });

    test('下一阶段门槛', () {
      expect(PlantSpecies.nextThresholdAfter(0), 3);
      expect(PlantSpecies.nextThresholdAfter(9), 10);
      expect(PlantSpecies.nextThresholdAfter(12), 19);
      expect(PlantSpecies.nextThresholdAfter(30), isNull);
    });

    test('资源路径不会越界', () {
      expect(PlantSpecies.basil.assetForStage(-5), 'assets/plants/basil_0.svg');
      expect(PlantSpecies.mint.assetForStage(99), 'assets/plants/mint_4.svg');
    });
  });

  group('GardenState 序列化', () {
    test('往返一致', () {
      const state = GardenState(
        planted: PlantedPlant(
          species: PlantSpecies.rosemary,
          roundStart: '2026-11-01',
          highWater: 14,
        ),
        specimens: [
          PlantSpecimen(
            species: PlantSpecies.mint,
            start: '2026-09-01',
            end: '2026-10-24',
            days: 30,
          ),
        ],
      );

      expect(GardenState.decode(state.encode()), state);
    });

    test('坏数据回落到空花园而不是抛异常', () {
      expect(GardenState.decode('not json'), GardenState.empty);
      expect(GardenState.decode('{"planted": "oops"}'), GardenState.empty);
      expect(GardenState.decode(null), GardenState.empty);
      expect(GardenState.decode(''), GardenState.empty);
    });

    test('未知物种 id 回落为罗勒', () {
      final state = GardenState.decode(
        '{"planted":{"speciesId":"dragonfruit","roundStart":"2026-11-01","highWater":4}}',
      );
      expect(state.planted!.species, PlantSpecies.basil);
      expect(state.planted!.highWater, 4);
    });

    test('computeGrownDays 封顶 kPlantRoundTarget(30)，settleGrowth 保留 maturedEndDate 且往返一致', () {
      final summaries = [
        for (var i = 1; i <= 35; i++)
          day('2026-11-${i <= 30 ? i.toString().padLeft(2, '0') : '30'}'),
      ];
      final over = <DailySummary>[
        for (var d = 1; d <= 30; d++)
          day('2026-10-${d.toString().padLeft(2, '0')}'),
        for (var d = 1; d <= 5; d++)
          day('2026-11-${d.toString().padLeft(2, '0')}'),
      ];
      expect(
        computeGrownDays(
          summaries: over,
          roundStart: '2026-10-01',
          today: '2026-11-05',
          highWater: 0,
        ),
        kPlantRoundTarget,
      );

      final result = settleGrowth(
        state: const GardenState(
          planted: PlantedPlant(
            species: PlantSpecies.basil,
            roundStart: '2026-10-01',
            highWater: 29,
          ),
        ),
        summaries: over,
        today: '2026-11-10',
      );
      expect(result.justMatured, isTrue);
      expect(result.plant.maturedEndDate, '2026-11-05');

      final encoded = GardenState(planted: result.plant).encode();
      final decoded = GardenState.decode(encoded);
      expect(decoded.planted?.maturedEndDate, '2026-11-05');
      expect(summaries.length, 35);
    });
  });
}
