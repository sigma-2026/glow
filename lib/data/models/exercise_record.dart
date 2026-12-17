import 'package:glow_app/core/utils/date_utils.dart';

/// 运动记录模型
class ExerciseRecord {
  final String id;
  final String date; // 日期字符串 yyyy-MM-dd
  final String imagePath; // 图片相对路径
  final String? note; // 备注
  final DateTime createdAt;
  final DateTime updatedAt;

  ExerciseRecord({
    required this.id,
    required this.date,
    required this.imagePath,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 从数据库 Map 创建对象
  factory ExerciseRecord.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    return ExerciseRecord(
      id: map['id'] as String,
      date: map['date'] as String,
      imagePath: map['image_path'] as String? ?? '',
      note: map['note'] as String?,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ?? now,
    );
  }

  /// 转换为数据库 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'image_path': imagePath,
      'note': note,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// 获取日期的 DateTime 对象
  DateTime get dateTime => AppDateUtils.stringToDate(date);

  /// 复制并修改
  ExerciseRecord copyWith({
    String? id,
    String? date,
    String? imagePath,
    String? note,
    bool clearNote = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ExerciseRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      imagePath: imagePath ?? this.imagePath,
      note: clearNote ? null : (note ?? this.note),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() {
    return 'ExerciseRecord(id: $id, date: $date, imagePath: $imagePath)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExerciseRecord && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
