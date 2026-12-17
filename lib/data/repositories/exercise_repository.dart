import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:uuid/uuid.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/data/models/exercise_record.dart';

/// 运动记录仓库
class ExerciseRepository {
  final DatabaseService _db;
  final FileService _fileService;
  static const _tableName = 'exercise_records';
  static const Uuid _uuid = Uuid();

  ExerciseRepository({
    DatabaseService? databaseService,
    FileService? fileService,
  })  : _db = databaseService ?? DatabaseService.instance,
        _fileService = fileService ?? FileService.instance;

  /// 获取所有运动记录（按日期降序）
  Future<List<ExerciseRecord>> getAllRecords() async {
    final maps = await _db.query(_tableName, orderBy: 'date DESC');
    final records = maps.map((map) => ExerciseRecord.fromMap(map)).toList();
    records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return records;
  }

  /// 获取指定日期的运动记录
  Future<List<ExerciseRecord>> getRecordsByDate(String date) async {
    final maps = await _db.query(
      _tableName,
      where: 'date = ?',
      whereArgs: [date],
    );
    final records = maps.map((map) => ExerciseRecord.fromMap(map)).toList();
    records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return records;
  }

  /// 获取今天的运动记录
  Future<List<ExerciseRecord>> getTodayRecords() async {
    return getRecordsByDate(AppDateUtils.today);
  }

  /// 添加运动记录
  Future<ExerciseRecord> addRecord({
    required String date,
    required String imagePath,
    String? note,
  }) async {
    final now = DateTime.now();

    final newRecord = ExerciseRecord(
      id: _uuid.v4(),
      date: date,
      imagePath: imagePath,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    await _db.insert(_tableName, newRecord.toMap());
    return newRecord;
  }

  /// 更新运动记录
  Future<ExerciseRecord> updateRecord(ExerciseRecord record) async {
    final updatedRecord = record.copyWith(updatedAt: DateTime.now());
    await _db.update(
      _tableName,
      updatedRecord.toMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
    return updatedRecord;
  }

  /// 删除运动记录（同时删除关联的图片文件）
  Future<void> deleteRecord(String id) async {
    final record = await getRecordById(id);
    await deleteRecordKeepingImage(id);
    await deleteImageIfOrphaned(id, record?.imagePath ?? '');
  }

  /// 只删数据库行、保留图片文件。
  ///
  /// 给「删除后可撤销」用：调用方先保留 [ExerciseRecord] 快照，若用户点了撤销，
  /// 直接用 [restoreRecord] 写回；若用户没有撤销（撤销窗口已过），
  /// 再调用 [deleteImageIfOrphaned] 清理图片文件。
  Future<void> deleteRecordKeepingImage(String id) async {
    await _db.delete(_tableName, where: 'id = ?', whereArgs: [id]);
  }

  /// 按 id 取单条记录（不存在返回 null）。
  Future<ExerciseRecord?> getRecordById(String id) async {
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return maps.isEmpty ? null : ExerciseRecord.fromMap(maps.first);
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
  Future<void> restoreRecord(ExerciseRecord record) async {
    await _db.insert(_tableName, record.toMap());
  }

  /// 更新运动记录备注
  Future<ExerciseRecord> updateNote(String id, String? note) async {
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
    final record = ExerciseRecord.fromMap(maps.first);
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

  /// 获取日期范围内的运动记录（使用 SQL 索引查询）
  Future<List<ExerciseRecord>> getRecordsInRange(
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
    return maps.map((map) => ExerciseRecord.fromMap(map)).toList();
  }

  /// 获取记录总数
  Future<int> getRecordCount() async {
    return _db.countRows(_tableName);
  }
}
