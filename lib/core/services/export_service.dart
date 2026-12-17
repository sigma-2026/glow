import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as old_excel;
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import 'package:intl/intl.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/services/background_task_service.dart';
import 'package:glow_app/core/utils/weight_unit.dart';

/// 导出格式
///
/// 展示名跟随语言；`extension` 是文件后缀，与语言无关。
enum ExportFormat {
  zip('zip'),
  excel('xlsx');

  final String extension;

  const ExportFormat(this.extension);

  String get label => switch (this) {
        ExportFormat.zip => AppLocales.current.exportZipLabel,
        ExportFormat.excel => AppLocales.current.exportExcelLabel,
      };

  String get description => switch (this) {
        ExportFormat.zip => AppLocales.current.exportZipDescription,
        ExportFormat.excel => AppLocales.current.exportExcelDescription,
      };
}

/// ZIP 导出参数
class _ZipExportParams {
  final Map<String, dynamic> exportData;
  final List<_ImageFileData> imageFiles;
  final String outputPath;
  
  _ZipExportParams({
    required this.exportData,
    required this.imageFiles,
    required this.outputPath,
  });
}

/// 图片文件数据
class _ImageFileData {
  final String relativePath;
  final Uint8List bytes;
  
  _ImageFileData({
    required this.relativePath,
    required this.bytes,
  });
}

/// ZIP 导入参数
class _ZipImportParams {
  final Uint8List zipBytes;
  
  _ZipImportParams(this.zipBytes);
}

/// Isolate 内校验错误码（回到主 Isolate 再映射为当前语言文案，避免后台 Isolate 找不到 AppLocales）
enum _IsolateErrorCode {
  zipEncodeFailed,
  zipNoData,
  zipNotOurs,
  zipDamaged,
  excelParseFailed,
}

/// ZIP 导入结果
class _ZipImportResult {
  final bool success;
  final _IsolateErrorCode? errorCode;
  final Map<String, dynamic>? data;
  final List<_ImageFileData> imageFiles;

  _ZipImportResult({
    required this.success,
    this.errorCode,
    this.data,
    this.imageFiles = const [],
  });
}

/// Excel 导出参数（纯可跨 Isolate 传递的数据 + 已本地化的表头/单元格文案）
class _ExcelExportParams {
  final List<String> sortedDates;
  final Map<String, Map<String, dynamic>> weightByDate;
  final Map<String, Map<String, dynamic>> sleepByDate;
  final Map<String, Map<String, dynamic>> waterByDate;
  final Map<String, List<Map<String, dynamic>>> mealsByDate;
  final Map<String, List<Map<String, dynamic>>> exercisesByDate;
  final Map<String, Uint8List> imageBytesByPath;
  final String sheetName;
  final List<String> headers;
  final String cellRecorded;
  final String cellWaterOk;
  final String cellWaterLow;
  final String cellSleepEarly;
  final String cellSleepLate;
  final String outputPath;
  final bool isPoundUnit;

  _ExcelExportParams({
    required this.sortedDates,
    required this.weightByDate,
    required this.sleepByDate,
    required this.waterByDate,
    required this.mealsByDate,
    required this.exercisesByDate,
    required this.imageBytesByPath,
    required this.sheetName,
    required this.headers,
    required this.cellRecorded,
    required this.cellWaterOk,
    required this.cellWaterLow,
    required this.cellSleepEarly,
    required this.cellSleepLate,
    required this.outputPath,
    required this.isPoundUnit,
  });
}

/// Excel 导入参数
class _ExcelImportParams {
  final Uint8List excelBytes;

  _ExcelImportParams(this.excelBytes);
}

/// Excel 导入结果
class _ExcelImportResult {
  final bool success;
  final _IsolateErrorCode? errorCode;
  final String? errorDetail;
  final List<Map<String, dynamic>> weightRecords;
  final List<Map<String, dynamic>> sleepRecords;
  final List<Map<String, dynamic>> waterRecords;
  final List<Map<String, dynamic>> mealRecords;
  final List<Map<String, dynamic>> exerciseRecords;

  _ExcelImportResult({
    required this.success,
    this.errorCode,
    this.errorDetail,
    this.weightRecords = const [],
    this.sleepRecords = const [],
    this.waterRecords = const [],
    this.mealRecords = const [],
    this.exerciseRecords = const [],
  });
}

/// 数据导出/导入服务
/// 支持 ZIP 和 Excel 两种格式，使用 Isolate 优化性能
class ExportService {
  ExportService._();
  
  static final ExportService instance = ExportService._();
  
  /// 当前数据格式版本
  static const String _dataVersion = '1.0.0';
  
  // ================== Isolate 处理函数 ==================
  
  /// 在 Isolate 中执行 ZIP 编码
  static String _encodeZipInIsolate(_ZipExportParams params) {
    // 创建归档
    final archive = Archive();
    
    // 转换为 JSON
    final jsonString = const JsonEncoder.withIndent('  ').convert(params.exportData);
    
    // 添加 data.json 到归档
    final jsonBytes = utf8.encode(jsonString);
    archive.addFile(ArchiveFile('data.json', jsonBytes.length, jsonBytes));
    
    // 添加所有图片到归档
    for (final imageFile in params.imageFiles) {
      archive.addFile(ArchiveFile(
        imageFile.relativePath,
        imageFile.bytes.length,
        imageFile.bytes,
      ));
    }
    
    // 编码为 ZIP
    final zipData = ZipEncoder().encode(archive);

    if (zipData == null) {
      throw StateError(_IsolateErrorCode.zipEncodeFailed.name);
    }

    // 保存 ZIP 文件
    final zipFile = File(params.outputPath);
    zipFile.writeAsBytesSync(zipData);

    return params.outputPath;
  }

  /// 在 Isolate 中解码 ZIP
  static _ZipImportResult _decodeZipInIsolate(_ZipImportParams params) {
    try {
      // 解压 ZIP
      final archive = ZipDecoder().decodeBytes(params.zipBytes);

      // 查找 data.json
      ArchiveFile? dataFile;
      final imageFiles = <_ImageFileData>[];

      for (final file in archive) {
        if (file.name == 'data.json') {
          dataFile = file;
        } else if (file.name.startsWith('images/') && file.isFile) {
          imageFiles.add(_ImageFileData(
            relativePath: file.name,
            bytes: Uint8List.fromList(file.content as List<int>),
          ));
        }
      }

      if (dataFile == null) {
        return _ZipImportResult(
          success: false,
          errorCode: _IsolateErrorCode.zipNoData,
        );
      }

      // 解析 JSON
      final jsonString = utf8.decode(dataFile.content as List<int>);
      final Map<String, dynamic> exportData = json.decode(jsonString);

      // 验证数据格式（兼容旧版 sigma_body）
      final appName = exportData['appName'];
      if (appName != 'glow_app' && appName != 'sigma_body') {
        return _ZipImportResult(
          success: false,
          errorCode: _IsolateErrorCode.zipNotOurs,
        );
      }

      return _ZipImportResult(
        success: true,
        data: exportData,
        imageFiles: imageFiles,
      );
    } catch (e) {
      debugPrint('ZIP 解析失败：$e');
      return _ZipImportResult(
        success: false,
        errorCode: _IsolateErrorCode.zipDamaged,
      );
    }
  }
  
