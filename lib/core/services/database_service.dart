import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

/// 数据库服务 - 单例模式
/// 使用 SQLite 存储所有结构化数据
/// 支持版本迁移，确保数据平滑升级
class DatabaseService {
  DatabaseService._();
  
  static final DatabaseService instance = DatabaseService._();
  
  static Database? _database;
  
  /// 当前数据库版本
  ///
  /// v3：weight_records 增加 source 列（manual / healthConnect / healthKit）。
  /// 已存在库由 [_migrateV2ToV3] 补列并回填 'manual'，新建库直接建带列的表。
  static const int _currentVersion = 3;
  
  // Web 平台使用内存存储
  static final Map<String, List<Map<String, dynamic>>> _webStorage = {
    'weight_records': [],
    'sleep_records': [],
    'water_records': [],
    'meal_records': [],
    'exercise_records': [],
  };
  
  /// 检查是否为 Web 平台
  bool get isWeb => kIsWeb;
  
  /// 获取数据库实例（仅非 Web 平台）
  Future<Database> get database async {
    if (kIsWeb) {
      throw UnsupportedError('Database not supported on web. Use web-specific methods.');
    }
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }
  
  /// 初始化数据库
  Future<Database> _initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final path = join(databasesPath, 'glow_health.db');
    
    return await openDatabase(
      path,
      version: _currentVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }
  
