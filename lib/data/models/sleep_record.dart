import 'package:glow_app/core/utils/date_utils.dart';

/// 睡眠记录模型
/// 记录用户昨晚是否在凌晨1点前睡觉
class SleepRecord {
  final String id;
  final String date; // 日期字符串 yyyy-MM-dd
  final bool isEarlySleep; // 是否1点前睡觉
  final DateTime createdAt;
  final DateTime updatedAt;

  SleepRecord({
    required this.id,
    required this.date,
    required this.isEarlySleep,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 从数据库 Map 创建对象
  factory SleepRecord.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    return SleepRecord(
      id: map['id'] as String,
      date: map['date'] as String,
      isEarlySleep: (map['is_early_sleep'] as num?)?.toInt() == 1,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ?? now,
    );
  }

  /// 转换为数据库 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'is_early_sleep': isEarlySleep ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// 获取日期的 DateTime 对象
  DateTime get dateTime => AppDateUtils.stringToDate(date);

  /// 获取状态文本
  String get statusText => isEarlySleep ? '已达标' : '未达标';

  /// 复制并修改
  SleepRecord copyWith({
    String? id,
    String? date,
    bool? isEarlySleep,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SleepRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      isEarlySleep: isEarlySleep ?? this.isEarlySleep,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() {
    return 'SleepRecord(id: $id, date: $date, isEarlySleep: $isEarlySleep)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SleepRecord && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
