import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';

/// 正在养的那一株。
@immutable
class PlantedPlant {
  /// 物种
  final PlantSpecies species;

  /// 本轮开始的日期（yyyy-MM-dd），早于这一天的记录不计入本次生长
  final String roundStart;

  /// 已长天数的高水位。
  ///
  /// **为什么需要它**：天数本可以从记录里实时重算，但用户删掉某天的
  /// 全部记录后，重算结果会变小，植物就会「缩回去」—— 这直接违反
  /// 「永不枯萎、永不倒退」这条硬约束。所以存一个只增不减的刻度。
  final int highWater;

  /// 长成当天（最后一条记录日 yyyy-MM-dd），供收入标本册时作为 end 日期。
  final String? maturedEndDate;

  const PlantedPlant({
    required this.species,
    required this.roundStart,
    this.highWater = 0,
    this.maturedEndDate,
  });

  /// 当前处于第几阶段（0..4）
  int get stage => PlantSpecies.stageForDays(highWater);

  bool get isMature => highWater >= kPlantRoundTarget;

  /// 距离长成还差几天
  int get daysRemaining =>
      (kPlantRoundTarget - highWater).clamp(0, kPlantRoundTarget);

  /// 本轮进度 0..1
  double get progress =>
      (highWater / kPlantRoundTarget).clamp(0.0, 1.0).toDouble();

  PlantedPlant copyWith({
    PlantSpecies? species,
    String? roundStart,
    int? highWater,
    String? maturedEndDate,
    bool clearMaturedEndDate = false,
  }) {
    return PlantedPlant(
      species: species ?? this.species,
      roundStart: roundStart ?? this.roundStart,
      highWater: highWater ?? this.highWater,
      maturedEndDate: clearMaturedEndDate
          ? null
          : (maturedEndDate ?? this.maturedEndDate),
    );
  }

  Map<String, dynamic> toJson() => {
        'speciesId': species.id,
        'roundStart': roundStart,
        'highWater': highWater,
        if (maturedEndDate != null) 'maturedEndDate': maturedEndDate,
      };

  static PlantedPlant fromJson(Map<String, dynamic> json) {
    return PlantedPlant(
      species: PlantSpecies.fromId(json['speciesId'] as String?),
      roundStart: (json['roundStart'] as String?) ?? '',
      highWater: (json['highWater'] as num?)?.toInt() ?? 0,
      maturedEndDate: json['maturedEndDate'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlantedPlant &&
      other.species == species &&
      other.roundStart == roundStart &&
      other.highWater == highWater &&
      other.maturedEndDate == maturedEndDate;

  @override
  int get hashCode =>
      Object.hash(species, roundStart, highWater, maturedEndDate);
}

/// 标本册里的一枚。
///
/// 记录的是**这一轮的时间区间**，而不是奖品编号 —— 标本册读起来是
/// 用户自己的时间顺序，不是收集进度。
@immutable
class PlantSpecimen {
  final PlantSpecies species;

  /// 种下日期（yyyy-MM-dd）
  final String start;

  /// 长成日期（yyyy-MM-dd）
  final String end;

  /// 这一轮实际记录了多少天
  final int days;

  const PlantSpecimen({
    required this.species,
    required this.start,
    required this.end,
    required this.days,
  });

  Map<String, dynamic> toJson() => {
        'speciesId': species.id,
        'start': start,
        'end': end,
        'days': days,
      };

  static PlantSpecimen fromJson(Map<String, dynamic> json) {
    return PlantSpecimen(
      species: PlantSpecies.fromId(json['speciesId'] as String?),
      start: (json['start'] as String?) ?? '',
      end: (json['end'] as String?) ?? '',
      days: (json['days'] as num?)?.toInt() ?? kPlantRoundTarget,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlantSpecimen &&
      other.species == species &&
      other.start == start &&
      other.end == end &&
      other.days == days;

  @override
  int get hashCode => Object.hash(species, start, end, days);
}

/// 整个花园的持久化状态。
///
/// 只存在 `user_preferences.garden_state` 一个 JSON 字符串里：
/// 一个对象、几百字节，不值得为它建表升 DB 版本。
@immutable
class GardenState {
  /// 当前在养的植物；null 表示空花盆（首次安装 / 刚收完标本）
  final PlantedPlant? planted;

  /// 已长成的标本，按收进顺序（旧→新）
  final List<PlantSpecimen> specimens;

  /// 最近一次结算「刚刚长成」的物种（内存态，不持久化），供 UI 播一次庆祝。
  final PlantSpecies? justMaturedSpecies;

  const GardenState({
    this.planted,
    this.specimens = const [],
    this.justMaturedSpecies,
  });

  static const GardenState empty = GardenState();

  bool get isEmpty => planted == null && specimens.isEmpty;

  GardenState copyWith({
    PlantedPlant? planted,
    bool clearPlanted = false,
    List<PlantSpecimen>? specimens,
    PlantSpecies? justMaturedSpecies,
    bool clearJustMatured = false,
  }) {
    return GardenState(
      planted: clearPlanted ? null : (planted ?? this.planted),
      specimens: specimens ?? this.specimens,
      justMaturedSpecies: clearJustMatured
          ? null
          : (justMaturedSpecies ?? this.justMaturedSpecies),
    );
  }

  String encode() => jsonEncode({
        'planted': planted?.toJson(),
        'specimens': specimens.map((s) => s.toJson()).toList(),
      });

  /// 解析失败一律回落到空状态。
  ///
  /// 花园是情绪功能，不是数据本身：宁可丢掉一株植物，
  /// 也不能因为一段坏 JSON 让 App 起不来。
  static GardenState decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return GardenState.empty;
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return GardenState.empty;

      final plantedJson = map['planted'];
      final planted = plantedJson is Map<String, dynamic>
          ? PlantedPlant.fromJson(plantedJson)
          : null;

      final listRaw = map['specimens'];
      final specimens = <PlantSpecimen>[];
      if (listRaw is List) {
        for (final item in listRaw) {
          if (item is Map<String, dynamic>) {
            specimens.add(PlantSpecimen.fromJson(item));
          }
        }
      }

      return GardenState(planted: planted, specimens: specimens);
    } catch (_) {
      return GardenState.empty;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is GardenState &&
      other.planted == planted &&
      listEquals(other.specimens, specimens) &&
      other.justMaturedSpecies == justMaturedSpecies;

  @override
  int get hashCode =>
      Object.hash(planted, Object.hashAll(specimens), justMaturedSpecies);
}