  /// 创建数据库表
  Future<void> _onCreate(Database db, int version) async {
    // 体重记录表
    await db.execute('''
      CREATE TABLE weight_records (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL UNIQUE,
        weight REAL NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT 'manual'
      )
    ''');
    
    // 睡眠记录表（1点前睡觉打卡）
    await db.execute('''
      CREATE TABLE sleep_records (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL UNIQUE,
        is_early_sleep INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    
    // 饮水记录表（喝水超1L打卡）
    await db.execute('''
      CREATE TABLE water_records (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL UNIQUE,
        is_enough_water INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    
    // 饮食记录表
    await db.execute('''
      CREATE TABLE meal_records (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        meal_type TEXT NOT NULL,
        image_path TEXT NOT NULL,
        note TEXT,
        health_tag TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    
    // 运动记录表
    await db.execute('''
      CREATE TABLE exercise_records (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        image_path TEXT NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    
    // 创建索引以优化查询性能
    await db.execute('CREATE INDEX idx_weight_date ON weight_records(date)');
    await db.execute('CREATE INDEX idx_sleep_date ON sleep_records(date)');
    await db.execute('CREATE INDEX idx_water_date ON water_records(date)');
    await db.execute('CREATE INDEX idx_meal_date ON meal_records(date)');
    await db.execute('CREATE INDEX idx_exercise_date ON exercise_records(date)');
  }
  
  /// 数据库升级处理 - 版本迁移框架
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // 逐版本升级，确保数据平滑迁移
    for (int version = oldVersion; version < newVersion; version++) {
      switch (version) {
        case 1:
          await _migrateV1ToV2(db);
          break;
        case 2:
          await _migrateV2ToV3(db);
          break;
        // 添加更多版本迁移...
      }
    }
  }
  
  /// V1 -> V2 迁移：添加 health_tag 字段
  Future<void> _migrateV1ToV2(Database db) async {
    // 为 meal_records 添加 health_tag 字段
    await db.execute('ALTER TABLE meal_records ADD COLUMN health_tag TEXT');
  }
  
  /// V2 -> V3 迁移：weight_records 增加 source 列
  ///
  /// 存量记录全部是用户手动录入的，回填 'manual'。
  /// DEFAULT 'manual' 让以后任何没带 source 的 INSERT 也自动归为手动 ——
  /// 这是安全方向：同步逻辑绝不覆盖 manual，万一漏传只会「少同步」，
  /// 不会悄悄把用户手记的数据改掉。
  Future<void> _migrateV2ToV3(Database db) async {
    await db.execute(
      "ALTER TABLE weight_records ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'",
    );
  }
  
  // ==================== 跨平台 API ====================
  
  /// 插入数据
  Future<int> insert(
    String table,
    Map<String, dynamic> values, {
    ConflictAlgorithm conflictAlgorithm = ConflictAlgorithm.replace,
  }) async {
    if (kIsWeb) {
      final list = _webStorage[table];
      if (list != null && conflictAlgorithm == ConflictAlgorithm.abort) {
        final date = values['date'];
        final hasDateConflict = date != null &&
            (table == 'weight_records' ||
                table == 'sleep_records' ||
                table == 'water_records') &&
            list.any((row) => row['date'] == date);
        if (hasDateConflict || list.any((row) => row['id'] == values['id'])) {
          throw StateError('Unique constraint failed for $table');
        }
      }
      list?.add(Map<String, dynamic>.from(values));
      return 1;
    }
    final db = await database;
    return await db.insert(table, values, conflictAlgorithm: conflictAlgorithm);
  }
  
  /// 批量插入数据（用于数据恢复）
  Future<void> insertBatch(String table, List<Map<String, dynamic>> records) async {
    if (kIsWeb) {
      _webStorage[table]?.addAll(records.map((r) => Map<String, dynamic>.from(r)));
      return;
    }
    final db = await database;
    final batch = db.batch();
    for (final record in records) {
      batch.insert(table, record, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }
  
  /// 更新数据
  Future<int> update(String table, Map<String, dynamic> values, {String? where, List<Object?>? whereArgs}) async {
    if (kIsWeb) {
      final list = _webStorage[table];
      if (list == null) return 0;
      int count = 0;
      for (int i = 0; i < list.length; i++) {
        if (_matchWhere(list[i], where, whereArgs)) {
          list[i] = {...list[i], ...values};
          count++;
        }
      }
      return count;
    }
    final db = await database;
    return await db.update(table, values, where: where, whereArgs: whereArgs);
  }
  
  /// 删除数据
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) async {
    if (kIsWeb) {
      final list = _webStorage[table];
      if (list == null) return 0;
      final originalLength = list.length;
      list.removeWhere((item) => _matchWhere(item, where, whereArgs));
      return originalLength - list.length;
    }
    final db = await database;
    return await db.delete(table, where: where, whereArgs: whereArgs);
  }
  
  /// 清空表数据（用于数据恢复前清理）
  Future<void> clearTable(String table) async {
    if (kIsWeb) {
      _webStorage[table]?.clear();
      return;
    }
    final db = await database;
    await db.delete(table);
  }
  
  /// 清空所有数据
  Future<void> clearAllData() async {
    final tables = ['weight_records', 'sleep_records', 'water_records', 'meal_records', 'exercise_records'];
    for (final table in tables) {
      await clearTable(table);
    }
    // 清空后 VACUUM：不回收已删除行占用的页，数据库文件和备份/设备
    // 存储统计会一直停留在清空之前的大小。
    if (!kIsWeb) {
      try {
        final db = await database;
        await db.execute('VACUUM');
      } catch (_) {}
    }
  }
  
  /// 查询数据
  Future<List<Map<String, dynamic>>> query(
    String table, {
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) async {
    if (kIsWeb) {
      var list = List<Map<String, dynamic>>.from(_webStorage[table] ?? []);
      if (where != null && whereArgs != null) {
        list = list.where((item) => _matchWhere(item, where, whereArgs)).toList();
      }
      if (orderBy != null) {
        final parts = orderBy.split(' ');
        final field = parts[0];
        final desc = parts.length > 1 && parts[1].toUpperCase() == 'DESC';
        list.sort((a, b) {
          final aVal = a[field];
          final bVal = b[field];
          if (aVal is Comparable && bVal is Comparable) {
            return desc ? bVal.compareTo(aVal) : aVal.compareTo(bVal);
          }
          return 0;
        });
      }
      if (limit != null) {
        list = list.take(limit).toList();
      }
      return list;
    }
    final db = await database;
    return await db.query(table, columns: columns, where: where, whereArgs: whereArgs, orderBy: orderBy, limit: limit);
  }
  
  /// 获取所有表的记录数统计（使用 COUNT(*) 避免全表加载）
  Future<Map<String, int>> getRecordCounts() async {
    final tables = ['weight_records', 'sleep_records', 'water_records', 'meal_records', 'exercise_records'];
    final counts = <String, int>{};

    if (kIsWeb) {
      for (final table in tables) {
        counts[table] = _webStorage[table]?.length ?? 0;
      }
      return counts;
    }

    final db = await database;
    for (final table in tables) {
      counts[table] = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM $table'),
          ) ??
          0;
    }

    return counts;
  }

  /// 单表记录总数
  Future<int> countRows(String table, {String? where, List<Object?>? whereArgs}) async {
    if (kIsWeb) {
      var list = _webStorage[table] ?? const [];
      if (where != null && whereArgs != null) {
        list = list.where((item) => _matchWhere(item, where, whereArgs)).toList();
      }
      return list.length;
    }
    final db = await database;
    final sql = where == null
        ? 'SELECT COUNT(*) FROM $table'
        : 'SELECT COUNT(*) FROM $table WHERE $where';
    return Sqflite.firstIntValue(await db.rawQuery(sql, whereArgs)) ?? 0;
  }

  /// 简单的 where 条件匹配（支持 =、>=、<=、IN (...) 和 AND）
  bool _matchWhere(Map<String, dynamic> item, String? where, List<Object?>? whereArgs) {
    if (where == null || whereArgs == null) return true;
    final conditions = where.split(RegExp(r'\s+AND\s+', caseSensitive: false));
    int argIndex = 0;
    for (final rawCondition in conditions) {
      final condition = rawCondition.trim();
      final inMatch = RegExp(r'^(\w+)\s+IN\s*\(([^)]+)\)$', caseSensitive: false)
          .firstMatch(condition);
      if (inMatch != null) {
        final field = inMatch.group(1)!;
        final placeholderCount =
            inMatch.group(2)!.split(',').where((s) => s.trim() == '?').length;
        final candidates = whereArgs.sublist(argIndex, argIndex + placeholderCount);
        argIndex += placeholderCount;
        if (!candidates.contains(item[field])) return false;
        continue;
      }
      final cmpMatch = RegExp(r'^(\w+)\s*(=|>=|<=|>|<)\s*\?$').firstMatch(condition);
      if (cmpMatch != null) {
        final field = cmpMatch.group(1)!;
        final op = cmpMatch.group(2)!;
        final value = whereArgs[argIndex++];
        final actual = item[field];
        if (op == '=') {
          if (actual != value) return false;
        } else if (actual is Comparable && value is Comparable) {
          final cmp = actual.compareTo(value);
          if (op == '>=' && cmp < 0) return false;
          if (op == '<=' && cmp > 0) return false;
          if (op == '>' && cmp <= 0) return false;
          if (op == '<' && cmp >= 0) return false;
        } else {
          return false;
        }
      }
    }
    return true;
  }
  
  /// 关闭数据库连接
  Future<void> close() async {
    if (!kIsWeb && _database != null) {
      await _database!.close();
      _database = null;
    }
  }
  
  /// 获取数据库文件大小（字节）
  Future<int> getDatabaseSize() async {
    if (kIsWeb) return 0;
    
    try {
      final databasesPath = await getDatabasesPath();
      final dbPath = join(databasesPath, 'glow_health.db');
      final file = File(dbPath);
      if (await file.exists()) {
        return await file.length();
      }
    } catch (e) {
      // 忽略错误
    }
    return 0;
  }
}
