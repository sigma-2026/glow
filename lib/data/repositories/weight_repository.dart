import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import 'package:uuid/uuid.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/weight_source.dart';
import 'package:glow_app/data/models/weight_record.dart';

/// 体重记录仓库
class WeightRepository {
  final DatabaseService _db;
  static const _tableName = 'weight_records';
  static const Uuid _uuid = Uuid();

  WeightRepository({DatabaseService? databaseService})
      : _db = databaseService ?? DatabaseService.instance;

  /// 获取所有体重记录（按日期降序）
  Future<List<WeightRecord>> getAllRecords() async {
    final maps = await _db.query(_tableName, orderBy: 'date DESC');
    return maps.map((map) => WeightRecord.fromMap(map)).toList();
  }

  /// 获取指定日期的体重记录
  Future<WeightRecord?> getRecordByDate(String date) async {
    final maps = await _db.query(
      _tableName,
      where: 'date = ?',
      whereArgs: [date],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return WeightRecord.fromMap(maps.first);
  }

  /// 获取今天的体重记录
  Future<WeightRecord?> getTodayRecord() async {
    return getRecordByDate(AppDateUtils.today);
  }

  /// 添加或更新体重记录（用户手动录入路径）。
  ///
  /// 编辑一条同步进来的记录时，必须把 source 改回 manual ——
  /// 用户亲手改过的数字就是他现在认可的值，不该再被下一次同步
  /// 当成「可以覆盖的同步数据」。否则会出现：用户改了 65.0，
  /// 第二天同步把 74.1 写回去，用户以为自己的修改丢了。
  Future<WeightRecord> saveRecord(String date, double weight) async {
    final now = DateTime.now();
    final existingRecord = await getRecordByDate(date);

    if (existingRecord != null) {
      final updatedRecord = existingRecord.copyWith(
        weight: weight,
        updatedAt: now,
        source: WeightSource.manual,
      );
      await _db.update(
        _tableName,
        updatedRecord.toMap(),
        where: 'id = ?',
        whereArgs: [existingRecord.id],
      );
      return updatedRecord;
    } else {
      final newRecord = WeightRecord(
        id: _uuid.v4(),
        date: date,
        weight: weight,
        createdAt: now,
        updatedAt: now,
      );
      await _db.insert(_tableName, newRecord.toMap());
      return newRecord;
    }
  }

  /// 按 id 获取单条体重记录
  Future<WeightRecord?> getRecordById(String id) async {
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return WeightRecord.fromMap(maps.first);
  }

  /// 恢复体重记录（原样写回 source 与时间戳，用于删除撤销）
  Future<void> restoreRecord(WeightRecord record) async {
    await _db.insert(_tableName, record.toMap());
  }

  /// 删除体重记录
  Future<void> deleteRecord(String id) async {
    await _db.delete(_tableName, where: 'id = ?', whereArgs: [id]);
  }

  /// 健康平台同步写入。
  ///
  /// 只在当天没有任何记录时插入；已有记录（手动或先前的同步）一律不动。
  ///
  /// 注意这里刻意用 `insert` + `ConflictAlgorithm.replace` 之外的语义：
  /// 先查再插不是原子的，但插入时若撞上 UNIQUE(date) 说明并发的
  /// 手动录入抢先了 —— 那条必须保留。捕获冲突后当作「跳过」处理，
  /// 而不是让 replace 把手动记录删掉。
  Future<WeightRecord?> upsertSyncedRecord({
    required String date,
    required double weight,
    required WeightSource source,
    required DateTime measuredAt,
    bool skipExistingCheck = false,
  }) async {
    if (!skipExistingCheck) {
      final existing = await getRecordByDate(date);
      if (existing != null) return null; // 已有记录（手动或先前的同步）→ 不动
    }

    final record = WeightRecord(
      id: _uuid.v4(),
      date: date,
      weight: weight,
      // createdAt 用测量时间而不是写入时间：UI 上「今天 08:30」显示的
      // 是称重时刻，用同步发生的时间会显得时间线错乱。
      createdAt: measuredAt,
      updatedAt: DateTime.now(),
      source: source,
    );
    try {
      await _db.insert(
        _tableName,
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      return record;
    } catch (_) {
      // UNIQUE 冲突：查询与插入之间用户手动记了这一天。
      // 用户的值优先，静默跳过。
      return null;
    }
  }

  /// 在给定日期集合里，找出**已经存在记录**的日期。
  /// 同步前一次性查出来，避免对每一天都发一条 SQL。
  Future<Set<String>> existingDates(Set<String> dates) async {
    if (dates.isEmpty) return <String>{};
    final placeholders = List.filled(dates.length, '?').join(', ');
    final rows = await _db.query(
      _tableName,
      columns: ['date'],
      where: 'date IN ($placeholders)',
      whereArgs: dates.toList(),
    );
    return rows.map((r) => r['date'] as String).toSet();
  }

  /// 获取日期范围内的体重记录（使用 SQL 索引查询）
  Future<List<WeightRecord>> getRecordsInRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    final startStr = AppDateUtils.dateToString(startDate);
    final endStr = AppDateUtils.dateToString(endDate);

    final maps = await _db.query(
      _tableName,
      where: 'date >= ? AND date <= ?',
      whereArgs: [startStr, endStr],
      orderBy: 'date ASC',
    );
    return maps.map((map) => WeightRecord.fromMap(map)).toList();
  }

  /// 获取最近 N 条体重记录
  Future<List<WeightRecord>> getRecentRecords(int limit) async {
    final maps = await _db.query(_tableName, orderBy: 'date DESC', limit: limit);
    return maps.map((map) => WeightRecord.fromMap(map)).toList();
  }

  /// 获取最新的体重记录
  Future<WeightRecord?> getLatestRecord() async {
    final records = await getRecentRecords(1);
    return records.isEmpty ? null : records.first;
  }

  /// 获取体重统计数据
  Future<Map<String, double?>> getStatistics() async {
    final records = await getAllRecords();
    if (records.isEmpty) {
      return {'min': null, 'max': null, 'avg': null};
    }
    
    final weights = records.map((r) => r.weight).toList();
    final minWeight = weights.reduce((a, b) => a < b ? a : b);
    final maxWeight = weights.reduce((a, b) => a > b ? a : b);
    final avgWeight = weights.reduce((a, b) => a + b) / weights.length;
    
    return {
      'min': minWeight,
      'max': maxWeight,
      'avg': avgWeight,
    };
  }
}
