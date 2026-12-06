import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride, TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:glow_app/core/services/health_sync_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';

/// 合并规则的单元测试。
///
/// 这是整个同步功能里唯一「有判断」的地方，其它部分都是搬运。
/// 三条规则各自对应一个曾经会踩的坑：
///   1. 一天多条 → 只留最新（本地库一天一条）
///   2. 分桶按**本地日历日**，不能用 UTC（东八区早上称重会串天）
///   3. 越界 / 非质量单位的脏数据要丢掉，不能污染曲线
HealthDataPoint weightPoint({
  required DateTime at,
  required num value,
  HealthDataUnit unit = HealthDataUnit.KILOGRAM,
}) {
  return HealthDataPoint(
    uuid: 'uuid-${at.microsecondsSinceEpoch}-$value',
    value: NumericHealthValue(numericValue: value),
    type: HealthDataType.WEIGHT,
    unit: unit,
    dateFrom: at,
    dateTo: at,
    sourcePlatform: HealthPlatformType.googleHealthConnect,
    sourceDeviceId: 'test-device',
    sourceId: 'test-source',
    sourceName: 'Test Scale',
  );
}

void main() {
  final service = HealthSyncService();

  group('按本地日历日合并', () {
    test('同一天多条只保留最新一条', () {
      final morning = DateTime(2026, 11, 20, 7, 30);
      final evening = DateTime(2026, 11, 20, 21, 10);

      final merged = service.mergeByLocalDay([
        weightPoint(at: morning, value: 70.8),
        weightPoint(at: evening, value: 71.2),
      ]);

      expect(merged.length, 1);
      final day = merged[AppDateUtils.dateToString(evening)]!;
      expect(day.weight, 71.2);
      expect(day.measuredAt, evening);
    });

    test('乱序输入也取最新，而不是最后一条', () {
      final early = DateTime(2026, 11, 19, 6, 0);
      final late = DateTime(2026, 11, 19, 22, 0);

      final merged = service.mergeByLocalDay([
        weightPoint(at: late, value: 69.5),
        weightPoint(at: early, value: 70.1),
      ]);

      expect(merged[AppDateUtils.dateToString(late)]!.weight, 69.5);
    });

    test('不同日期各自成桶', () {
      final d1 = DateTime(2026, 11, 18, 8);
      final d2 = DateTime(2026, 11, 19, 8);

      final merged = service.mergeByLocalDay([
        weightPoint(at: d1, value: 72.0),
        weightPoint(at: d2, value: 71.4),
      ]);

      expect(merged.length, 2);
      expect(merged[AppDateUtils.dateToString(d1)]!.weight, 72.0);
      expect(merged[AppDateUtils.dateToString(d2)]!.weight, 71.4);
    });

    test('跨午夜的两条分到两天（本地时区边界）', () {
      // 本地时间 23:50 与次日 00:10 —— 无论机器在哪个时区，
      // 这两条都应该落在相邻的两天里，而不是被并成一条。
      final beforeMidnight = DateTime(2026, 11, 20, 23, 50);
      final afterMidnight = DateTime(2026, 11, 21, 0, 10);

      final merged = service.mergeByLocalDay([
        weightPoint(at: beforeMidnight, value: 70.0),
        weightPoint(at: afterMidnight, value: 70.4),
      ]);

      expect(merged.length, 2);
    });
  });

  group('单位折算', () {
    test('克折算成千克', () {
      final at = DateTime(2026, 11, 20, 8);
      final merged = service.mergeByLocalDay([
        weightPoint(at: at, value: 70500, unit: HealthDataUnit.GRAM),
      ]);
      expect(merged.values.single.weight, 70.5);
    });

    test('磅折算成千克', () {
      final at = DateTime(2026, 11, 20, 8);
      final merged = service.mergeByLocalDay([
        weightPoint(at: at, value: 155.0, unit: HealthDataUnit.POUND),
      ]);
      // 155 lb ≈ 70.3 kg
      expect(merged.values.single.weight, closeTo(70.3, 0.05));
    });
  });

  group('脏数据过滤', () {
    test('零和负数被丢弃', () {
      final at = DateTime(2026, 11, 20, 8);
      expect(
        service.mergeByLocalDay([
          weightPoint(at: at, value: 0),
          weightPoint(at: at.add(const Duration(minutes: 1)), value: -5),
        ]),
        isEmpty,
      );
    });

    test('超过 500kg 被丢弃（与手动录入的校验一致）', () {
      expect(
        service.mergeByLocalDay([
          weightPoint(at: DateTime(2026, 11, 20, 8), value: 900),
        ]),
        isEmpty,
      );
    });

    test('不支持的单位被丢弃，不会当成 kg 直接收下', () {
      expect(
        service.mergeByLocalDay([
          weightPoint(
            at: DateTime(2026, 11, 20, 8),
            value: 70,
            unit: HealthDataUnit.METER,
          ),
        ]),
        isEmpty,
      );
    });
  });

  group('写入精度', () {
    test('结果保留一位小数，与手动录入一致', () {
      final at = DateTime(2026, 11, 20, 8);
      final merged = service.mergeByLocalDay([
        weightPoint(at: at, value: 70.456789),
      ]);
      expect(merged.values.single.weight, 70.5);
    });
  });

  group('平台可用性', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test('非 Android 平台判定为不支持', () {
      // flutter test 默认把 defaultTargetPlatform 报成 android，
      // 所以必须显式覆盖成一个不支持的平台才能测到这条分支。
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(HealthSyncService.isSupportedPlatform, isFalse);
    });

    test('Android 平台判定为支持', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(HealthSyncService.isSupportedPlatform, isTrue);
    });

    test('不支持的平台下 syncRecent 不读数据也不报错', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final result = await service.syncRecent();
      expect(result.importedCount, 0);
      expect(result.sampleCount, 0);
      expect(result.availability, HealthSyncAvailability.unsupportedPlatform);
    });

    test('没有 Health Connect 时归类为未安装，而不是未授权', () async {
      // 测试环境没有平台通道，getHealthConnectSdkStatus 会抛异常返回 null。
      // 这时绝不能报「未授权」—— 那样用户点授权只会什么都不发生。
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final availability = await service.checkAvailability();
      expect(availability, HealthSyncAvailability.healthConnectNotInstalled);
    });
  });
}
