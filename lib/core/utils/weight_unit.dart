import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/utils/number_format.dart';

const double kKgToLb = 2.20462262185;

/// 体重展示/输入单位。
///
/// 存储层（SQLite `weight_records.weight` 与 `PreferencesService.keyWeightGoal`）
/// **永远存 kg**，仅在展示和用户输入时做换算。
enum WeightUnit {
  kg,
  lb;

  /// 非 UI 场景（存储键、导出表头等）使用的稳定缩写；
  /// 界面展示请用 [symbolFor]，阿语等语言里 kg 写作「كغ」。
  String get symbol => this == WeightUnit.kg ? 'kg' : 'lb';

  /// 当前界面语言下的单位符号（跟随 AppLocales 当前绑定，可在无 context 处调用）
  String get localizedSymbol {
    final l10n = AppLocales.current;
    return this == WeightUnit.kg ? l10n.weightUnitKg : l10n.weightUnitLb;
  }

  String get storageKey => name;

  static WeightUnit fromStorage(String? raw) =>
      raw == 'lb' ? WeightUnit.lb : WeightUnit.kg;

  double fromKg(double kg) => this == WeightUnit.kg
      ? kg
      : double.parse((kg * kKgToLb).toStringAsFixed(1));

  /// 显示值 → 存储 kg。
  ///
  /// 磅换算保留 2 位小数（0.01 kg ≈ 0.022 lb）。若按 0.1 kg 取整，
  /// lb → kg → lb 往返会漂移（如 132.4 lb → 60.1 kg → 132.5 lb），
  /// 表现为步进器每点一下显示值跳两格。保留 2 位小数后
  /// 44.0–660.0 lb 的全部显示值都能无损往返。
  double toKg(double displayValue) => this == WeightUnit.kg
      ? displayValue
      : double.parse((displayValue / kKgToLb).toStringAsFixed(2));

  double deltaFromKg(double deltaKg) => this == WeightUnit.kg
      ? deltaKg
      : double.parse((deltaKg * kKgToLb).toStringAsFixed(1));

  double get minDisplay => this == WeightUnit.kg ? 20.0 : 44.0;

  double get maxDisplay => this == WeightUnit.kg ? 300.0 : 660.0;

  double get fineStep => this == WeightUnit.kg ? 0.1 : 0.2;

  double get coarseStep => this == WeightUnit.kg ? 0.5 : 1.0;

  String formatValue(double kg) => AppNumberFormat.decimal1(fromKg(kg));

  String format(double kg) => ltrNumber('${formatValue(kg)} $localizedSymbol');

  String formatSignedDelta(double deltaKg) =>
      ltrNumber('${AppNumberFormat.signed1(deltaFromKg(deltaKg))} $localizedSymbol');
}
