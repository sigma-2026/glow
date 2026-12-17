import 'package:flutter/widgets.dart' show IconData;
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';

/// 饮食记录模型
class MealRecord {
  final String id;
  final String date; // 日期字符串 yyyy-MM-dd
  final MealType mealType; // 餐别类型
  final String imagePath; // 图片相对路径
  final String? note; // 备注
  final HealthTag? healthTag; // 健康标签（仅早午晚餐使用，零食/饮料自动判定）
  final DateTime createdAt;
  final DateTime updatedAt;

  MealRecord({
    required this.id,
    required this.date,
    required this.mealType,
    required this.imagePath,
    this.note,
    this.healthTag,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 从数据库 Map 创建对象
  factory MealRecord.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    return MealRecord(
      id: map['id'] as String,
      date: map['date'] as String,
      mealType: MealType.fromString(map['meal_type'] as String? ?? 'breakfast'),
      imagePath: map['image_path'] as String? ?? '',
      note: map['note'] as String?,
      healthTag: map['health_tag'] != null 
          ? HealthTag.fromString(map['health_tag'] as String)
          : null,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ?? now,
    );
  }

  /// 转换为数据库 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'meal_type': mealType.name,
      'image_path': imagePath,
      'note': note,
      'health_tag': healthTag?.name,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// 获取日期的 DateTime 对象
  DateTime get dateTime => AppDateUtils.stringToDate(date);

  /// 获取餐别显示文本
  String get mealLabel => mealType.label;

  /// 获取餐别图标
  IconData get mealIcon => mealType.icon;

  /// 获取有效的健康标签（考虑自动判定规则）
  HealthTag get effectiveTag => HealthTagUtils.getMealRecordTag(this);

  /// 所有餐别均支持手动调整健康标签（零食/饮料默认为 ✗，可改为 ✓/○）
  bool get needsManualTag => true;

  /// 复制并修改
  MealRecord copyWith({
    String? id,
    String? date,
    MealType? mealType,
    String? imagePath,
    String? note,
    bool clearNote = false,
    HealthTag? healthTag,
    bool clearHealthTag = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MealRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      mealType: mealType ?? this.mealType,
      imagePath: imagePath ?? this.imagePath,
      note: clearNote ? null : (note ?? this.note),
      healthTag: clearHealthTag ? null : (healthTag ?? this.healthTag),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() {
    return 'MealRecord(id: $id, date: $date, mealType: $mealType, imagePath: $imagePath, healthTag: $healthTag)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MealRecord && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
