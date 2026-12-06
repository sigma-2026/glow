import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';

/// 一轮生长要累计多少天。
///
/// 30 天对齐「一个月」的直觉：用户不用换算，看到 30 就知道还有多久。
/// 注意这是**累计记录天数**，不是连续天数 —— 一周记两次的人也会长，
/// 只是慢一些，永远不会枯。
const int kPlantRoundTarget = 30;

/// 五个阶段的起始天数，与 `assets/plants/<species>_<stage>.svg` 一一对应。
/// 第一次形态变化放在第 3 天：前两天必须有可见变化，否则前两周全靠信念。
const List<int> kPlantStageThresholds = [0, 3, 10, 19, 30];

/// 窗台香草的物种。
///
/// 设计约束（改动前务必读）：
/// - **没有稀有度、没有解锁条件**：三株从第一天起全部可选。
///   一有稀有度就必然有获取难度，整套东西就会开始催用户。
/// - 物种 id 是持久化字符串，不要改名 —— 改了会让已有的植物读不出来。
enum PlantSpecies {
  basil('basil', GlowColors.exercise, GlowColors.exerciseSoft),
  mint('mint', Color(0xFF6E9E7A), Color(0xFFEDF3EA)),
  rosemary('rosemary', Color(0xFF8B7A55), Color(0xFFF5F2E4));

  /// 持久化用的 id，同时也是资源文件名前缀
  final String id;

  /// 主色（叶/茎的视觉锚点），用于标本卡与分享卡的强调
  final Color accent;

  /// 浅色底，用于缩略图格子
  final Color soft;

  const PlantSpecies(this.id, this.accent, this.soft);

  /// 从持久化值还原。
  ///
  /// 未知 id（降级安装、旧备份引用已删除的物种）回落到罗勒，
  /// 而不是抛异常或返回 null —— 用户的苗不该因为一个陌生字符串就消失。
  static PlantSpecies fromId(String? id) {
    if (id == null || id.isEmpty) return PlantSpecies.basil;
    return PlantSpecies.values.firstWhere(
      (s) => s.id == id,
      orElse: () => PlantSpecies.basil,
    );
  }

  /// 当前语言下的物种名
  String get label {
    final l10n = AppLocales.current;
    switch (this) {
      case PlantSpecies.basil:
        return l10n.plantSpeciesBasil;
      case PlantSpecies.mint:
        return l10n.plantSpeciesMint;
      case PlantSpecies.rosemary:
        return l10n.plantSpeciesRosemary;
    }
  }

  /// 一句气质描述，出现在选择面板的卡片上
  String get character {
    final l10n = AppLocales.current;
    switch (this) {
      case PlantSpecies.basil:
        return l10n.plantCharacterBasil;
      case PlantSpecies.mint:
        return l10n.plantCharacterMint;
      case PlantSpecies.rosemary:
        return l10n.plantCharacterRosemary;
    }
  }

  /// 资产路径。阶段会被夹到 0..4，避免脏数据导致资源缺失。
  String assetForStage(int stage) {
    final s = stage.clamp(0, kPlantStageThresholds.length - 1);
    return 'assets/plants/${id}_$s.svg';
  }

  /// 给定已累计天数，返回 0..4 的阶段序号
  static int stageForDays(int days) {
    var stage = 0;
    for (var i = 0; i < kPlantStageThresholds.length; i++) {
      if (days >= kPlantStageThresholds[i]) stage = i;
    }
    return stage;
  }

  /// 下一个阶段的门槛天数；已到最终阶段返回 null
  static int? nextThresholdAfter(int days) {
    for (final t in kPlantStageThresholds) {
      if (days < t) return t;
    }
    return null;
  }
}
