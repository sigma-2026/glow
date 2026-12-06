import 'package:glow_app/core/services/database_service.dart';

/// Mock 数据服务 - 仅用于 Web 开发调试
class MockDataService {
  MockDataService._();

  /// 初始化 2 天的 mock 数据
  static Future<void> initMockData() async {
    final db = DatabaseService.instance;
    
    // 获取今天和昨天的日期
    final now = DateTime.now();
    final today = _formatDate(now);
    final yesterday = _formatDate(now.subtract(const Duration(days: 1)));
    
    final nowStr = now.toIso8601String();
    
    // 体重记录
    await db.insert('weight_records', {
      'id': 'mock_weight_1',
      'date': today,
      'weight': 70.5,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('weight_records', {
      'id': 'mock_weight_2',
      'date': yesterday,
      'weight': 71.0,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    
    // 睡眠记录
    await db.insert('sleep_records', {
      'id': 'mock_sleep_1',
      'date': today,
      'is_early_sleep': 1,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('sleep_records', {
      'id': 'mock_sleep_2',
      'date': yesterday,
      'is_early_sleep': 0,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    
    // 饮水记录
    await db.insert('water_records', {
      'id': 'mock_water_1',
      'date': today,
      'is_enough_water': 1,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('water_records', {
      'id': 'mock_water_2',
      'date': yesterday,
      'is_enough_water': 1,
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    
    // 饮食记录 - 今天
    await db.insert('meal_records', {
      'id': 'mock_meal_1',
      'date': today,
      'meal_type': 'breakfast',
      'image_path': '',
      'note': '燕麦粥 + 鸡蛋',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('meal_records', {
      'id': 'mock_meal_2',
      'date': today,
      'meal_type': 'lunch',
      'image_path': '',
      'note': '鸡胸肉沙拉',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('meal_records', {
      'id': 'mock_meal_3',
      'date': today,
      'meal_type': 'dinner',
      'image_path': '',
      'note': '清蒸鱼 + 蔬菜',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    
    // 饮食记录 - 昨天
    await db.insert('meal_records', {
      'id': 'mock_meal_4',
      'date': yesterday,
      'meal_type': 'breakfast',
      'image_path': '',
      'note': '牛奶 + 面包',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('meal_records', {
      'id': 'mock_meal_5',
      'date': yesterday,
      'meal_type': 'lunch',
      'image_path': '',
      'note': '牛肉面',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('meal_records', {
      'id': 'mock_meal_6',
      'date': yesterday,
      'meal_type': 'snack',
      'image_path': '',
      'note': '水果拼盘',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    
    // 运动记录
    await db.insert('exercise_records', {
      'id': 'mock_exercise_1',
      'date': today,
      'image_path': '',
      'note': '晨跑 5 公里',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
    await db.insert('exercise_records', {
      'id': 'mock_exercise_2',
      'date': yesterday,
      'image_path': '',
      'note': '力量训练 45 分钟',
      'created_at': nowStr,
      'updated_at': nowStr,
    });
  }
  
  static String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}
