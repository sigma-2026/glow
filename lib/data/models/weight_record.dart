import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/weight_source.dart';

/// 体重记录模型
class WeightRecord {
  final String id;
  final String date; // 日期字符串 yyyy-MM-dd
  final double weight; // 体重（kg），精确到小数点后一位
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 记录来源。默认 [WeightSource.manual] —— 历史数据与所有录入路径
  /// 都是手动记录，同步写入时才显式传 healthConnect。
  final WeightSource source;

  WeightRecord({
    required this.id,
    required this.date,
    required this.weight,
    required this.createdAt,
    required this.updatedAt,
    this.source = WeightSource.manual,
  });

  /// 从数据库 Map 创建对象
  factory WeightRecord.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    return WeightRecord(
      id: map['id'] as String,
      date: map['date'] as String,
      weight: (map['weight'] as num?)?.toDouble() ?? 0.0,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '') ?? now,
      // 旧库没有 source 列（v2 及以前），取出来是 null，回落为 manual
      source: WeightSource.fromDb(map['source'] as String?),
    );
  }

  /// 转换为数据库 Map
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'weight': weight,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'source': source.dbValue,
    };
  }

  /// 获取日期的 DateTime 对象
  DateTime get dateTime => AppDateUtils.stringToDate(date);

  /// 获取格式化的体重字符串
  String get formattedWeight => '${weight.toStringAsFixed(1)} kg';

  /// 是否是同步进来的记录（UI 上要标明来源，否则用户会困惑
  /// 「我没记过这条，哪来的？」）
  bool get isSynced => source.isSynced;

  /// 复制并修改
  WeightRecord copyWith({
    String? id,
    String? date,
    double? weight,
    DateTime? createdAt,
    DateTime? updatedAt,
    WeightSource? source,
  }) {
    return WeightRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      weight: weight ?? this.weight,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      source: source ?? this.source,
    );
  }

  @override
  String toString() {
    return 'WeightRecord(id: $id, date: $date, weight: $weight, source: ${source.name})';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WeightRecord && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