  /// 在 Isolate 中解析 Excel
  static _ExcelImportResult _parseExcelInIsolate(_ExcelImportParams params) {
    try {
      final excel = old_excel.Excel.decodeBytes(params.excelBytes);
      
      final weightRecords = <Map<String, dynamic>>[];
      final sleepRecords = <Map<String, dynamic>>[];
      final waterRecords = <Map<String, dynamic>>[];
      final mealRecords = <Map<String, dynamic>>[];
      final exerciseRecords = <Map<String, dynamic>>[];
      
      final now = DateTime.now().toIso8601String();
      final baseTimestamp = DateTime.now().microsecondsSinceEpoch;

      // ---- 先尝试「本 App 自己导出的单表格式」 ----
      //
      // 导出侧写的是单张本地化表（健康记录 / Health records / …），
      // 而下面五个分支只认旧版中文多表。如果不先走这条分支，
      // 用户导入自己刚导出的 .xlsx 会得到 0 条却提示成功 ——
      // 这是最伤信任的一类问题，必须先于旧格式判断。
      final ownFormat = _parseOwnSingleSheetExcel(
        excel,
        now: now,
        baseTimestamp: baseTimestamp,
      );
      if (ownFormat != null) return ownFormat;

      // 导入体重记录
      if (excel.tables.containsKey('体重记录')) {
        final sheet = excel.tables['体重记录']!;
        for (int i = 1; i < sheet.maxRows; i++) {
          final row = sheet.row(i);
          if (row.isEmpty || row[0]?.value == null) continue;
          
          final date = row[0]?.value?.toString() ?? '';
          final weight = _parseDoubleStatic(row[1]?.value);
          
          if (date.isNotEmpty && weight != null && weight > 0) {
            weightRecords.add({
              'id': 'excel_weight_${baseTimestamp}_$i',
              'date': date,
              'weight': weight,
              'created_at': now,
              'updated_at': now,
              // Excel 表里没有来源列，导入的都应视为手动记录
              'source': 'manual',
            });
          }
        }
      }
      
      // 导入睡眠记录
      if (excel.tables.containsKey('睡眠记录')) {
        final sheet = excel.tables['睡眠记录']!;
        for (int i = 1; i < sheet.maxRows; i++) {
          final row = sheet.row(i);
          if (row.isEmpty || row[0]?.value == null) continue;
          
          final date = row[0]?.value?.toString() ?? '';
          final isEarly = row[1]?.value?.toString() == '是';
          
          if (date.isNotEmpty) {
            sleepRecords.add({
              'id': 'excel_sleep_${baseTimestamp}_$i',
              'date': date,
              'is_early_sleep': isEarly ? 1 : 0,
              'created_at': now,
              'updated_at': now,
            });
          }
        }
      }
      
      // 导入饮水记录
      //
      // 注意：这里是旧版「多 sheet」Excel 格式的解析分支，
      // 中文 sheet 名与「是」是**数据契约**（读取历史备份文件），
      // 不是 UI 文案，因此不参与多语言。导出侧已改为单表本地化格式，
      // 新导出的文件由更上面的解析路径处理。
      if (excel.tables.containsKey('饮水记录')) {
        final sheet = excel.tables['饮水记录']!;
        for (int i = 1; i < sheet.maxRows; i++) {
          final row = sheet.row(i);
          if (row.isEmpty || row[0]?.value == null) continue;
          
          final date = row[0]?.value?.toString() ?? '';
          final isEnough = row[1]?.value?.toString() == '是';
          
          if (date.isNotEmpty) {
            waterRecords.add({
              'id': 'excel_water_${baseTimestamp}_$i',
              'date': date,
              'is_enough_water': isEnough ? 1 : 0,
              'created_at': now,
              'updated_at': now,
            });
          }
        }
      }
      
      // 导入饮食记录
      if (excel.tables.containsKey('饮食记录')) {
        final sheet = excel.tables['饮食记录']!;
        const mealTypeMap = {
          '早餐': 'breakfast',
          '午餐': 'lunch',
          '晚餐': 'dinner',
          '零食': 'snack',
          '饮料': 'beverage',
        };
        
        for (int i = 1; i < sheet.maxRows; i++) {
          final row = sheet.row(i);
          if (row.isEmpty || row[0]?.value == null) continue;
          
          final date = row[0]?.value?.toString() ?? '';
          final mealTypeStr = row[1]?.value?.toString() ?? '';
          final mealType = mealTypeMap[mealTypeStr] ?? 'breakfast';
          final imagePath = row[2]?.value?.toString() ?? '';
          
          if (date.isNotEmpty) {
            mealRecords.add({
              'id': 'excel_meal_${baseTimestamp}_$i',
              'date': date,
              'meal_type': mealType,
              'image_path': imagePath,
              'created_at': now,
              'updated_at': now,
            });
          }
        }
      }
      
      // 导入运动记录
      if (excel.tables.containsKey('运动记录')) {
        final sheet = excel.tables['运动记录']!;
        for (int i = 1; i < sheet.maxRows; i++) {
          final row = sheet.row(i);
          if (row.isEmpty || row[0]?.value == null) continue;
          
          final date = row[0]?.value?.toString() ?? '';
          final imagePath = row[1]?.value?.toString() ?? '';
          
          if (date.isNotEmpty) {
            exerciseRecords.add({
              'id': 'excel_exercise_${baseTimestamp}_$i',
              'date': date,
              'image_path': imagePath,
              'created_at': now,
              'updated_at': now,
            });
          }
        }
      }
      
      return _ExcelImportResult(
        success: true,
        weightRecords: weightRecords,
        sleepRecords: sleepRecords,
        waterRecords: waterRecords,
        mealRecords: mealRecords,
        exerciseRecords: exerciseRecords,
      );
    } catch (e) {
      return _ExcelImportResult(
        success: false,
        errorCode: _IsolateErrorCode.excelParseFailed,
        errorDetail: e.toString(),
      );
    }
  }
  
