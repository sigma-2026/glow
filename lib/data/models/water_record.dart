import 'package:glow_app/core/utils/date_utils.dart';

/// 饮水记录模型
/// 记录用户今天喝水是否超过1升
class WaterRecord {
  final String id;
  final String date; // 日期字符串 yyyy-MM-dd
  final bool isEnoughWater; // 是否喝水超过1升
  final DateTime createdAt;
  final DateTime updatedAt;

  WaterRecord({
    required this.id,
    required this.date,
    required this.isEnoughWater,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 从数据库 Map 创建对象
  factory WaterRecord.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    return WaterRecord(
      id: map['id'] as String,
      date: map['date'] as String,
      isEnoughWater: (map['is_enough_water'] as num?)?.toInt() == 1,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ?? now,
    );
  }

  /// 转换为数据库 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'is_enough_water': isEnoughWater ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// 获取日期的 DateTime 对象
  DateTime get dateTime => AppDateUtils.stringToDate(date);

  /// 获取状态文本
  String get statusText => isEnoughWater ? '已达标' : '未达标';

  /// 复制并修改
  WaterRecord copyWith({
    String? id,
    String? date,
    bool? isEnoughWater,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return WaterRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      isEnoughWater: isEnoughWater ?? this.isEnoughWater,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() {
    return 'WaterRecord(id: $id, date: $date, isEnoughWater: $isEnoughWater)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WaterRecord && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
