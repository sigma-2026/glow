import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:uuid/uuid.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';
import 'package:glow_app/data/models/meal_record.dart';

/// 饮食记录仓库
class MealRepository {
  final DatabaseService _db;
  final FileService _fileService;
  static const _tableName = 'meal_records';
  static const Uuid _uuid = Uuid();

  MealRepository({
    DatabaseService? databaseService,
    FileService? fileService,
  })  : _db = databaseService ?? DatabaseService.instance,
        _fileService = fileService ?? FileService.instance;

  /// 获取所有饮食记录（按日期降序）
  Future<List<MealRecord>> getAllRecords() async {
    final maps = await _db.query(_tableName, orderBy: 'date DESC');
    final records = maps.map((map) => MealRecord.fromMap(map)).toList();
    // 按创建时间再排序
    records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return records;
  }

  /// 获取指定日期的饮食记录
  Future<List<MealRecord>> getRecordsByDate(String date) async {
    final maps = await _db.query(
      _tableName,
      where: 'date = ?',
      whereArgs: [date],
    );
    final records = maps.map((map) => MealRecord.fromMap(map)).toList();
    records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return records;
  }

  /// 获取今天的饮食记录
  Future<List<MealRecord>> getTodayRecords() async {
    return getRecordsByDate(AppDateUtils.today);
  }

  /// 添加饮食记录
  Future<MealRecord> addRecord({
    required String date,
    required MealType mealType,
    required String imagePath,
    String? note,
  }) async {
    final now = DateTime.now();

    final newRecord = MealRecord(
      id: _uuid.v4(),
      date: date,
      mealType: mealType,
      imagePath: imagePath,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    await _db.insert(_tableName, newRecord.toMap());
    return newRecord;
  }

  /// 更新饮食记录
  Future<MealRecord> updateRecord(MealRecord record) async {
    final updatedRecord = record.copyWith(updatedAt: DateTime.now());
    await _db.update(
      _tableName,
      updatedRecord.toMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
    return updatedRecord;
  }

  /// 删除饮食记录（同时删除关联的图片文件）
  Future<void> deleteRecord(String id) async {
    final record = await getRecordById(id);
    await deleteRecordKeepingImage(id);
    await deleteImageIfOrphaned(id, record?.imagePath ?? '');
  }

  /// 只删数据库行、保留图片文件。
  ///
  /// 给「删除后可撤销」用：调用方先保留 [MealRecord] 快照，若用户点了撤销，
  /// 直接用 [restoreRecord] 写回；若用户没有撤销（撤销窗口已过），
  /// 再调用 [deleteImageIfOrphaned] 清理图片文件。
  Future<void> deleteRecordKeepingImage(String id) async {
    await _db.delete(_tableName, where: 'id = ?', whereArgs: [id]);
  }

  /// 按 id 取单条记录（不存在返回 null）。
  Future<MealRecord?> getRecordById(String id) async {
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return maps.isEmpty ? null : MealRecord.fromMap(maps.first);
  }

  /// 清理已删除记录的图片文件：记录已被撤销恢复（行还在）则什么也不做。
  Future<void> deleteImageIfOrphaned(String id, String imagePath) async {
    if (kIsWeb) return;
    if (imagePath.isEmpty) return; // 文字快记 / 无图打卡没有文件
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isNotEmpty) return; // 已被恢复，文件要留着
    await _fileService.deleteImage(imagePath);
  }

  /// 把删除前的记录原样写回（含原 id 与时间戳），用于撤销删除。
  Future<void> restoreRecord(MealRecord record) async {
    await _db.insert(_tableName, record.toMap());
  }

  /// 获取日期范围内的饮食记录（使用 SQL 索引查询）
  Future<List<MealRecord>> getRecordsInRange(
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
    return maps.map((map) => MealRecord.fromMap(map)).toList();
  }

  /// 获取指定日期和餐别的记录
  Future<List<MealRecord>> getRecordsByDateAndType(
    String date,
    MealType mealType,
  ) async {
    final records = await getRecordsByDate(date);
    return records.where((r) => r.mealType == mealType).toList();
  }

  /// 获取记录总数
  Future<int> getRecordCount() async {
    return _db.countRows(_tableName);
  }

  /// 根据 id 更新饮食记录的餐别（不依赖内存中的今日数据）
  Future<MealRecord> updateMealTypeById(String id, MealType mealType) async {
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isEmpty) {
      throw StateError('Record not found');
    }

    final record = MealRecord.fromMap(maps.first);
    final updatedRecord = record.copyWith(
      mealType: mealType,
      updatedAt: DateTime.now(),
    );

    await _db.update(
      _tableName,
      updatedRecord.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );

    return updatedRecord;
  }

  /// 更新饮食记录的健康标签
  Future<MealRecord> updateHealthTag(String id, HealthTag? tag) async {
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isEmpty) {
      throw StateError('Record not found');
    }

    final record = MealRecord.fromMap(maps.first);
    final updatedRecord = record.copyWith(
      healthTag: tag,
      clearHealthTag: tag == null,
      updatedAt: DateTime.now(),
    );

    await _db.update(
      _tableName,
      updatedRecord.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );

    return updatedRecord;
  }

  /// 更新饮食记录备注
  Future<MealRecord> updateNote(String id, String? note) async {
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isEmpty) {
      throw StateError('Record not found');
    }

    final trimmed = note?.trim() ?? '';
    final record = MealRecord.fromMap(maps.first);
    final updatedRecord = record.copyWith(
      note: trimmed.isEmpty ? null : trimmed,
      clearNote: trimmed.isEmpty,
      updatedAt: DateTime.now(),
    );

    await _db.update(
      _tableName,
      updatedRecord.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );

    return updatedRecord;
  }

  /// 获取过去 30 天的零食/饮料统计
  ///
  /// 返回 {hasDays: 有记录天数, noDays: 未记录天数, trackedDays: 有任意饮食记录的天数}
  ///
  /// 注意：noDays 是「没记零食」，不等于「当天没吃零食」。
  /// 这两个概念只有在当天确实有饮食记录时才能合并推断，
  /// 所以额外返回 trackedDays，让图表不要拿「什么都没记」
  /// 当作「控制得很好」。
  Future<Map<String, int>> getLast30DaysStatsByType(MealType mealType) async {
    final now = DateTime.now();
    final endDate = DateTime(now.year, now.month, now.day);
    final startDate = DateTime(now.year, now.month, now.day - 29);

    final allRecords = await getRecordsInRange(startDate, endDate);

    // 有任意饮食记录（任意餐别）的日期集合
    final trackedDays = allRecords.map((r) => r.date).toSet();
    // 其中记了该餐别的日期
    final daysWithType =
        allRecords.where((r) => r.mealType == mealType).map((r) => r.date).toSet();

    // 统计只覆盖有记录的那些天。
    // 30 天里只有 1 天有记录时，把另外 29 天算作「未摄入」会得出 96.7%，
    // 用户一眼就会觉得这个数字在说谎。
    final tracked = trackedDays.length;
    final hasDays = daysWithType.length;
    final noDays = tracked - hasDays;

    return {
      'hasDays': hasDays,
      'noDays': noDays,
      'trackedDays': tracked,
    };
  }
}
