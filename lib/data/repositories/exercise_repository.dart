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
    // 先获取记录以获取图片路径
    final maps = await _db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    
    if (maps.isNotEmpty && !kIsWeb) {
      final record = ExerciseRecord.fromMap(maps.first);
      // 删除图片文件
      await _fileService.deleteImage(record.imagePath);
    }
    
    // 删除数据库记录
    await _db.delete(_tableName, where: 'id = ?', whereArgs: [id]);
  }

  /// 获取日期范围内的运动记录
  Future<List<ExerciseRecord>> getRecordsInRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    final startStr = AppDateUtils.dateToString(startDate);
    final endStr = AppDateUtils.dateToString(endDate);
    
    final allRecords = await getAllRecords();
    return allRecords
        .where((r) => r.date.compareTo(startStr) >= 0 && r.date.compareTo(endStr) <= 0)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// 获取记录总数
  Future<int> getRecordCount() async {
    final records = await getAllRecords();
    return records.length;
  }
}
