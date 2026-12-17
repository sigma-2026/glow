import 'package:flutter/foundation.dart'
    show kIsWeb, visibleForTesting, defaultTargetPlatform, TargetPlatform;
import 'package:health/health.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/weight_source.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/data/repositories/weight_repository.dart';

/// 健康平台是否可用 / 用户是否授权
enum HealthSyncAvailability {
  /// 当前平台根本不支持（Web；本次只做了 Android 只读）
  unsupportedPlatform,

  /// Android 13 及以下没装独立的 Health Connect App
  healthConnectNotInstalled,

  /// Health Connect 需要更新
  healthConnectNeedsUpdate,

  /// 可用，但尚未获得读取体重的授权
  notAuthorized,

  /// 可用且已授权
  ready,

  /// 读取健康数据时发生异常（权限被撤回或服务异常）
  error,
}

/// 一次同步的结果
class HealthSyncResult {
  final int importedCount;
  final HealthSyncAvailability availability;

  /// 健康平台里读到的、落在本地日历日上的样本数（含被跳过的）
  final int sampleCount;

  const HealthSyncResult({
    required this.importedCount,
    required this.sampleCount,
    required this.availability,
  });

  bool get importedAnything => importedCount > 0;
}

/// Android Health Connect 只读同步。
///
/// 设计约束（改之前先读）：
///
/// 1. **只读，绝不写回。** 写回会和智能体重秤之类的外部数据源互相打架，
///    产生重复样本；而且写回会引入一条「App 产生健康数据」的责任链。
/// 2. **不做后台/无头同步。** Health Connect 没有推送通知，官方明确写的是
///    「App 活跃时检查 + 可选 WorkManager 定时任务」；同时 Google Play 的
///    Health Connect 政策禁止无头访问。这里只做「回到前台时同步一次」，
///    文案上也不能承诺实时。
/// 3. **不申请 READ_HEALTH_DATA_HISTORY。** 那个权限要单独弹一次授权，
///    对我们「每天一条、长期累积」的场景收益很低；默认就只能读授权前
///    30 天的数据，首次同步看起来像「只导入了最近一个月」是预期行为。
/// 4. **绝不覆盖用户手动记录。** 合并规则见 [_mergeByLocalDay]。
class HealthSyncService {
  HealthSyncService({WeightRepository? repository, Health? health})
      : _repository = repository ?? WeightRepository(),
        _health = health ?? Health();

  final WeightRepository _repository;
  final Health _health;

  /// 一次最多回看多少天。
  ///
  /// 不做无限回看：Health Connect 在不申请历史权限时本来就会拒绝
  /// 早于授权前 30 天的读取，发一个夸张的起点只会让整次查询失败。
  static const int lookbackDays = 30;

  /// 当前平台是否可以做健康平台同步
  ///
  /// 用 defaultTargetPlatform 而不是 dart:io 的 Platform：
  /// Web 构建里 dart:io 只是会抛异常的桩，一旦 import 就把 Web 端
  /// 挂在编译/运行边界上；defaultTargetPlatform 在 Web 下返回
  /// android/iOS 之类的「宿主假设值」，所以必须先判 kIsWeb。
  static bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 查询可用性（不弹任何授权框）
  Future<HealthSyncAvailability> checkAvailability() async {
    if (!isSupportedPlatform) {
      return HealthSyncAvailability.unsupportedPlatform;
    }

    final status = await _health.getHealthConnectSdkStatus();
    switch (status) {
      case HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired:
        return HealthSyncAvailability.healthConnectNeedsUpdate;
      // null 表示底层调用直接抛了异常（插件没注册、服务异常）。
      // 这种情况下弹「授予权限」是没用的 —— 对话框根本不会出现，
      // 统一归到「不可用」，让 UI 给出可操作的提示。
      case HealthConnectSdkStatus.sdkUnavailable:
      case null:
        return HealthSyncAvailability.healthConnectNotInstalled;
      case HealthConnectSdkStatus.sdkAvailable:
        break;
    }

    if (!await _hasReadPermission()) {
      return HealthSyncAvailability.notAuthorized;
    }
    return HealthSyncAvailability.ready;
  }

