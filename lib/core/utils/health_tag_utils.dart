import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/data/models/sleep_record.dart';
import 'package:glow_app/data/models/water_record.dart';
import 'package:glow_app/data/models/exercise_record.dart';

/// 健康标签枚举
/// good: 好的行为（绿色）
/// neutral: 保持行为（灰色）
/// bad: 坏的行为（红色）
enum HealthTag {
  good('✓', GlowColors.success),
  neutral('○', GlowColors.inkTertiary),
  bad('✗', GlowColors.danger);

  final String symbol;
  final Color color;

  const HealthTag(this.symbol, this.color);

  /// 当前语言下的标签名（好 / Good / 良い…）
  String get label {
    final l10n = AppLocales.current;
    switch (this) {
      case HealthTag.good:
        return l10n.healthTagGood;
      case HealthTag.neutral:
        return l10n.healthTagNeutral;
      case HealthTag.bad:
        return l10n.healthTagBad;
    }
  }

  /// 从字符串转换为枚举
  static HealthTag fromString(String? value) {
    if (value == null) return HealthTag.neutral;
    return HealthTag.values.firstWhere(
      (tag) => tag.name == value,
      orElse: () => HealthTag.neutral,
    );
  }
}

/// 健康标签工具类
class HealthTagUtils {
  HealthTagUtils._();

  // ==================== 自动打标规则 ====================

  /// 运动标签：有记录=好，无记录=中
  static HealthTag getExerciseTag({required bool hasRecord}) {
    return hasRecord ? HealthTag.good : HealthTag.neutral;
  }

  /// 睡眠标签：达标/不达标由记录本身决定，无记录=中
  static HealthTag getSleepTag(SleepRecord? record) {
    if (record == null) return HealthTag.neutral;
    return record.isEarlySleep ? HealthTag.good : HealthTag.bad;
  }

  /// 饮水标签：达标/不达标由记录本身决定，无记录=中
  static HealthTag getWaterTag(WaterRecord? record) {
    if (record == null) return HealthTag.neutral;
    return record.isEnoughWater ? HealthTag.good : HealthTag.bad;
  }

  /// 零食/饮料标签：有记录=坏，无记录=中
  static HealthTag getSnackOrBeverageTag({required bool hasRecord}) {
    return hasRecord ? HealthTag.bad : HealthTag.neutral;
  }

  /// 获取饮食记录的标签
  /// - 用户手动标记过时优先使用用户标记
  /// - 零食/饮料未手动标记时默认坏；早餐/午餐/晚餐默认中性
  static HealthTag getMealRecordTag(MealRecord record) {
    if (record.healthTag != null) {
      return record.healthTag!;
    }
    if (record.mealType == MealType.snack ||
        record.mealType == MealType.beverage) {
      return HealthTag.bad;
    }
    return HealthTag.neutral;
  }

  // ==================== 每日统计 ====================

  /// 计算某一天的健康分数
  /// 返回 0-100 的分数
  static int calculateDailyScore({
    required List<MealRecord> meals,
    required List<ExerciseRecord> exercises,
    required SleepRecord? sleep,
    required WaterRecord? water,
  }) {
    int weightedSum = 0;
    const totalWeight = 100;

    // 运动（权重 20）
    final exerciseTag = getExerciseTag(hasRecord: exercises.isNotEmpty);
    weightedSum += _tagToScore(exerciseTag) * 20;

    // 睡眠（权重 25）
    final sleepTag = getSleepTag(sleep);
    weightedSum += _tagToScore(sleepTag) * 25;

    // 饮水（权重 15）
    final waterTag = getWaterTag(water);
    weightedSum += _tagToScore(waterTag) * 15;

    // 饮食（权重 40）
    if (meals.isNotEmpty) {
      int mealScore = 0;
      for (final meal in meals) {
        final tag = getMealRecordTag(meal);
        mealScore += _tagToScore(tag);
      }
      weightedSum += (mealScore * 40) ~/ meals.length;
    } else {
      // 无饮食记录视为中性（50 分 * 权重 40）
      weightedSum += 50 * 40;
    }

    return (weightedSum / totalWeight).round().clamp(0, 100);
  }

  /// 标签转分数
  static int _tagToScore(HealthTag tag) {
    switch (tag) {
      case HealthTag.good:
        return 100;
      case HealthTag.neutral:
        return 50;
      case HealthTag.bad:
        return 0;
    }
  }

  // ==================== 统计辅助 ====================

  /// 统计标签数量
  static Map<HealthTag, int> countTags(List<HealthTag> tags) {
    final counts = <HealthTag, int>{
      HealthTag.good: 0,
      HealthTag.neutral: 0,
      HealthTag.bad: 0,
    };
    for (final tag in tags) {
      counts[tag] = counts[tag]! + 1;
    }
    return counts;
  }

  /// 获取主导标签（数量最多的）
  static HealthTag getDominantTag(List<HealthTag> tags) {
    if (tags.isEmpty) return HealthTag.neutral;
    final counts = countTags(tags);
    HealthTag dominant = HealthTag.neutral;
    int maxCount = 0;
    for (final entry in counts.entries) {
      if (entry.value > maxCount) {
        maxCount = entry.value;
        dominant = entry.key;
      }
    }
    return dominant;
  }
}