  /// 解析「本 App 自己导出的单表 Excel」。
  ///
  /// 导出侧（exportToExcel）的固定布局：
  ///
  /// | 列 | 1    | 2      | 3        | 4    | 5    | 6     | 7        | 8      | 9    | 10    |
  /// |----|------|--------|----------|------|------|-------|----------|--------|------|-------|
  /// |    | 日期 | 体重   | 早餐     | 午餐 | 晚餐 | 零食  | 饮料     | 运动   | 喝水 | 睡觉  |
  ///
  /// 同一天有多条饮食/运动时，日期只写在第一行，后续行留空 ——
  /// 所以解析时要「记住上一个日期」，不能要求每行都有日期。
  ///
  /// 照片：xlsx 里图片是浮动锚点，`excel` 包读不到图片单元格的文本。
  /// 因此从 Excel 恢复的记录一律是「无图记录」（image_path 为空），
  /// 绝不指向不存在的文件。完整备份（含照片）走 ZIP，Excel 的定位
  /// 是「在电脑上查看/分析」，这一点也写在导出对话框的说明里。
  ///
  /// 返回 null 表示「这个工作簿不是我导出的格式」，交给旧版中文多表逻辑。
  static _ExcelImportResult? _parseOwnSingleSheetExcel(
    old_excel.Excel excel, {
    required String now,
    required int baseTimestamp,
  }) {
    // 旧版多表：只要命中任何一个中文表名，就不是自有格式
    const legacySheets = ['体重记录', '睡眠记录', '饮水记录', '饮食记录', '运动记录'];
    if (legacySheets.any(excel.tables.containsKey)) return null;

    if (excel.tables.isEmpty) return null;

    final sheet = excel.tables.values.first;

    // 结构判定：至少 10 列，且前几行里有一行长得像我们的表头。
    // 只认「第 1 列像日期」还不够——空表也可能误判，所以要求
    // 表头行的列数够 + 数据行至少有 2 行符合日期格式。
    if (sheet.maxColumns < 10) return null;

    bool looksLikeDate(String s) =>
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);

    int dateLikeRows = 0;
    for (int i = 1; i < sheet.maxRows; i++) {
      final v = sheet.row(i).isNotEmpty ? sheet.row(i)[0]?.value : null;
      if (v != null && looksLikeDate(v.toString().trim())) dateLikeRows++;
    }
    // 即使只记了 1 天也要允许重新导入
    if (dateLikeRows < 1) return null;

    // 检测体重表头是否标注了 lb 单位（默认按 kg 处理）
    final weightHeader = sheet.maxRows > 0 && sheet.row(0).length > 1
        ? (sheet.row(0)[1]?.value?.toString().toLowerCase() ?? '')
        : '';
    final isPoundHeader = RegExp(r'\blb\b').hasMatch(weightHeader) ||
        weightHeader.contains('(lb)') ||
        weightHeader.contains('（lb）');

    final weightRecords = <Map<String, dynamic>>[];
    final sleepRecords = <Map<String, dynamic>>[];
    final waterRecords = <Map<String, dynamic>>[];
    final mealRecords = <Map<String, dynamic>>[];
    final exerciseRecords = <Map<String, dynamic>>[];

    // 列固定顺序，与导出侧一致
    const mealTypeByColumn = {
      2: 'breakfast',
      3: 'lunch',
      4: 'dinner',
      5: 'snack',
      6: 'beverage',
    };

    String currentDate = '';
    int seq = 0;

    for (int i = 0; i < sheet.maxRows; i++) {
      final row = sheet.row(i);
      if (row.isEmpty) continue;

      String cell(int idx) {
        if (idx >= row.length) return '';
        final v = row[idx]?.value;
        return v == null ? '' : v.toString().trim();
      }

      final rawDate = cell(0);
      if (looksLikeDate(rawDate)) currentDate = rawDate;
      // 没有日期、也没有延续日期的行（表头、空行）跳过
      if (currentDate.isEmpty) continue;
      // 表头行：日期列不是日期，且是第 0 行
      if (i == 0 && !looksLikeDate(rawDate)) continue;

      // 体重：只在该日期还没有体重记录时写入（同一天多行只取第一条）
      final weightText = cell(1);
      final parsedWeight = _parseDoubleStatic(weightText);
      if (parsedWeight != null && parsedWeight > 0 &&
          !weightRecords.any((r) => r['date'] == currentDate)) {
        final weightKg = isPoundHeader
            ? WeightUnit.lb.toKg(parsedWeight)
            : parsedWeight;
        weightRecords.add({
          'id': 'excel_weight_${baseTimestamp}_${seq++}',
          'date': currentDate,
          'weight': double.parse(weightKg.toStringAsFixed(2)),
          'created_at': now,
          'updated_at': now,
          'source': 'manual',
        });
      }

      // 饮食：3-7 列各代表一个餐别；单元格有内容就说明当天该餐别记过。
      // 照片在导出时是浮动图片（读不到文本），有图时单元格可能为空，
      // 但导出侧对有图条目**不写** exportCellRecorded —— 所以这里
      // 只有文本记录能被 Excel 还原，这是 Excel 作为「查看用」格式的
      // 已知边界，ZIP 才是完整备份。
      for (final entry in mealTypeByColumn.entries) {
        final text = cell(entry.key);
        if (text.isEmpty) continue;
        // 同一天同一餐别只还原一条（Excel 不表达多条）
        final already = mealRecords.any((r) =>
            r['date'] == currentDate && r['meal_type'] == entry.value);
        if (already) continue;
        mealRecords.add({
          'id': 'excel_meal_${baseTimestamp}_${seq++}',
          'date': currentDate,
          'meal_type': entry.value,
          'image_path': '',
          'note': null,
          'created_at': now,
          'updated_at': now,
        });
      }

      // 运动：第 8 列
      final exerciseText = cell(7);
      if (exerciseText.isNotEmpty) {
        final already = exerciseRecords.any((r) => r['date'] == currentDate);
        if (!already) {
          exerciseRecords.add({
            'id': 'excel_exercise_${baseTimestamp}_${seq++}',
            'date': currentDate,
            'image_path': '',
            'note': null,
            'created_at': now,
            'updated_at': now,
          });
        }
      }

      // 喝水：第 9 列。「✓ 达标 / ✓ Enough」都表示当天记过，
      // 单元格里的措辞随导出语言变化，所以只判断「非空」。
      final waterText = cell(8);
      if (waterText.isNotEmpty &&
          !waterRecords.any((r) => r['date'] == currentDate)) {
        // 旧版中文表用「是/否」；自有格式只有「达标 / 未达标」两种。
        final low = waterText.toLowerCase();
        final notEnough = low.contains('not') ||
            low.contains('未') ||
            low.contains('✗');
        waterRecords.add({
          'id': 'excel_water_${baseTimestamp}_${seq++}',
          'date': currentDate,
          'is_enough_water': notEnough ? 0 : 1,
          'created_at': now,
          'updated_at': now,
        });
      }

      // 睡觉：第 10 列，同上
      final sleepText = cell(9);
      if (sleepText.isNotEmpty &&
          !sleepRecords.any((r) => r['date'] == currentDate)) {
        final low = sleepText.toLowerCase();
        final late = low.contains('late') ||
            low.contains('晚') ||
            low.contains('✗');
        sleepRecords.add({
          'id': 'excel_sleep_${baseTimestamp}_${seq++}',
          'date': currentDate,
          'is_early_sleep': late ? 0 : 1,
          'created_at': now,
          'updated_at': now,
        });
      }
    }

