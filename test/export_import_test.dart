import 'dart:convert';

import 'package:flutter/widgets.dart' show Locale;
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/services/share_image_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/services/export_service.dart';
import 'package:glow_app/l10n/app_localizations.dart';

/// 模拟导出数据结构
class ExportDataHelper {
  static const String dataVersion = '1.0.0';
  static const String appName = 'glow_app';

  /// 构建导出数据
  static Map<String, dynamic> buildExportData({
    required List<Map<String, dynamic>> weightRecords,
    required List<Map<String, dynamic>> sleepRecords,
    required List<Map<String, dynamic>> waterRecords,
    required List<Map<String, dynamic>> mealRecords,
    required List<Map<String, dynamic>> exerciseRecords,
    DateTime? exportTime,
  }) {
    return {
      'exportTime': (exportTime ?? DateTime.now()).toIso8601String(),
      'version': dataVersion,
      'appName': appName,
      'data': {
        'weightRecords': weightRecords,
        'sleepRecords': sleepRecords,
        'waterRecords': waterRecords,
        'mealRecords': mealRecords,
        'exerciseRecords': exerciseRecords,
      },
    };
  }

  /// 验证导出数据格式
  static bool validateExportData(Map<String, dynamic> exportData) {
    // 检查必要字段
    if (exportData['appName'] != appName) return false;
    if (exportData['version'] == null) return false;
    if (exportData['exportTime'] == null) return false;
    if (exportData['data'] == null) return false;

    final data = exportData['data'] as Map<String, dynamic>;
    final requiredKeys = [
      'weightRecords',
      'sleepRecords',
      'waterRecords',
      'mealRecords',
      'exerciseRecords',
    ];

    for (final key in requiredKeys) {
      if (!data.containsKey(key)) return false;
      if (data[key] is! List) return false;
    }

    return true;
  }

  /// 解析导出数据
  static Map<String, List<Map<String, dynamic>>> parseExportData(
    Map<String, dynamic> exportData,
  ) {
    final data = exportData['data'] as Map<String, dynamic>;
    return {
      'weightRecords':
          (data['weightRecords'] as List).cast<Map<String, dynamic>>(),
      'sleepRecords':
          (data['sleepRecords'] as List).cast<Map<String, dynamic>>(),
      'waterRecords':
          (data['waterRecords'] as List).cast<Map<String, dynamic>>(),
      'mealRecords':
          (data['mealRecords'] as List).cast<Map<String, dynamic>>(),
      'exerciseRecords':
          (data['exerciseRecords'] as List).cast<Map<String, dynamic>>(),
    };
  }
}

/// 模拟记录生成器
class MockRecordGenerator {
  static int _idCounter = 0;

  static Map<String, dynamic> createWeightRecord({
    String? id,
    String? date,
    double weight = 65.0,
  }) {
    final now = DateTime.now().toIso8601String();
    return {
      'id': id ?? 'weight_${++_idCounter}',
      'date': date ?? DateTime.now().toIso8601String().split('T')[0],
      'weight': weight,
      'created_at': now,
      'updated_at': now,
    };
  }

  static Map<String, dynamic> createSleepRecord({
    String? id,
    String? date,
    bool isEarlySleep = true,
  }) {
    final now = DateTime.now().toIso8601String();
    return {
      'id': id ?? 'sleep_${++_idCounter}',
      'date': date ?? DateTime.now().toIso8601String().split('T')[0],
      'is_early_sleep': isEarlySleep ? 1 : 0,
      'created_at': now,
      'updated_at': now,
    };
  }

  static Map<String, dynamic> createWaterRecord({
    String? id,
    String? date,
    bool isEnoughWater = true,
  }) {
    final now = DateTime.now().toIso8601String();
    return {
      'id': id ?? 'water_${++_idCounter}',
      'date': date ?? DateTime.now().toIso8601String().split('T')[0],
      'is_enough_water': isEnoughWater ? 1 : 0,
      'created_at': now,
      'updated_at': now,
    };
  }