  /// 弹系统授权框（只在用户主动开启同步时调用）
  ///
  /// 返回最终是否拿到了读取权限。
  ///
  /// 注意首次调用可能拿不到：health 插件在 onAttachedToActivity 里
  /// 才注册 requestPermission 的 launcher，而冷启动早期 Activity 可能
  /// 还没 attach 完成。此时 requestAuthorization 会静默返回 false
  /// 且不弹任何界面 —— 看起来像「用户拒绝了」，实际只是还没准备好。
  /// 所以这里失败后会短暂重试一次。
  Future<bool> requestReadAccess() async {
    if (!isSupportedPlatform) return false;
    if (!await _health.isHealthConnectAvailable()) return false;

    // 已经授权过就直接返回，不用再弹窗
    if (await _hasReadPermission()) return true;

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        // 第二个返回值才是「是否真的拿到」：权限页返回 true 只代表
        // 对话框正常弹出过，用户可能在里面关掉了开关。
        await _health.requestAuthorization(
          const [HealthDataType.WEIGHT],
          permissions: const [HealthDataAccess.READ],
        );
      } catch (_) {
        // FlutterFragmentActivity 没配对时会静默失败，这里兜住不崩溃
      }
      if (await _hasReadPermission()) return true;
      // 第一次很可能撞上 launcher 尚未注册，等一帧再试
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
    }
    return false;
  }

  /// 撤销本 App 在 Health Connect 里的读取授权。
  ///
  /// 在用户关闭健康同步或清空数据时调用：只把本地开关关掉、却把
  /// 系统里的授权留着，等于「说关闭了其实还能读」。失败静默——
  /// 系统设置里用户仍可手动撤销。
  Future<void> revokeReadAccess() async {
    if (!isSupportedPlatform) return;
    try {
      await _health.revokePermissions();
    } catch (_) {}
  }

  Future<bool> _hasReadPermission() async {
    try {
      final granted = await _health.hasPermissions(
        const [HealthDataType.WEIGHT],
        permissions: const [HealthDataAccess.READ],
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 读取最近 [lookbackDays] 天的体重并合并进本地库。
  ///
  /// 只在 [checkAvailability] 为 ready 时才有意义；其他状态直接返回，
  /// 由调用方决定怎么提示用户。
  Future<HealthSyncResult> syncRecent() async {
    final availability = await checkAvailability();
    if (availability != HealthSyncAvailability.ready) {
      return HealthSyncResult(
        importedCount: 0,
        sampleCount: 0,
        availability: availability,
      );
    }

    final now = DateTime.now();
    // 从「30 天前那一天的本地零点」开始，而不是 now-30d 这个时刻。
    // 后者会把边界那天截掉半天：用户在 10-23 早上 7 点称的体重，
    // 在 11-22 上午 9 点同步时就落到了窗口外。
    final startDay = DateTime(now.year, now.month, now.day - lookbackDays);

    List<HealthDataPoint> points;
    try {
      points = await _health.getHealthDataFromTypes(
        types: const [HealthDataType.WEIGHT],
        startTime: startDay,
        endTime: now,
      );
    } catch (_) {
      // 读失败（权限被中途撤销、Health Connect 服务异常）返回 error 状态，
      // 避免上层误以为「已同步且无新数据」而写上 lastAt 提示「已是最新」。
      return const HealthSyncResult(
        importedCount: 0,
        sampleCount: 0,
        availability: HealthSyncAvailability.error,
      );
    }

    final byDay = mergeByLocalDay(points);
    final existing = await _repository.existingDates(byDay.keys.toSet());
    // 用户明确删过的日期不要再导回来
    final ignored = PreferencesService.instance.getHealthSyncIgnoredDates();

    var imported = 0;
    for (final entry in byDay.entries) {
      final date = entry.key;
      if (existing.contains(date)) continue; // 用户手记优先，跳过整天
      if (ignored.contains(date)) continue; // 用户删过这一天
      final sample = entry.value;
      final created = await _repository.upsertSyncedRecord(
        date: date,
        weight: sample.weight,
        source: WeightSource.healthConnect,
        measuredAt: sample.measuredAt,
        skipExistingCheck: true,
      );
      if (created != null) imported++;
    }

    return HealthSyncResult(
      importedCount: imported,
      sampleCount: points.length,
      availability: availability,
    );
  }

  /// 把健康平台的瞬时样本按**本地日历日**分桶，每天取最新一条。
  ///
  /// 三个必须这样做的理由：
  /// 1. Glow 是一天一条（`weight_records.date` UNIQUE），一天多条没法存。
  /// 2. Health Connect 的 `dateFrom` 是 UTC 毫秒，而「哪一天」是用户
  ///    本地时区的问题 —— 早上 7 点称重在东八区属于今天，用 UTC 会算成昨天。
  /// 3. 一天里早晚各称一次时，「最近一次」最接近用户此刻的认知；
  ///    取平均会把一天里正常的波动抹平，和体重页的趋势图语义不符。
  @visibleForTesting
  Map<String, DaySample> mergeByLocalDay(List<HealthDataPoint> points) {
    final result = <String, DaySample>{};
    for (final p in points) {
      final value = p.value;
      if (value is! NumericHealthValue) continue;
      final kg = _toKilograms(value.numericValue, p.unit);
      if (kg == null) continue;
      // 与手动录入同一套边界校验（weight_input_page 允许 0~500）
      if (kg <= 0 || kg > 500) continue;

      // dateTo 是测量结束时刻；对瞬时样本 dateFrom == dateTo
      final measured = p.dateTo.toLocal();
      final date = AppDateUtils.dateToString(measured);
      final existing = result[date];
      if (existing == null || measured.isAfter(existing.measuredAt)) {
        result[date] = DaySample(
          weight: double.parse(kg.toStringAsFixed(1)),
          measuredAt: measured,
        );
      }
    }
    return result;
  }

  /// Health Connect 可能以 g / lb / st 返回体重，统一折算成 kg。
  /// 插件在 Android 上默认给 KILOGRAM，但单位是随数据源来的，
  /// 这里显式折算一次，避免某台秤给的是磅时曲线整体错一个量级。
  double? _toKilograms(num value, HealthDataUnit unit) {
    switch (unit) {
      case HealthDataUnit.KILOGRAM:
        return value.toDouble();
      case HealthDataUnit.GRAM:
        return value.toDouble() / 1000.0;
      case HealthDataUnit.POUND:
        return value.toDouble() * 0.45359237;
      case HealthDataUnit.OUNCE:
        return value.toDouble() * 0.028349523125;
      case HealthDataUnit.STONE:
        return value.toDouble() * 6.35029318;
      default:
        return null;
    }
  }
}

/// 某一天合并后留下的那一条
class DaySample {
  final double weight;
  final DateTime measuredAt;

  const DaySample({required this.weight, required this.measuredAt});
}