    return _ExcelImportResult(
      success: true,
      weightRecords: weightRecords,
      sleepRecords: sleepRecords,
      waterRecords: waterRecords,
      mealRecords: mealRecords,
      exerciseRecords: exerciseRecords,
    );
  }

  /// 在 Isolate 中构建 Syncfusion Excel 工作簿并写盘（不阻塞主线程）
  static String _buildExcelInIsolate(_ExcelExportParams params) {
    final workbook = xlsio.Workbook();
    final sheet = workbook.worksheets[0];
    sheet.name = params.sheetName;

    sheet.getRangeByIndex(1, 1).columnWidth = 15;
    sheet.getRangeByIndex(1, 2).columnWidth = 12;
    sheet.getRangeByIndex(1, 3).columnWidth = 18;
    sheet.getRangeByIndex(1, 4).columnWidth = 18;
    sheet.getRangeByIndex(1, 5).columnWidth = 18;
    sheet.getRangeByIndex(1, 6).columnWidth = 18;
    sheet.getRangeByIndex(1, 7).columnWidth = 18;
    sheet.getRangeByIndex(1, 8).columnWidth = 18;
    sheet.getRangeByIndex(1, 9).columnWidth = 12;
    sheet.getRangeByIndex(1, 10).columnWidth = 12;

    final headerStyle = workbook.styles.add('headerStyle');
    headerStyle.bold = true;
    headerStyle.fontSize = 12;
    headerStyle.fontColor = '#FFFFFF';
    headerStyle.backColor = '#4A90D9';
    headerStyle.hAlign = xlsio.HAlignType.center;
    headerStyle.vAlign = xlsio.VAlignType.center;

    final dataStyle = workbook.styles.add('dataStyle');
    dataStyle.hAlign = xlsio.HAlignType.center;
    dataStyle.vAlign = xlsio.VAlignType.center;

    for (int col = 0; col < params.headers.length; col++) {
      final cell = sheet.getRangeByIndex(1, col + 1);
      cell.setText(params.headers[col]);
      cell.cellStyle = headerStyle;
    }
    sheet.getRangeByIndex(1, 1).rowHeight = 25;

    const mealTypeMap = {
      'breakfast': 3,
      'lunch': 4,
      'dinner': 5,
      'snack': 6,
      'beverage': 7,
    };
    const imageHeight = 80.0;

    int rowIndex = 2;
    for (final date in params.sortedDates) {
      final meals = params.mealsByDate[date] ?? const [];
      final exercises = params.exercisesByDate[date] ?? const [];

      final mealCounts = <String, int>{};
      for (final meal in meals) {
        final type = meal['meal_type']?.toString() ?? 'snack';
        mealCounts[type] = (mealCounts[type] ?? 0) + 1;
      }
      final maxMealCount = mealCounts.values.fold(0, (a, b) => a > b ? a : b);
      final rowsNeeded = [1, maxMealCount, exercises.length].reduce((a, b) => a > b ? a : b);

      final hasImages = meals.any((m) => (m['image_path']?.toString() ?? '').isNotEmpty) ||
          exercises.any((e) => (e['image_path']?.toString() ?? '').isNotEmpty);
      final rowHeight = hasImages ? imageHeight + 10 : 25.0;

      for (int i = 0; i < rowsNeeded; i++) {
        sheet.getRangeByIndex(rowIndex + i, 1).rowHeight = rowHeight;
      }

      final dateCell = sheet.getRangeByIndex(rowIndex, 1);
      dateCell.setText(date);
      dateCell.cellStyle = dataStyle;

      final weight = params.weightByDate[date];
      if (weight != null) {
        final weightCell = sheet.getRangeByIndex(rowIndex, 2);
        final rawKg = (weight['weight'] as num?)?.toDouble();
        if (rawKg != null) {
          final display = params.isPoundUnit
              ? WeightUnit.lb.fromKg(rawKg)
              : rawKg;
          weightCell.setNumber(display);
        }
        weightCell.cellStyle = dataStyle;
      }

      final mealsByType = <String, List<Map<String, dynamic>>>{};
      for (final meal in meals) {
        final type = meal['meal_type']?.toString() ?? 'snack';
        mealsByType.putIfAbsent(type, () => []).add(meal);
      }

      for (final entry in mealsByType.entries) {
        final colIndex = mealTypeMap[entry.key] ?? 6;
        for (int i = 0; i < entry.value.length; i++) {
          final meal = entry.value[i];
          final imagePath = meal['image_path']?.toString() ?? '';
          final cell = sheet.getRangeByIndex(rowIndex + i, colIndex);
          final imageBytes = imagePath.isNotEmpty ? params.imageBytesByPath[imagePath] : null;
          if (imageBytes != null) {
            try {
              final picture = sheet.pictures.addStream(rowIndex + i, colIndex, imageBytes);
              picture.height = imageHeight.toInt();
              picture.width = 100;
            } catch (_) {
              cell.setText(path.basename(imagePath));
              cell.cellStyle = dataStyle;
            }
          } else if (imagePath.isNotEmpty) {
            cell.setText(path.basename(imagePath));
            cell.cellStyle = dataStyle;
          } else {
            cell.setText(params.cellRecorded);
            cell.cellStyle = dataStyle;
          }
        }
      }

      for (int i = 0; i < exercises.length; i++) {
        final exercise = exercises[i];
        final imagePath = exercise['image_path']?.toString() ?? '';
        final cell = sheet.getRangeByIndex(rowIndex + i, 8);
        final imageBytes = imagePath.isNotEmpty ? params.imageBytesByPath[imagePath] : null;
        if (imageBytes != null) {
          try {
            final picture = sheet.pictures.addStream(rowIndex + i, 8, imageBytes);
            picture.height = imageHeight.toInt();
            picture.width = 100;
          } catch (_) {
            cell.setText(path.basename(imagePath));
            cell.cellStyle = dataStyle;
          }
        } else if (imagePath.isNotEmpty) {
          cell.setText(path.basename(imagePath));
          cell.cellStyle = dataStyle;
        } else {
          cell.setText(params.cellRecorded);
          cell.cellStyle = dataStyle;
        }
      }

      final water = params.waterByDate[date];
      if (water != null) {
        final waterCell = sheet.getRangeByIndex(rowIndex, 9);
        final isEnough = water['is_enough_water'] == 1;
        waterCell.setText(isEnough ? params.cellWaterOk : params.cellWaterLow);
        waterCell.cellStyle = dataStyle;
      }

      final sleep = params.sleepByDate[date];
      if (sleep != null) {
        final sleepCell = sheet.getRangeByIndex(rowIndex, 10);
        final isEarly = sleep['is_early_sleep'] == 1;
        sleepCell.setText(isEarly ? params.cellSleepEarly : params.cellSleepLate);
        sleepCell.cellStyle = dataStyle;
      }

      rowIndex += rowsNeeded;
    }

    final fileBytes = workbook.saveAsStream();
    workbook.dispose();
    File(params.outputPath).writeAsBytesSync(fileBytes);
    return params.outputPath;
  }

  static double? _parseDoubleStatic(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return double.tryParse(value.toString());
  }
  
  // ================== 导出功能 ==================
  
  /// 导出所有数据为 ZIP 格式（后台执行）
  Future<String> exportToZip() async {
    final taskId = 'export_zip_${DateTime.now().millisecondsSinceEpoch}';
    
    return await BackgroundTaskService.instance.runInBackground(
      taskId: taskId,
      title: AppLocales.current.exportTaskZip,
      description: AppLocales.current.exportTaskZipDesc,
      task: () async {
        await PreferencesService.instance.init();
        final db = await DatabaseService.instance.database;

        // 并行获取所有数据（性能优化）
        //
        // user_preferences 是「完整备份」不可缺的一块：用户名、三个目标、
        // 主题、语言、健康同步开关与 ignored 日期、以及整个花园
        // （garden_state 就存在这张表里）。少了它，换机导入后
        // 记录都在、罗勒和设置却全丢——用户会认为备份是坏的。
        final results = await Future.wait([
          db.query('weight_records'),
          db.query('sleep_records'),
          db.query('water_records'),
          db.query('meal_records'),
          db.query('exercise_records'),
          db.query('user_preferences'),
        ]);

        final weightRecords = results[0];
        final sleepRecords = results[1];
        final waterRecords = results[2];
        final mealRecords = results[3];
        final exerciseRecords = results[4];
        final preferences = results[5];

        // 构建导出数据结构
        final exportData = {
          'exportTime': DateTime.now().toIso8601String(),
          'version': _dataVersion,
          'appName': 'glow_app',
          'data': {
            'weightRecords': weightRecords,
            'sleepRecords': sleepRecords,
            'waterRecords': waterRecords,
            'mealRecords': mealRecords,
            'exerciseRecords': exerciseRecords,
            // 旧版本备份没有这个键；导入端把它当可选字段处理，
            // 所以老文件仍能正常恢复。
            'preferences': preferences,
          },
        };
        
        // 读取所有图片文件
        final imageFiles = <_ImageFileData>[];
        final imagesDir = await FileService.instance.imagesDirectory;
        
        if (await imagesDir.exists()) {
          await for (final entity in imagesDir.list(recursive: true)) {
            if (entity is File) {
              final relativePath = path.relative(entity.path, from: path.dirname(imagesDir.path));
              final fileBytes = await entity.readAsBytes();
              imageFiles.add(_ImageFileData(
                relativePath: relativePath,
                bytes: fileBytes,
              ));
            }
          }
        }
        
        // 生成输出路径（清洗用户名中的斜杠/非法字符）
        final tempDir = await getTemporaryDirectory();
        final zipPath = path.join(
          tempDir.path,
          AppLocales.current.exportBackupFileName(_fileNameStamp()),
        );

        // 在 Isolate 中执行 ZIP 编码（CPU 密集型）
        final String resultPath;
        try {
          resultPath = await compute(
            _encodeZipInIsolate,
            _ZipExportParams(
              exportData: exportData,
              imageFiles: imageFiles,
              outputPath: zipPath,
            ),
          );
        } catch (e) {
          throw _ImportFailedException(AppLocales.current.exportCreateZipFailed);
        }

        // 这里只负责生成文件；「是否真的备份成功」由调用方按
        // 分享结果 / 保存结果判断后再调用 markBackedUp。
        return resultPath;
      },
    );
  }
  
  /// 导出所有数据为 Excel 格式（后台执行）
  /// 所有数据合并到一个表，按日期排列，图片嵌入单元格
  Future<String> exportToExcel() async {
    final taskId = 'export_excel_${DateTime.now().millisecondsSinceEpoch}';
    
    return await BackgroundTaskService.instance.runInBackground(
      taskId: taskId,
      title: AppLocales.current.exportTaskExcel,
      description: AppLocales.current.exportTaskExcelDesc,
      task: () async {
        await PreferencesService.instance.init();
        final db = await DatabaseService.instance.database;

        // 获取所有数据
        final weightRecords = await db.query('weight_records', orderBy: 'date ASC');
        final sleepRecords = await db.query('sleep_records', orderBy: 'date ASC');
        final waterRecords = await db.query('water_records', orderBy: 'date ASC');
        final mealRecords = await db.query('meal_records', orderBy: 'date ASC');
        final exerciseRecords = await db.query('exercise_records', orderBy: 'date ASC');

        // 收集所有日期
        final allDates = <String>{};
        for (final r in weightRecords) allDates.add(r['date']?.toString() ?? '');
        for (final r in sleepRecords) allDates.add(r['date']?.toString() ?? '');
        for (final r in waterRecords) allDates.add(r['date']?.toString() ?? '');
        for (final r in mealRecords) allDates.add(r['date']?.toString() ?? '');
        for (final r in exerciseRecords) allDates.add(r['date']?.toString() ?? '');
        allDates.remove('');

        // 按日期排序（降序，最新的在前）
        final sortedDates = allDates.toList()..sort((a, b) => b.compareTo(a));

        final weightByDate = <String, Map<String, dynamic>>{};
        final sleepByDate = <String, Map<String, dynamic>>{};
        final waterByDate = <String, Map<String, dynamic>>{};
        final mealsByDate = <String, List<Map<String, dynamic>>>{};
        final exercisesByDate = <String, List<Map<String, dynamic>>>{};

        for (final r in weightRecords) {
          final date = r['date']?.toString() ?? '';
          if (date.isNotEmpty) weightByDate[date] = r;
        }
        for (final r in sleepRecords) {
          final date = r['date']?.toString() ?? '';
          if (date.isNotEmpty) sleepByDate[date] = r;
        }
        for (final r in waterRecords) {
          final date = r['date']?.toString() ?? '';
          if (date.isNotEmpty) waterByDate[date] = r;
        }
        for (final r in mealRecords) {
          final date = r['date']?.toString() ?? '';
          if (date.isNotEmpty) {
            mealsByDate.putIfAbsent(date, () => []).add(r);
          }
        }
        for (final r in exerciseRecords) {
          final date = r['date']?.toString() ?? '';
          if (date.isNotEmpty) {
            exercisesByDate.putIfAbsent(date, () => []).add(r);
          }
        }

        // 预读取引用的图片字节，供后台 Isolate 构建 Excel 时嵌入
        final imageBytesByPath = <String, Uint8List>{};
        Future<void> cacheImage(String relPath) async {
          if (relPath.isEmpty || imageBytesByPath.containsKey(relPath)) return;
          try {
            final fullPath = await FileService.instance.getFullPath(relPath);
            final file = File(fullPath);
            if (await file.exists()) {
              imageBytesByPath[relPath] = await file.readAsBytes();
            }
          } catch (_) {}
        }

        for (final r in mealRecords) {
          await cacheImage(r['image_path']?.toString() ?? '');
        }
        for (final r in exerciseRecords) {
          await cacheImage(r['image_path']?.toString() ?? '');
        }

        final l10n = AppLocales.current;
        final unit = PreferencesService.instance.getWeightUnit();
        final weightHeader = unit == WeightUnit.lb
            ? l10n.exportHeaderWeight
                .replaceAll('kg', 'lb')
                .replaceAll('KG', 'LB')
            : l10n.exportHeaderWeight;
        final resolvedWeightHeader = weightHeader.contains(unit.symbol)
            ? weightHeader
            : '$weightHeader (${unit.symbol})';

        final tempDir = await getTemporaryDirectory();
        final excelPath = path.join(
            tempDir.path, l10n.exportSpreadsheetFileName(_fileNameStamp()));

        return await compute(
          _buildExcelInIsolate,
          _ExcelExportParams(
            sortedDates: sortedDates,
            weightByDate: weightByDate,
            sleepByDate: sleepByDate,
            waterByDate: waterByDate,
            mealsByDate: mealsByDate,
            exercisesByDate: exercisesByDate,
            imageBytesByPath: imageBytesByPath,
            sheetName: l10n.exportSheetName,
            headers: [
              l10n.exportHeaderDate,
              resolvedWeightHeader,
              l10n.exportHeaderBreakfast,
              l10n.exportHeaderLunch,
              l10n.exportHeaderDinner,
              l10n.exportHeaderSnack,
              l10n.exportHeaderBeverage,
              l10n.exportHeaderExercise,
              l10n.exportHeaderWater,
              l10n.exportHeaderSleep,
            ],
            cellRecorded: l10n.exportCellRecorded,
            cellWaterOk: l10n.exportCellWaterOk,
            cellWaterLow: l10n.exportCellWaterLow,
            cellSleepEarly: l10n.exportCellSleepEarly,
            cellSleepLate: l10n.exportCellSleepLate,
            outputPath: excelPath,
            isPoundUnit: unit == WeightUnit.lb,
          ),
        );
      },
    );
  }
  
  static String _fileNameStamp() =>
      DateFormat('yyyy-MM-dd-HHmm').format(DateTime.now());

  Future<String> _exportToFile(ExportFormat format) async {
    switch (format) {
      case ExportFormat.zip:
        return exportToZip();
      case ExportFormat.excel:
        return exportToExcel();
    }
  }

  String _subjectFor(ExportFormat format) => switch (format) {
        ExportFormat.zip => AppLocales.current.exportBackupSubject,
        ExportFormat.excel => AppLocales.current.exportSpreadsheetSubject,
      };

  /// 导出并调起系统分享面板。
  ///
  /// 只有用户真的选定了分享目标（[ShareResultStatus.success]）才算
  /// 备份成功；直接划掉分享面板不算。
  Future<ShareResultStatus> exportAndShare({
    ExportFormat format = ExportFormat.zip,
  }) async {
    final filePath = await _exportToFile(format);
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        subject: _subjectFor(format),
        text: AppLocales.current.exportShareText,
      ),
    );
    if (result.status == ShareResultStatus.success) {
      await PreferencesService.instance.markBackedUp();
      await PreferencesService.instance.dismissBackupNudge();
    }
    return result.status;
  }

  /// 导出并让用户选择一个本机位置保存文件（系统文件选择器）。
  ///
  /// 返回保存后的文件名；用户取消返回 null。
  Future<String?> exportAndSaveToDevice({
    ExportFormat format = ExportFormat.zip,
  }) async {
    final filePath = await _exportToFile(format);
    final bytes = await File(filePath).readAsBytes();
    final fileName = path.basename(filePath);
    final savedPath = await FilePicker.platform.saveFile(
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: [format.extension],
      bytes: bytes,
    );
    if (savedPath == null) return null;
    await PreferencesService.instance.markBackedUp();
    await PreferencesService.instance.dismissBackupNudge();
    return _displayNameFromSavedPath(savedPath, fallback: fileName);
  }

  /// 系统文件选择器在 Android 上返回 content:// URI 而不是真实路径，
  /// 直接 path.basename 会得到一串数字 ID。优先从 URI 末段（解码后）取文件名，
  /// 取不到再用导出时的原文件名。
  static String _displayNameFromSavedPath(String savedPath, {required String fallback}) {
    final trimmed = savedPath.split('?').first.split('#').first;
    var segment = trimmed.substring(trimmed.lastIndexOf('/') + 1);
    try {
      segment = Uri.decodeComponent(segment);
    } catch (_) {}
    // SAF 文档 URI 形如 .../document/primary%3ADownload%2Ffoo.xlsx，解码后带冒号路径
    final colon = segment.lastIndexOf(':');
    if (colon >= 0) segment = segment.substring(colon + 1);
    final slash = segment.lastIndexOf('/');
    if (slash >= 0) segment = segment.substring(slash + 1);
    if (segment.contains('.') && segment.isNotEmpty) return segment;
    return fallback;
  }

  // ================== 导入功能 ==================
  
  /// 选择并导入备份文件（自动识别格式，后台执行）
  Future<ImportResult> importFromFile({VoidCallback? onFilePicked}) async {
    // 移动端不让 FilePicker 预读 bytes 到内存，改由路径按需读取避免大包 OOM
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip', 'xlsx', 'xls'],
      withData: kIsWeb,
    );

    if (result == null || result.files.isEmpty) {
      return ImportResult(
        success: false,
        message: AppLocales.current.exportNoFileChosen,
      );
    }

    onFilePicked?.call();

    final file = result.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && !kIsWeb && file.path != null) {
      try {
        bytes = await File(file.path!).readAsBytes();
      } catch (_) {}
    }
    if (bytes == null) {
      return ImportResult(
        success: false,
        message: AppLocales.current.exportFileUnreadable,
      );
    }

    final extension = file.extension?.toLowerCase();

    // 根据文件扩展名自动选择导入方式
    if (extension == 'zip') {
      return await importFromZipBytes(bytes);
    } else if (extension == 'xlsx' || extension == 'xls') {
      return await importFromExcelBytes(bytes);
    } else {
      return ImportResult(
        success: false,
        message: AppLocales.current.exportUnsupportedFormat,
      );
    }
  }

  String _mapIsolateError(_IsolateErrorCode? code, [String? detail]) {
    final l10n = AppLocales.current;
    switch (code) {
      case _IsolateErrorCode.zipEncodeFailed:
        return l10n.exportCreateZipFailed;
      case _IsolateErrorCode.zipNoData:
        return l10n.exportInvalidZipNoData;
      case _IsolateErrorCode.zipNotOurs:
        return l10n.exportInvalidZipNotOurs;
      case _IsolateErrorCode.zipDamaged:
        return l10n.exportBackupDamaged;
      case _IsolateErrorCode.excelParseFailed:
        return l10n.exportParseExcelFailed;
      case null:
        return l10n.exportBackupDamaged;
    }
  }
  
  /// 从 ZIP 字节数据导入（后台执行）
  Future<ImportResult> importFromZipBytes(List<int> zipBytes) async {
    final taskId = 'import_zip_${DateTime.now().millisecondsSinceEpoch}';
    
    try {
      return await BackgroundTaskService.instance.runInBackground(
        taskId: taskId,
        title: AppLocales.current.exportTaskImportZip,
        description: AppLocales.current.exportTaskImportDesc,
        task: () async {
          // 在 Isolate 中解析 ZIP（CPU 密集型）
          final parseResult = await compute(
            _decodeZipInIsolate,
            _ZipImportParams(Uint8List.fromList(zipBytes)),
          );
          
          if (!parseResult.success) {
            throw _ImportFailedException(_mapIsolateError(parseResult.errorCode));
          }
          
          final exportData = parseResult.data!;
          final version = exportData['version'] as String?;
          final data = exportData['data'] as Map<String, dynamic>?;
          
          if (data == null) {
            throw _ImportFailedException(
              AppLocales.current.exportInvalidZipBadData,
            );
          }
          
          // 获取各类记录
          final weightRecords = (data['weightRecords'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          final sleepRecords = (data['sleepRecords'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          final waterRecords = (data['waterRecords'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          final mealRecords = (data['mealRecords'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          final exerciseRecords = (data['exerciseRecords'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          
          // 先恢复图片文件，并建立路径映射
          int restoredImages = 0;
          final pathMapping = <String, String>{}; // 旧路径 -> 新路径
          
          if (parseResult.imageFiles.isNotEmpty) {
            final imagesDir = await FileService.instance.imagesDirectory;
            
            for (final imageFile in parseResult.imageFiles) {
              try {
                final fileName = path.basename(imageFile.relativePath);
                final targetPath = path.join(imagesDir.path, fileName);
                final targetFile = File(targetPath);
                
                await targetFile.parent.create(recursive: true);
                await targetFile.writeAsBytes(imageFile.bytes);
                restoredImages++;
                
                // 建立路径映射：ZIP 中的相对路径 -> 应用内的相对路径（必须保留 images/ 前缀）
                // 例如: "images/meal_breakfast_xxx.jpg" -> "images/meal_breakfast_xxx.jpg"
                final newRelativePath = path.join('images', fileName);
                pathMapping[imageFile.relativePath] = newRelativePath;
                // 同时处理只保存文件名的情况
                pathMapping[fileName] = newRelativePath;
              } catch (e) {
                continue;
              }
            }
          }
          
          // 更新饮食记录中的图片路径
          for (final record in mealRecords) {
            final imagePath = record['image_path']?.toString() ?? '';
            if (imagePath.isNotEmpty) {
              // 尝试从映射中获取新路径，如果没有则回退到 images/文件名
              final fileName = path.basename(imagePath);
              record['image_path'] =
                  pathMapping[imagePath] ?? pathMapping[fileName] ?? path.join('images', fileName);
            }
          }
          
          // 更新运动记录中的图片路径
          for (final record in exerciseRecords) {
            final imagePath = record['image_path']?.toString() ?? '';
            if (imagePath.isNotEmpty) {
              final fileName = path.basename(imagePath);
              record['image_path'] =
                  pathMapping[imagePath] ?? pathMapping[fileName] ?? path.join('images', fileName);
            }
          }
          
          // 合并导入数据（有冲突时以导入数据为准）
          //
          // source 列是 v3 新增的：旧备份的 ZIP 里没有这一列，
          // 直接 insert 会因为 NOT NULL 约束拿不到值而落空。
          // 这里统一补一个 manual 默认值 —— 旧备份里的记录全都是
          // 用户手记的，这个默认在语义上也正确。
          for (final record in weightRecords) {
            record.putIfAbsent('source', () => 'manual');
          }

          final preferences =
              (data['preferences'] as List?)?.cast<Map<String, dynamic>>() ?? [];

          // 空备份（没有任何记录、设置和图片）导入后什么都不会发生，
          // 还不如明确告诉用户「这个备份是空的」。
          if (weightRecords.isEmpty &&
              sleepRecords.isEmpty &&
              waterRecords.isEmpty &&
              mealRecords.isEmpty &&
              exerciseRecords.isEmpty &&
              preferences.isEmpty &&
              parseResult.imageFiles.isEmpty) {
            throw _ImportFailedException(AppLocales.current.exportBackupEmpty);
          }

          if (kIsWeb) {
            if (weightRecords.isNotEmpty) {
              await DatabaseService.instance.insertBatch('weight_records', weightRecords);
            }
            if (sleepRecords.isNotEmpty) {
              await DatabaseService.instance.insertBatch('sleep_records', sleepRecords);
            }
            if (waterRecords.isNotEmpty) {
              await DatabaseService.instance.insertBatch('water_records', waterRecords);
            }
            if (mealRecords.isNotEmpty) {
              await DatabaseService.instance.insertBatch('meal_records', mealRecords);
            }
            if (exerciseRecords.isNotEmpty) {
              await DatabaseService.instance.insertBatch('exercise_records', exerciseRecords);
            }
          } else {
            final db = await DatabaseService.instance.database;
            await PreferencesService.instance.init();
            await db.transaction((txn) async {
              final batch = txn.batch();
              for (final r in weightRecords) {
                batch.insert('weight_records', r, conflictAlgorithm: ConflictAlgorithm.replace);
              }
              for (final r in sleepRecords) {
                batch.insert('sleep_records', r, conflictAlgorithm: ConflictAlgorithm.replace);
              }
              for (final r in waterRecords) {
                batch.insert('water_records', r, conflictAlgorithm: ConflictAlgorithm.replace);
              }
              for (final r in mealRecords) {
                batch.insert('meal_records', r, conflictAlgorithm: ConflictAlgorithm.replace);
              }
              for (final r in exerciseRecords) {
                batch.insert('exercise_records', r, conflictAlgorithm: ConflictAlgorithm.replace);
              }
              if (preferences.isNotEmpty) {
                final nowIso = DateTime.now().toIso8601String();
                for (final row in preferences) {
                  final key = row['key']?.toString();
                  var value = row['value']?.toString();
                  if (key == null || value == null) continue;
                  // 换机恢复不自动带入未在新手机授权的健康同步开关
                  if (key == PreferencesService.keyHealthSyncEnabled) {
                    value = 'false';
                  }
                  batch.insert(
                    'user_preferences',
                    {
                      'key': key,
                      'value': value,
                      'updated_at': nowIso,
                    },
                    conflictAlgorithm: ConflictAlgorithm.replace,
                  );
                }
              }
              await batch.commit(noResult: true);
            });
            if (preferences.isNotEmpty) {
              await PreferencesService.instance.reloadFromDatabase();
            }
          }

          final totalRecords = weightRecords.length + 
                              sleepRecords.length + 
                              waterRecords.length + 
                              mealRecords.length + 
                              exerciseRecords.length;
          
          final importResult = ImportResult(
            success: true,
            message: AppLocales.current.exportImportedCount(totalRecords),
            details: ImportDetails(
              version: version ?? 'unknown',
              exportTime: exportData['exportTime']?.toString(),
              weightCount: weightRecords.length,
              sleepCount: sleepRecords.length,
              waterCount: waterRecords.length,
              mealCount: mealRecords.length,
              exerciseCount: exerciseRecords.length,
              imageCount: restoredImages,
            ),
          );
          return importResult;
        },
      );
    } on _ImportFailedException {
      // 已经带用户文案的失败，原样抛给后台任务，让它记为 failed。
      rethrow;
    } catch (e) {
      return ImportResult(
        success: false,
        message: AppLocales.current.exportImportFailed(e.toString()),
      );
    }
  }
  
  /// 从 Excel 字节数据导入（后台执行）
  Future<ImportResult> importFromExcelBytes(List<int> excelBytes) async {
    final taskId = 'import_excel_${DateTime.now().millisecondsSinceEpoch}';
    
    try {
      return await BackgroundTaskService.instance.runInBackground(
        taskId: taskId,
        title: AppLocales.current.exportTaskImportExcel,
        description: AppLocales.current.exportTaskImportDesc,
        task: () async {
          // 在 Isolate 中解析 Excel（CPU 密集型）
          final parseResult = await compute(
            _parseExcelInIsolate,
            _ExcelImportParams(Uint8List.fromList(excelBytes)),
          );
          
          if (!parseResult.success) {
            throw _ImportFailedException(
              _mapIsolateError(parseResult.errorCode, parseResult.errorDetail),
            );
          }
          
          // 插入数据库（使用批量插入，自动处理冲突）
          if (parseResult.weightRecords.isNotEmpty) {
            await DatabaseService.instance.insertBatch('weight_records', parseResult.weightRecords);
          }
          if (parseResult.sleepRecords.isNotEmpty) {
            await DatabaseService.instance.insertBatch('sleep_records', parseResult.sleepRecords);
          }
          if (parseResult.waterRecords.isNotEmpty) {
            await DatabaseService.instance.insertBatch('water_records', parseResult.waterRecords);
          }
          if (parseResult.mealRecords.isNotEmpty) {
            await DatabaseService.instance.insertBatch('meal_records', parseResult.mealRecords);
          }
          if (parseResult.exerciseRecords.isNotEmpty) {
            await DatabaseService.instance.insertBatch('exercise_records', parseResult.exerciseRecords);
          }
          
          final totalRecords = parseResult.weightRecords.length + 
                               parseResult.sleepRecords.length + 
                               parseResult.waterRecords.length + 
                               parseResult.mealRecords.length + 
                               parseResult.exerciseRecords.length;
          
          final importResult = ImportResult(
            success: true,
            message: AppLocales.current.exportImportedExcelCount(totalRecords),
            details: ImportDetails(
              version: 'excel',
              weightCount: parseResult.weightRecords.length,
              sleepCount: parseResult.sleepRecords.length,
              waterCount: parseResult.waterRecords.length,
              mealCount: parseResult.mealRecords.length,
              exerciseCount: parseResult.exerciseRecords.length,
              imageCount: 0, // Excel 不包含图片
            ),
          );
          return importResult;
        },
      );
    } on _ImportFailedException {
      rethrow;
    } catch (e) {
      return ImportResult(
        success: false,
        message: AppLocales.current.exportImportExcelFailed(e.toString()),
      );
    }
  }
  
  /// 验证备份文件（不实际导入）
  Future<ImportResult> validateBackupFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
      withData: kIsWeb,
    );

    if (result == null || result.files.isEmpty) {
      return ImportResult(
        success: false,
        message: AppLocales.current.exportNoFileChosen,
      );
    }

    final file = result.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && !kIsWeb && file.path != null) {
      try {
        bytes = await File(file.path!).readAsBytes();
      } catch (_) {}
    }
    if (bytes == null) {
      return ImportResult(
        success: false,
        message: AppLocales.current.exportFileUnreadable,
      );
    }

    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      
      ArchiveFile? dataFile;
      int imageCount = 0;
      
      for (final f in archive) {
        if (f.name == 'data.json') {
          dataFile = f;
        } else if (f.name.startsWith('images/') && f.isFile) {
          imageCount++;
        }
      }
      
      if (dataFile == null) {
        return ImportResult(
          success: false,
          message: AppLocales.current.exportInvalidZipNoData,
        );
      }
      
      final jsonString = utf8.decode(dataFile.content as List<int>);
      final Map<String, dynamic> exportData = json.decode(jsonString);
      
      // 兼容旧版 sigma_body
      final appName = exportData['appName'];
      if (appName != 'glow_app' && appName != 'sigma_body') {
        return ImportResult(
          success: false,
          message: AppLocales.current.exportInvalidZipNotOurs,
        );
      }
      
      final data = exportData['data'] as Map<String, dynamic>;
      final weightRecords = (data['weightRecords'] as List?)?.length ?? 0;
      final sleepRecords = (data['sleepRecords'] as List?)?.length ?? 0;
      final waterRecords = (data['waterRecords'] as List?)?.length ?? 0;
      final mealRecords = (data['mealRecords'] as List?)?.length ?? 0;
      final exerciseRecords = (data['exerciseRecords'] as List?)?.length ?? 0;
      
      return ImportResult(
        success: true,
        message: AppLocales.current.exportBackupValid,
        details: ImportDetails(
          version: exportData['version'] ?? 'unknown',
          exportTime: exportData['exportTime'],
          weightCount: weightRecords,
          sleepCount: sleepRecords,
          waterCount: waterRecords,
          mealCount: mealRecords,
          exerciseCount: exerciseRecords,
          imageCount: imageCount,
        ),
      );
    } catch (e) {
      debugPrint('Excel 解析失败：$e');
      return ImportResult(
        success: false,
        // 面向用户：不把 FormatException 之类的原始异常抛到界面上。
        message: AppLocales.current.exportBackupDamaged,
      );
    }
  }
}

/// 导入结果
class ImportResult {
  final bool success;
  final String message;
  final ImportDetails? details;
  
  ImportResult({
    required this.success,
    required this.message,
    this.details,
  });
}

/// 导入详情
class ImportDetails {
  final String version;
  final String? exportTime;
  final int weightCount;
  final int sleepCount;
  final int waterCount;
  final int mealCount;
  final int exerciseCount;
  final int imageCount;
  
  ImportDetails({
    required this.version,
    this.exportTime,
    required this.weightCount,
    required this.sleepCount,
    required this.waterCount,
    required this.mealCount,
    required this.exerciseCount,
    required this.imageCount,
  });
  
  int get totalRecords => weightCount + sleepCount + waterCount + mealCount + exerciseCount;
}


/// 导入失败：携带面向用户的文案，供设置页直接展示。
class _ImportFailedException implements Exception {
  final String message;
  const _ImportFailedException(this.message);
  @override
  String toString() => message;
}