  static Map<String, dynamic> createMealRecord({
    String? id,
    String? date,
    String mealType = 'breakfast',
    String imagePath = '/images/meal.jpg',
    String? note,
    String? healthTag,
  }) {
    final now = DateTime.now().toIso8601String();
    return {
      'id': id ?? 'meal_${++_idCounter}',
      'date': date ?? DateTime.now().toIso8601String().split('T')[0],
      'meal_type': mealType,
      'image_path': imagePath,
      'note': note,
      'health_tag': healthTag,
      'created_at': now,
      'updated_at': now,
    };
  }

  static Map<String, dynamic> createExerciseRecord({
    String? id,
    String? date,
    String imagePath = '/images/exercise.jpg',
    String? note,
  }) {
    final now = DateTime.now().toIso8601String();
    return {
      'id': id ?? 'exercise_${++_idCounter}',
      'date': date ?? DateTime.now().toIso8601String().split('T')[0],
      'image_path': imagePath,
      'note': note,
      'created_at': now,
      'updated_at': now,
    };
  }

  static void reset() {
    _idCounter = 0;
  }
}

void main() {
  setUp(() {
    MockRecordGenerator.reset();
  });

  group('ExportDataHelper - 导出数据构建', () {
    test('应该正确构建空数据的导出结构', () {
      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [],
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [],
        exerciseRecords: [],
      );

      expect(exportData['appName'], equals('glow_app'));
      expect(exportData['version'], equals('1.0.0'));
      expect(exportData['exportTime'], isNotNull);
      expect(exportData['data'], isNotNull);

      final data = exportData['data'] as Map<String, dynamic>;
      expect(data['weightRecords'], isEmpty);
      expect(data['sleepRecords'], isEmpty);
      expect(data['waterRecords'], isEmpty);
      expect(data['mealRecords'], isEmpty);
      expect(data['exerciseRecords'], isEmpty);
    });

    test('应该正确构建包含数据的导出结构', () {
      final weightRecord = MockRecordGenerator.createWeightRecord(
        date: '2024-01-15',
        weight: 70.5,
      );
      final sleepRecord = MockRecordGenerator.createSleepRecord(
        date: '2024-01-15',
        isEarlySleep: true,
      );
      final waterRecord = MockRecordGenerator.createWaterRecord(
        date: '2024-01-15',
        isEnoughWater: true,
      );
      final mealRecord = MockRecordGenerator.createMealRecord(
        date: '2024-01-15',
        mealType: 'lunch',
      );
      final exerciseRecord = MockRecordGenerator.createExerciseRecord(
        date: '2024-01-15',
      );

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [weightRecord],
        sleepRecords: [sleepRecord],
        waterRecords: [waterRecord],
        mealRecords: [mealRecord],
        exerciseRecords: [exerciseRecord],
      );

      final data = exportData['data'] as Map<String, dynamic>;
      expect(data['weightRecords'], hasLength(1));
      expect(data['sleepRecords'], hasLength(1));
      expect(data['waterRecords'], hasLength(1));
      expect(data['mealRecords'], hasLength(1));
      expect(data['exerciseRecords'], hasLength(1));

      // 验证体重数据
      expect(data['weightRecords'][0]['weight'], equals(70.5));
      expect(data['weightRecords'][0]['date'], equals('2024-01-15'));
    });

    test('应该使用自定义导出时间', () {
      final customTime = DateTime(2024, 6, 15, 10, 30);
      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [],
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [],
        exerciseRecords: [],
        exportTime: customTime,
      );

      expect(exportData['exportTime'], contains('2024-06-15'));
    });
  });

  group('ExportDataHelper - 导出数据验证', () {
    test('应该验证有效的导出数据', () {
      final validData = ExportDataHelper.buildExportData(
        weightRecords: [],
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [],
        exerciseRecords: [],
      );

      expect(ExportDataHelper.validateExportData(validData), isTrue);
    });

    test('应该拒绝缺少 appName 的数据', () {
      final invalidData = {
        'version': '1.0.0',
        'exportTime': DateTime.now().toIso8601String(),
        'data': {
          'weightRecords': [],
          'sleepRecords': [],
          'waterRecords': [],
          'mealRecords': [],
          'exerciseRecords': [],
        },
      };

      expect(ExportDataHelper.validateExportData(invalidData), isFalse);
    });

    test('应该拒绝错误的 appName', () {
      final invalidData = {
        'appName': 'other_app',
        'version': '1.0.0',
        'exportTime': DateTime.now().toIso8601String(),
        'data': {
          'weightRecords': [],
          'sleepRecords': [],
          'waterRecords': [],
          'mealRecords': [],
          'exerciseRecords': [],
        },
      };

      expect(ExportDataHelper.validateExportData(invalidData), isFalse);
    });

    test('应该拒绝缺少 version 的数据', () {
      final invalidData = {
        'appName': 'glow_app',
        'exportTime': DateTime.now().toIso8601String(),
        'data': {
          'weightRecords': [],
          'sleepRecords': [],
          'waterRecords': [],
          'mealRecords': [],
          'exerciseRecords': [],
        },
      };

      expect(ExportDataHelper.validateExportData(invalidData), isFalse);
    });

    test('应该拒绝缺少 data 字段的数据', () {
      final invalidData = {
        'appName': 'glow_app',
        'version': '1.0.0',
        'exportTime': DateTime.now().toIso8601String(),
      };

      expect(ExportDataHelper.validateExportData(invalidData), isFalse);
    });

    test('应该拒绝缺少必要记录类型的数据', () {
      final invalidData = {
        'appName': 'glow_app',
        'version': '1.0.0',
        'exportTime': DateTime.now().toIso8601String(),
        'data': {
          'weightRecords': [],
          // 缺少其他记录类型
        },
      };

      expect(ExportDataHelper.validateExportData(invalidData), isFalse);
    });

    test('应该拒绝记录类型不是 List 的数据', () {
      final invalidData = {
        'appName': 'glow_app',
        'version': '1.0.0',
        'exportTime': DateTime.now().toIso8601String(),
        'data': {
          'weightRecords': 'not a list',
          'sleepRecords': [],
          'waterRecords': [],
          'mealRecords': [],
          'exerciseRecords': [],
        },
      };

      expect(ExportDataHelper.validateExportData(invalidData), isFalse);
    });
  });

  group('ExportDataHelper - 导出数据解析', () {
    test('应该正确解析导出数据', () {
      final weightRecord = MockRecordGenerator.createWeightRecord(weight: 68.0);
      final sleepRecord = MockRecordGenerator.createSleepRecord();
      final mealRecord1 =
          MockRecordGenerator.createMealRecord(mealType: 'breakfast');
      final mealRecord2 =
          MockRecordGenerator.createMealRecord(mealType: 'lunch');

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [weightRecord],
        sleepRecords: [sleepRecord],
        waterRecords: [],
        mealRecords: [mealRecord1, mealRecord2],
        exerciseRecords: [],
      );

      final parsed = ExportDataHelper.parseExportData(exportData);

      expect(parsed['weightRecords'], hasLength(1));
      expect(parsed['sleepRecords'], hasLength(1));
      expect(parsed['waterRecords'], isEmpty);
      expect(parsed['mealRecords'], hasLength(2));
      expect(parsed['exerciseRecords'], isEmpty);
    });
  });

  group('MockRecordGenerator - 记录生成', () {
    test('应该生成有效的体重记录', () {
      final record = MockRecordGenerator.createWeightRecord(
        date: '2024-03-01',
        weight: 72.5,
      );

      expect(record['id'], isNotNull);
      expect(record['date'], equals('2024-03-01'));
      expect(record['weight'], equals(72.5));
      expect(record['created_at'], isNotNull);
      expect(record['updated_at'], isNotNull);
    });

    test('应该生成有效的睡眠记录', () {
      final earlyRecord = MockRecordGenerator.createSleepRecord(
        isEarlySleep: true,
      );
      final lateRecord = MockRecordGenerator.createSleepRecord(
        isEarlySleep: false,
      );

      expect(earlyRecord['is_early_sleep'], equals(1));
      expect(lateRecord['is_early_sleep'], equals(0));
    });

    test('应该生成有效的饮水记录', () {
      final enoughRecord = MockRecordGenerator.createWaterRecord(
        isEnoughWater: true,
      );
      final notEnoughRecord = MockRecordGenerator.createWaterRecord(
        isEnoughWater: false,
      );

      expect(enoughRecord['is_enough_water'], equals(1));
      expect(notEnoughRecord['is_enough_water'], equals(0));
    });

    test('应该生成有效的饮食记录', () {
      final record = MockRecordGenerator.createMealRecord(
        mealType: 'dinner',
        imagePath: '/path/to/image.jpg',
        note: '测试备注',
      );

      expect(record['meal_type'], equals('dinner'));
      expect(record['image_path'], equals('/path/to/image.jpg'));
      expect(record['note'], equals('测试备注'));
    });

    test('应该生成唯一的 ID', () {
      MockRecordGenerator.reset();
      final record1 = MockRecordGenerator.createWeightRecord();
      final record2 = MockRecordGenerator.createWeightRecord();
      final record3 = MockRecordGenerator.createSleepRecord();

      expect(record1['id'], isNot(equals(record2['id'])));
      expect(record2['id'], isNot(equals(record3['id'])));
    });
  });

  group('ImportResult - 导入结果', () {
    test('应该正确创建成功的导入结果', () {
      final result = ImportResult(
        success: true,
        message: '成功导入 10 条记录',
        details: ImportDetails(
          version: '1.0.0',
          weightCount: 2,
          sleepCount: 2,
          waterCount: 2,
          mealCount: 3,
          exerciseCount: 1,
          imageCount: 4,
        ),
      );

      expect(result.success, isTrue);
      expect(result.message, contains('10'));
      expect(result.details, isNotNull);
      expect(result.details!.totalRecords, equals(10));
    });

    test('应该正确创建失败的导入结果', () {
      final result = ImportResult(
        success: false,
        message: '无效的备份文件',
      );

      expect(result.success, isFalse);
      expect(result.details, isNull);
    });
  });

  group('ImportDetails - 导入详情', () {
    test('应该正确计算总记录数', () {
      final details = ImportDetails(
        version: '1.0.0',
        weightCount: 5,
        sleepCount: 10,
        waterCount: 10,
        mealCount: 30,
        exerciseCount: 15,
        imageCount: 45,
      );

      expect(details.totalRecords, equals(70));
    });

    test('应该正确存储导出时间', () {
      final exportTime = '2024-06-15T12:00:00.000Z';
      final details = ImportDetails(
        version: '1.0.0',
        exportTime: exportTime,
        weightCount: 0,
        sleepCount: 0,
        waterCount: 0,
        mealCount: 0,
        exerciseCount: 0,
        imageCount: 0,
      );

      expect(details.exportTime, equals(exportTime));
    });
  });

  group('JSON 序列化/反序列化', () {
    test('应该支持导出数据的 JSON 序列化和反序列化', () {
      final records = [
        MockRecordGenerator.createWeightRecord(date: '2024-01-01', weight: 65),
        MockRecordGenerator.createWeightRecord(date: '2024-01-02', weight: 64.5),
        MockRecordGenerator.createWeightRecord(date: '2024-01-03', weight: 65.2),
      ];

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: records,
        sleepRecords: [MockRecordGenerator.createSleepRecord()],
        waterRecords: [MockRecordGenerator.createWaterRecord()],
        mealRecords: [],
        exerciseRecords: [],
      );

      // 序列化
      final jsonString = const JsonEncoder.withIndent('  ').convert(exportData);
      expect(jsonString, isNotEmpty);

      // 反序列化
      final decoded = json.decode(jsonString) as Map<String, dynamic>;
      expect(ExportDataHelper.validateExportData(decoded), isTrue);

      // 验证数据完整性
      final parsed = ExportDataHelper.parseExportData(decoded);
      expect(parsed['weightRecords'], hasLength(3));
      expect(parsed['weightRecords']![0]['weight'], equals(65));
      expect(parsed['weightRecords']![1]['weight'], equals(64.5));
    });

    test('应该正确处理特殊字符', () {
      final mealRecord = MockRecordGenerator.createMealRecord(
        note: '今天吃了"红烧肉"和\'青菜\', 味道不错！🍖',
      );

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [],
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [mealRecord],
        exerciseRecords: [],
      );

      final jsonString = json.encode(exportData);
      final decoded = json.decode(jsonString) as Map<String, dynamic>;
      final parsed = ExportDataHelper.parseExportData(decoded);

      expect(
        parsed['mealRecords']![0]['note'],
        equals('今天吃了"红烧肉"和\'青菜\', 味道不错！🍖'),
      );
    });

    test('应该正确处理空值和 null', () {
      final mealRecord = MockRecordGenerator.createMealRecord(note: null);
      final exerciseRecord =
          MockRecordGenerator.createExerciseRecord(note: null);

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [],
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [mealRecord],
        exerciseRecords: [exerciseRecord],
      );

      final jsonString = json.encode(exportData);
      final decoded = json.decode(jsonString) as Map<String, dynamic>;
      final parsed = ExportDataHelper.parseExportData(decoded);

      expect(parsed['mealRecords']![0]['note'], isNull);
      expect(parsed['exerciseRecords']![0]['note'], isNull);
    });
  });

  group('数据完整性测试', () {
    test('应该保持大量数据的完整性', () {
      // 生成大量测试数据
      final weightRecords = List.generate(
        100,
        (i) => MockRecordGenerator.createWeightRecord(
          date: '2024-${(i ~/ 30 + 1).toString().padLeft(2, '0')}-${(i % 28 + 1).toString().padLeft(2, '0')}',
          weight: 60 + (i % 20) * 0.5,
        ),
      );

      final mealRecords = List.generate(
        300,
        (i) => MockRecordGenerator.createMealRecord(
          date: '2024-${(i ~/ 120 + 1).toString().padLeft(2, '0')}-${(i % 28 + 1).toString().padLeft(2, '0')}',
          mealType: ['breakfast', 'lunch', 'dinner', 'snack'][i % 4],
        ),
      );

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: weightRecords,
        sleepRecords: [],
        waterRecords: [],
        mealRecords: mealRecords,
        exerciseRecords: [],
      );

      // 序列化和反序列化
      final jsonString = json.encode(exportData);
      final decoded = json.decode(jsonString) as Map<String, dynamic>;
      final parsed = ExportDataHelper.parseExportData(decoded);

      // 验证数据量
      expect(parsed['weightRecords'], hasLength(100));
      expect(parsed['mealRecords'], hasLength(300));

      // 验证首尾数据正确性
      expect(parsed['weightRecords']![0]['weight'], equals(60));
      expect(parsed['weightRecords']![99]['weight'], equals(60 + (99 % 20) * 0.5));
    });

    test('应该正确处理边界日期', () {
      final records = [
        MockRecordGenerator.createWeightRecord(date: '2024-01-01', weight: 65),
        MockRecordGenerator.createWeightRecord(date: '2024-12-31', weight: 64),
        MockRecordGenerator.createWeightRecord(date: '2024-02-29', weight: 63), // 闰年
      ];

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: records,
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [],
        exerciseRecords: [],
      );

      final jsonString = json.encode(exportData);
      final decoded = json.decode(jsonString) as Map<String, dynamic>;
      final parsed = ExportDataHelper.parseExportData(decoded);

      expect(parsed['weightRecords']![0]['date'], equals('2024-01-01'));
      expect(parsed['weightRecords']![1]['date'], equals('2024-12-31'));
      expect(parsed['weightRecords']![2]['date'], equals('2024-02-29'));
    });

    test('应该正确处理极端体重值', () {
      final records = [
        MockRecordGenerator.createWeightRecord(weight: 30.0), // 极轻
        MockRecordGenerator.createWeightRecord(weight: 200.0), // 极重
        MockRecordGenerator.createWeightRecord(weight: 65.123456789), // 高精度
      ];

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: records,
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [],
        exerciseRecords: [],
      );

      final jsonString = json.encode(exportData);
      final decoded = json.decode(jsonString) as Map<String, dynamic>;
      final parsed = ExportDataHelper.parseExportData(decoded);

      expect(parsed['weightRecords']![0]['weight'], equals(30.0));
      expect(parsed['weightRecords']![1]['weight'], equals(200.0));
      // 浮点数精度测试
      expect(
        (parsed['weightRecords']![2]['weight'] as num).toDouble(),
        closeTo(65.123456789, 0.0001),
      );
    });
  });

  group('餐别类型测试', () {
    test('应该支持所有餐别类型', () {
      final mealTypes = ['breakfast', 'lunch', 'dinner', 'snack', 'beverage'];
      final records = mealTypes
          .map((type) => MockRecordGenerator.createMealRecord(mealType: type))
          .toList();

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [],
        sleepRecords: [],
        waterRecords: [],
        mealRecords: records,
        exerciseRecords: [],
      );

      final parsed = ExportDataHelper.parseExportData(exportData);
      final types = parsed['mealRecords']!.map((r) => r['meal_type']).toList();

      expect(types, containsAll(mealTypes));
    });

    test('应该支持健康标签', () {
      final records = [
        MockRecordGenerator.createMealRecord(mealType: 'breakfast', healthTag: 'good'),
        MockRecordGenerator.createMealRecord(mealType: 'lunch', healthTag: 'neutral'),
        MockRecordGenerator.createMealRecord(mealType: 'dinner', healthTag: 'bad'),
        MockRecordGenerator.createMealRecord(mealType: 'snack'), // 无标签
      ];

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [],
        sleepRecords: [],
        waterRecords: [],
        mealRecords: records,
        exerciseRecords: [],
      );

      final parsed = ExportDataHelper.parseExportData(exportData);
      final tags = parsed['mealRecords']!.map((r) => r['health_tag']).toList();

      expect(tags[0], equals('good'));
      expect(tags[1], equals('neutral'));
      expect(tags[2], equals('bad'));
      expect(tags[3], isNull);
    });
  });

  group('ExportFormat 枚举测试', () {
    // 扩展名是数据契约（决定文件后缀），不随语言变化
    test('应该有正确的扩展名', () {
      expect(ExportFormat.zip.extension, equals('zip'));
      expect(ExportFormat.excel.extension, equals('xlsx'));
    });

    // 标签/描述是 UI 文案：随当前语言变化。
    // 这里断言「与当前语言 ARB 的值一致」，而不是写死某一种语言的文字 ——
    // 写死中文正是多语言改造前的问题，改语言后断言会全部失效。
    tearDown(AppLocales.reset);

    test('标签与描述跟随当前语言', () {
      final l10n = lookupAppLocalizations(const Locale('zh'));
      AppLocales.bind(l10n);
      expect(ExportFormat.zip.label, equals(l10n.exportZipLabel));
      expect(ExportFormat.excel.label, equals(l10n.exportExcelLabel));
      expect(ExportFormat.zip.description, equals(l10n.exportZipDescription));
      expect(ExportFormat.excel.description,
          equals(l10n.exportExcelDescription));

      final en = lookupAppLocalizations(const Locale('en'));
      AppLocales.bind(en);
      expect(ExportFormat.zip.label, equals('ZIP archive'));
      expect(ExportFormat.excel.description,
          equals(en.exportExcelDescription));
    });
  });

  group('数据合并逻辑测试', () {
    test('应该正确识别同一日期的不同记录', () {
      final date = '2024-05-15';
      
      final weight = MockRecordGenerator.createWeightRecord(date: date, weight: 65);
      final sleep = MockRecordGenerator.createSleepRecord(date: date);
      final water = MockRecordGenerator.createWaterRecord(date: date);
      final breakfast = MockRecordGenerator.createMealRecord(date: date, mealType: 'breakfast');
      final lunch = MockRecordGenerator.createMealRecord(date: date, mealType: 'lunch');
      final dinner = MockRecordGenerator.createMealRecord(date: date, mealType: 'dinner');
      final exercise = MockRecordGenerator.createExerciseRecord(date: date);

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: [weight],
        sleepRecords: [sleep],
        waterRecords: [water],
        mealRecords: [breakfast, lunch, dinner],
        exerciseRecords: [exercise],
      );

      final parsed = ExportDataHelper.parseExportData(exportData);

      // 验证同一天可以有多种类型的记录
      expect(parsed['weightRecords']!.where((r) => r['date'] == date).length, equals(1));
      expect(parsed['sleepRecords']!.where((r) => r['date'] == date).length, equals(1));
      expect(parsed['waterRecords']!.where((r) => r['date'] == date).length, equals(1));
      expect(parsed['mealRecords']!.where((r) => r['date'] == date).length, equals(3));
      expect(parsed['exerciseRecords']!.where((r) => r['date'] == date).length, equals(1));
    });

    test('应该支持多日期数据', () {
      final dates = ['2024-05-01', '2024-05-02', '2024-05-03'];
      final weightRecords = dates
          .map((d) => MockRecordGenerator.createWeightRecord(date: d))
          .toList();

      final exportData = ExportDataHelper.buildExportData(
        weightRecords: weightRecords,
        sleepRecords: [],
        waterRecords: [],
        mealRecords: [],
        exerciseRecords: [],
      );

      final parsed = ExportDataHelper.parseExportData(exportData);
      final exportedDates =
          parsed['weightRecords']!.map((r) => r['date']).toSet();

      expect(exportedDates, containsAll(dates));
    });
  });

  group('多语言基础设施', () {
    // App 运行时由 main() 调用 initializeDateFormatting();
    // 纯 Dart 测试里没有这一步，需要显式初始化。
    setUpAll(() async {
      await initializeDateFormatting();
    });
    tearDown(AppLocales.reset);

    test('17 种语言的 ARB 都能生成且取到非空文案', () {
      // 语言清单与设置页一致
      expect(appSupportedLocales.length, equals(17));
      for (final locale in appSupportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        expect(l10n.settingsTitle, isNotEmpty,
            reason: '$locale 缺少 settingsTitle');
        expect(l10n.homeQuickRecordTitle, isNotEmpty,
            reason: '$locale 缺少 homeQuickRecordTitle');
        expect(l10n.shareTitle, isNotEmpty,
            reason: '$locale 缺少 shareTitle');
        // 复数/占位符消息必须能正常调用
        expect(l10n.commonUnitDays(3), isNotEmpty);
        expect(l10n.homeStreak(5), isNotEmpty);
        expect(l10n.weightDeleteBody('11月18日', '60.5'), isNotEmpty);
      }
    });

    test('系统语言解析：地区变体与繁中', () {
      // 繁中设备上报地区而不是脚本
      expect(resolveAppLocale(const Locale('zh', 'TW')),
          equals(zhHantLocale));
      expect(resolveAppLocale(const Locale('zh', 'HK')),
          equals(zhHantLocale));
      expect(resolveAppLocale(const Locale('zh', 'CN')),
          equals(const Locale('zh')));
      // 地区变体落到同一语言
      expect(resolveAppLocale(const Locale('en', 'GB')), equals(const Locale('en')));
      expect(resolveAppLocale(const Locale('pt', 'BR')), equals(const Locale('pt')));
      expect(resolveAppLocale(const Locale('es', '419')), equals(const Locale('es')));
      // 不支持的语言返回 null（由调用方回退英文）
      expect(resolveAppLocale(const Locale('xx')), isNull);
    });

    test('语言持久化：脚本码与地区码要能正确往返', () {
      // 真实事故：DB 里存了 zh_Hant，读回来变成 Locale('zh','Hant')，
      // 被 Flutter 当成「中文 + 国家 Hant」，界面回落到简体。
      final prefs = PreferencesService.instance;

      Locale? roundTrip(Locale locale) {
        // 复用生产代码的序列化/反序列化规则，不重复实现一份。
        final String code;
        if (locale.scriptCode != null) {
          code = '${locale.languageCode}_${locale.scriptCode}';
        } else if (locale.countryCode != null) {
          code = '${locale.languageCode}_${locale.countryCode}';
        } else {
          code = locale.languageCode;
        }
        return prefs.parseAppLocaleCodeForTest(code);
      }

      const hant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
      expect(roundTrip(hant)?.scriptCode, equals('Hant'));
      expect(roundTrip(hant)?.countryCode, isNull);

      expect(roundTrip(const Locale('zh', 'CN'))?.countryCode, equals('CN'));
      expect(roundTrip(const Locale('en'))?.languageCode, equals('en'));
      expect(roundTrip(const Locale('pt', 'BR'))?.countryCode, equals('BR'));
      // 三段的完整写法
      expect(roundTrip(const Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hant',
        countryCode: 'TW',
      ))?.scriptCode, equals('Hant'));
    });

    test('本地语言名来自各语言自己的写法', () {
      expect(localeNativeName(const Locale('zh')), equals('简体中文'));
      expect(localeNativeName(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')),
          equals('繁體中文'));
      expect(localeNativeName(const Locale('ja')), equals('日本語'));
      expect(localeNativeName(const Locale('ar')), equals('العربية'));
    });

    test('日期格式随语言变化，写库格式保持稳定', () {
      AppLocales.bind(lookupAppLocalizations(const Locale('zh')));
      final zhFull = AppDateUtils.formatFullDate(DateTime(2026, 11, 18));
      final zhWeekday = AppDateUtils.getWeekdayName(DateTime(2026, 11, 18));
      AppLocales.bind(lookupAppLocalizations(const Locale('en')));
      final enFull = AppDateUtils.formatFullDate(DateTime(2026, 11, 18));
      final enWeekday = AppDateUtils.getWeekdayName(DateTime(2026, 11, 18));

      expect(zhFull, contains('2026'));
      expect(enFull, contains('2026'));
      expect(zhFull, isNot(equals(enFull)));
      expect(zhWeekday, isNot(equals(enWeekday)));

      // 写库/比较用的 ISO 格式与语言无关
      final iso = AppDateUtils.dateToString(DateTime(2026, 11, 18));
      expect(iso, equals('2026-11-18'));
      expect(AppDateUtils.stringToDate(iso), equals(DateTime(2026, 11, 18)));
    });

    test('数字格式随语言变化', () {
      AppLocales.bind(lookupAppLocalizations(const Locale('en')));
      expect(AppNumberFormat.decimal1(60.5), equals('60.5'));
      AppLocales.bind(lookupAppLocalizations(const Locale('de')));
      expect(AppNumberFormat.decimal1(60.5), equals('60,5'));
    });

    test('睡眠目标 00:00 写成「午夜前入睡」，不再拼接「次日凌晨」', () {
      AppLocales.bind(lookupAppLocalizations(const Locale('en')));
      final midnight = HabitSettings(
        sleepTargetHour: 0.0,
        waterTargetLiters: 1,
      );
      expect(midnight.sleepTargetDisplay.toLowerCase(), contains('midnight'));

      AppLocales.bind(lookupAppLocalizations(const Locale('zh')));
      expect(midnight.sleepTargetDisplay, '午夜前入睡');

      // 正常时段保持「x 前睡觉」，不带括号说明
      final normal = HabitSettings(sleepTargetHour: 22.5, waterTargetLiters: 1);
      expect(normal.sleepTargetDisplay, isNot(contains('午夜')));
      expect(normal.sleepTargetDisplay, isNot(contains('凌晨')));
    });

    test('带单位的数值文案用占位符，不拼接写死的点号小数', () {
      // 之前体重滚轮/目标显示直接拼 toStringAsFixed，德语下出现
      // 「60.1」与「60,1 kg」并存。这里锁住「随语言变化」的行为。
      final de = lookupAppLocalizations(const Locale('de'));
      AppLocales.bind(de);
      expect(de.weightCompareHint('7 T', AppNumberFormat.decimal1(0.5)),
          contains('0,5'));
    });

    test('ShareImageService.sanitizeFilenamePart 清理危险字符并提供默认回退', () {
      expect(ShareImageService.sanitizeFilenamePart('../Alice/Bob:1?'), 'Alice_Bob_1');
      expect(ShareImageService.sanitizeFilenamePart('   /\\:* '), 'glow');
      expect(ShareImageService.sanitizeFilenamePart('Mina'), 'Mina');
    });
  });

}
