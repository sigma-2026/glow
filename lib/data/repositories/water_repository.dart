import 'package:uuid/uuid.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/data/models/water_record.dart';

/// 饮水记录仓库
class WaterRepository {
  final DatabaseService _db;
  static const _tableName = 'water_records';
  static const Uuid _uuid = Uuid();

  WaterRepository({DatabaseService? databaseService})
      : _db = databaseService ?? DatabaseService.instance;

  /// 获取所有饮水记录（按日期降序）
  Future<List<WaterRecord>> getAllRecords() async {
    final maps = await _db.query(_tableName, orderBy: 'date DESC');
    return maps.map((map) => WaterRecord.fromMap(map)).toList();
  }

  /// 获取指定日期的饮水记录
  Future<WaterRecord?> getRecordByDate(String date) async {
    final maps = await _db.query(
      _tableName,
      where: 'date = ?',
      whereArgs: [date],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return WaterRecord.fromMap(maps.first);
  }

  /// 获取今天的饮水记录
  Future<WaterRecord?> getTodayRecord() async {
    return getRecordByDate(AppDateUtils.today);
  }

  /// 添加或更新饮水记录
  Future<WaterRecord> saveRecord(String date, bool isEnoughWater) async {
    final now = DateTime.now();
    final existingRecord = await getRecordByDate(date);

    if (existingRecord != null) {
      final updatedRecord = existingRecord.copyWith(
        isEnoughWater: isEnoughWater,
        updatedAt: now,
      );
      await _db.update(
        _tableName,
        updatedRecord.toMap(),
        where: 'id = ?',
        whereArgs: [existingRecord.id],
      );
      return updatedRecord;
    } else {
      final newRecord = WaterRecord(
        id: _uuid.v4(),
        date: date,
        isEnoughWater: isEnoughWater,
        createdAt: now,
        updatedAt: now,
      );
      await _db.insert(_tableName, newRecord.toMap());
      return newRecord;
    }
  }

  /// 删除饮水记录
  Future<void> deleteRecord(String id) async {
    await _db.delete(_tableName, where: 'id = ?', whereArgs: [id]);
  }

  /// 获取日期范围内的饮水记录（使用 SQL 索引查询）
  Future<List<WaterRecord>> getRecordsInRange(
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
    return maps.map((map) => WaterRecord.fromMap(map)).toList();
  }

  /// 获取过去 N 天的达标率（按已记录天数作分母，避免新用户首日被分母 30 摊低）
  Future<double> getAchievementRate(int days) async {
    final now = DateTime.now();
    final endDate = DateTime(now.year, now.month, now.day);
    final startDate = DateTime(now.year, now.month, now.day - (days - 1));
    final recentRecords = await getRecordsInRange(startDate, endDate);

    if (recentRecords.isEmpty) return 0.0;

    final achieved = recentRecords.where((r) => r.isEnoughWater).length;
    return achieved / recentRecords.length;
  }

  /// 获取过去 30 天的达标统计
  Future<Map<String, int>> getLast30DaysStats() async {
    final now = DateTime.now();
    final endDate = DateTime(now.year, now.month, now.day);
    final startDate = DateTime(now.year, now.month, now.day - 29);
    final recentRecords = await getRecordsInRange(startDate, endDate);

    final achieved = recentRecords.where((r) => r.isEnoughWater).length;
    final notAchieved = recentRecords.where((r) => !r.isEnoughWater).length;
    final noRecord = (30 - achieved - notAchieved).clamp(0, 30);

    return {
      'achieved': achieved,
      'notAchieved': notAchieved,
      'noRecord': noRecord,
    };
  }
}
