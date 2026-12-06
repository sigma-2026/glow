import 'package:flutter/material.dart';

import 'package:glow_app/core/l10n/app_locales.dart';

/// 餐别类型枚举
///
/// 图标使用 Material 的 outlined 系列而不是 emoji：
/// emoji 在 Android / iOS / Web 上是三套字形，
/// 会破坏图标的视觉一致性，也无法跟随主题色。
///
/// 展示名不放枚举常量里：它会随语言变化，而枚举本身在编译期
/// 是常量。数据库只存 `name`（breakfast/lunch/…），所以换语言
/// 不会影响已有数据。
enum MealType {
  breakfast(Icons.wb_sunny_outlined),
  lunch(Icons.light_mode_outlined),
  dinner(Icons.nights_stay_outlined),
  snack(Icons.cookie_outlined),
  beverage(Icons.local_drink_outlined);

  final IconData icon;

  const MealType(this.icon);

  /// 当前语言下的餐别名
  String get label {
    final l10n = AppLocales.current;
    switch (this) {
      case MealType.breakfast:
        return l10n.mealTypeBreakfast;
      case MealType.lunch:
        return l10n.mealTypeLunch;
      case MealType.dinner:
        return l10n.mealTypeDinner;
      case MealType.snack:
        return l10n.mealTypeSnack;
      case MealType.beverage:
        return l10n.mealTypeBeverage;
    }
  }

  /// 从字符串转换为枚举
  static MealType fromString(String value) {
    return MealType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => MealType.snack,
    );
  }
}

/// 餐别工具类
class MealUtils {
  MealUtils._();

  /// 根据时间自动判断餐别
  ///
  /// 每一小时都必须落在某个餐别里。
  /// 旧实现留了 10:00-10:59、15:00-16:59、21:00-04:59 三个空档，
  /// 全部落到「零食」—— 上午 10 点打开饮食页默认选中零食，
  /// 用户一点「记下」就把早餐记成了零食。
  ///
  /// 现在的边界取相邻两餐的中间点：
  /// 04:00 - 10:29 早餐
  /// 10:30 - 15:29 午餐
  /// 15:30 - 21:29 晚餐
  /// 21:30 - 03:59 零食（夜宵）
  static MealType getMealTypeByTime(DateTime dateTime) {
    final minutes = dateTime.hour * 60 + dateTime.minute;

    if (minutes >= 4 * 60 && minutes < 10 * 60 + 30) {
      return MealType.breakfast;
    } else if (minutes >= 10 * 60 + 30 && minutes < 15 * 60 + 30) {
      return MealType.lunch;
    } else if (minutes >= 15 * 60 + 30 && minutes < 21 * 60 + 30) {
      return MealType.dinner;
    } else {
      return MealType.snack;
    }
  }

  /// 获取当前时间对应的餐别
  static MealType getCurrentMealType() {
    return getMealTypeByTime(DateTime.now());
  }

  /// 获取餐别的显示文本
  static String getMealLabel(MealType type) {
    return type.label;
  }

  /// 获取餐别的图标
  static IconData getMealIcon(MealType type) {
    return type.icon;
  }

  /// 获取所有餐别选项
  static List<MealType> get allMealTypes => MealType.values;
}
