import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/services/widget_bridge.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';

/// 用户习惯目标（睡眠/饮水），随设置页变化。
final habitTargetsProvider =
    FutureProvider<({double sleepHour, double waterLiters})>((ref) async {
  await PreferencesService.instance.init();
  return (
    sleepHour: PreferencesService.instance.getSleepTargetHour(),
    waterLiters: PreferencesService.instance.getWaterTargetLiters(),
  );
});

/// 睡眠目标时刻文案，如「午夜前入睡」或「23:30」
String formatSleepTargetTime(double hour) {
  final h = hour.floor();
  final hasHalf = (hour - h) >= 0.5;
  final time = hasHalf
      ? '${h.toString().padLeft(2, '0')}:30'
      : '${h.toString().padLeft(2, '0')}:00';
  final isolated = ltrNumber(time);
  if (h == 0 && !hasHalf) {
    return AppLocales.current.settingsBeforeMidnight;
  }
  return isolated;
}

/// 睡眠目标文案，如「23:30前睡觉 / Asleep before 23:30」
String formatSleepTargetLabel(double hour) {
  final h = hour.floor();
  final hasHalf = (hour - h) >= 0.5;
  final time = hasHalf
      ? '${h.toString().padLeft(2, '0')}:30'
      : '${h.toString().padLeft(2, '0')}:00';
  final l10n = AppLocales.current;
  if (h == 0 && !hasHalf) return l10n.settingsBeforeMidnight;
  return l10n.settingsBeforeTime(ltrNumber(time));
}

/// 饮水目标文案，如「喝水超1L」；小数符号跟随语言
String formatWaterTargetLabel(double liters) {
  return AppLocales.current.waterLiters(AppNumberFormat.compact(liters));
}

/// 体重单位状态管理（全局响应式，默认 kg）
class WeightUnitNotifier extends StateNotifier<WeightUnit> {
  bool _dirty = false;

  WeightUnitNotifier() : super(WeightUnit.kg) {
    _load();
  }

  Future<void> _load() async {
    await PreferencesService.instance.init();
    if (!mounted || _dirty) return;
    state = PreferencesService.instance.getWeightUnit();
  }

  Future<void> setUnit(WeightUnit unit) async {
    _dirty = true;
    state = unit;
    await PreferencesService.instance.setWeightUnit(unit);
    unawaited(WidgetBridge.refresh());
  }
}

/// 体重单位 Provider
final weightUnitProvider =
    StateNotifierProvider<WeightUnitNotifier, WeightUnit>((ref) {
  return WeightUnitNotifier();
});
