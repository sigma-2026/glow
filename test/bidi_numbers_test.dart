import 'package:flutter_test/flutter_test.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/data/models/exercise_record.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/data/models/sleep_record.dart';
import 'package:glow_app/data/models/water_record.dart';

/// 本文件锁住一个曾经被全量测试漏掉、靠截图才发现的缺陷类别：
/// **「数字 + 单位 / 分子分母」在阿拉伯语（RTL）下被 bidi 重排。**
///
/// 见 docs/audit-2026-11-29 的 B-1。当时的实际表现：
/// - 首页植物进度 `13/30` 显示成 `30/31`
/// - 今日记录 `3 / 5` 显示成 `5 / 3`
/// - 体重行 `59.5 kg` 显示成 `kg 59.5`
///
/// 这些字符串都是**手写拼接**出来的，绕过了 ARB；ARB 校验脚本只检查
/// 模板 key 与占位符，管不到这种运行时字符串。所以在这里用测试兜住。
void main() {
  group('RTL 数字隔离（ltrNumber）', () {
    test('返回值被 LRI/PDI 包裹，用户看到的内容不变', () {
      for (final text in ['13/30', '3 / 5', '59.5 kg', '+0.2 kg', '−1.2 kg']) {
        final wrapped = ltrNumber(text);
        expect(hasBidiIsolation(wrapped), isTrue,
            reason: '"$text" 必须被隔离，否则 RTL 下会被重排');
        expect(stripBidiIsolates(wrapped), text,
            reason: '隔离不能改变用户看到的文字');
      }
    });

    test('隔离符是 LRI/PDI（U+2066/U+2069），不是 RLI', () {
      // 实测：RLI(U+2067) 对「全中性字符」不生效，'3 / 5' 仍是 '5 / 3'；
      // LRI(U+2066) 才能把整段钉成 LTR。换引擎后请重跑，别只改断言。
      final wrapped = ltrNumber('3 / 5');
      expect(wrapped.codeUnitAt(0), 0x2066);
      expect(wrapped.codeUnitAt(wrapped.length - 1), 0x2069);
    });
  });

  group('正负号（signed1）', () {
    test('正数带 +，负数带真正的减号 U+2212，零不带符号', () {
      expect(AppNumberFormat.signed1(0.4), startsWith('+'));
      expect(AppNumberFormat.signed1(-0.4), startsWith('−'));
      expect(AppNumberFormat.signed1(-0.4).contains('-'), isFalse,
          reason: '负号要用 U+2212，不能用连字符');
      expect(AppNumberFormat.signed1(0), '0.0',
          reason: 'decimal1 固定一位小数，零就是 0.0（不带符号）');
    });

    test('负数的绝对值不会被丢掉', () {
      // docs/audit-2026-11-29 B-3：图表把 -0.4 渲染成了 '+0.4'
      final text = AppNumberFormat.signed1(-1.2);
      expect(stripBidiIsolates(text), '−1.2');
    });
  });

  group('目标剩余天数（WeightGoal.daysRemaining）', () {
    test('按日历日相减，不因「不到 24 小时」少算一天', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      // 10 个日历日之后
      final deadline = today.add(const Duration(days: 10));
      final goal = WeightGoal(target: 60, deadline: deadline);

      // 旧实现用 deadline.difference(now).inDays，会得到 9
      expect(goal.daysRemaining, 10);
    });

    test('没有截止日时返回 null', () {
      expect(WeightGoal(target: 60).daysRemaining, isNull);
    });

    test('已过期时返回负数', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final goal = WeightGoal(
        target: 60,
        deadline: today.subtract(const Duration(days: 3)),
      );
      expect(goal.daysRemaining, -3);
    });
  });

  group('体重展示单位（WeightUnit）', () {
    test('kg 与 lb 互转保留 1 位小数精度', () {
      expect(WeightUnit.kg.fromKg(60.0), 60.0);
      expect(WeightUnit.kg.toKg(60.0), 60.0);

      final lb = WeightUnit.lb.fromKg(60.0);
      expect(lb, closeTo(132.3, 0.05));
      expect(WeightUnit.lb.toKg(lb), closeTo(60.0, 0.1));
    });

    test('lb 显示值经 toKg 往返后不变（步进不漂移）', () {
      for (var tenths = 440; tenths <= 6600; tenths++) {
        final display = tenths / 10;
        expect(
          WeightUnit.lb.fromKg(WeightUnit.lb.toKg(display)),
          display,
          reason: '$display lb',
        );
      }
    });

    test('format 与 formatSignedDelta 输出被 LRI/PDI 包裹且使用 U+2212 减号', () {
      final formatted = WeightUnit.lb.format(60.0);
      expect(hasBidiIsolation(formatted), isTrue);
      expect(stripBidiIsolates(formatted), '132.3 lb');

      final positive = WeightUnit.lb.formatSignedDelta(1.0);
      expect(stripBidiIsolates(positive), '+2.2 lb');

      final negative = WeightUnit.lb.formatSignedDelta(-1.0);
      final plainNeg = stripBidiIsolates(negative);
      expect(plainNeg, startsWith('−'));
      expect(plainNeg.contains('-'), isFalse);
      expect(plainNeg, '−2.2 lb');
    });
  });

  group('回归校验：percent1 / WeightGoal.isExpired / HealthTagUtils', () {
    test('AppNumberFormat.percent1 输出被 LRI/PDI 包裹', () {
      final wrapped = AppNumberFormat.percent1(87.5);
      expect(hasBidiIsolation(wrapped), isTrue);
      expect(stripBidiIsolates(wrapped), contains('87.5'));
    });

    test('WeightGoal.isExpired 截止日当天不算过期，次日才过期', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final dueToday = WeightGoal(target: 60, deadline: today);
      final expiredYesterday = WeightGoal(
        target: 60,
        deadline: today.subtract(const Duration(days: 1)),
      );
      expect(dueToday.isExpired, isFalse);
      expect(expiredYesterday.isExpired, isTrue);
    });

    test('HealthTagUtils.calculateDailyScore 落在 0..100 且尊重零食饮料手动标签', () {
      final t = DateTime(2026, 12, 17, 12, 0);
      final goodMeal = MealRecord(
        id: 'm1',
        date: '2026-12-17',
        mealType: MealType.lunch,
        imagePath: '',
        healthTag: HealthTag.good,
        createdAt: t,
        updatedAt: t,
      );
      final healthySnack = MealRecord(
        id: 'm2',
        date: '2026-12-17',
        mealType: MealType.snack,
        imagePath: '',
        healthTag: HealthTag.good,
        createdAt: t,
        updatedAt: t,
      );
      final defaultSnack = MealRecord(
        id: 'm3',
        date: '2026-12-17',
        mealType: MealType.snack,
        imagePath: '',
        createdAt: t,
        updatedAt: t,
      );
      expect(HealthTagUtils.getMealRecordTag(healthySnack), HealthTag.good);
      expect(HealthTagUtils.getMealRecordTag(defaultSnack), HealthTag.bad);

      final maxScore = HealthTagUtils.calculateDailyScore(
        meals: [goodMeal, healthySnack],
        exercises: [
          ExerciseRecord(
            id: 'e1',
            date: '2026-12-17',
            imagePath: '',
            createdAt: t,
            updatedAt: t,
          ),
        ],
        sleep: SleepRecord(
          id: 's1',
          date: '2026-12-17',
          isEarlySleep: true,
          createdAt: t,
          updatedAt: t,
        ),
        water: WaterRecord(
          id: 'w1',
          date: '2026-12-17',
          isEnoughWater: true,
          createdAt: t,
          updatedAt: t,
        ),
      );
      expect(maxScore, 100);

      final neutralScore = HealthTagUtils.calculateDailyScore(
        meals: const [],
        exercises: const [],
        sleep: null,
        water: null,
      );
      expect(neutralScore, 50);

      final minScore = HealthTagUtils.calculateDailyScore(
        meals: [defaultSnack],
        exercises: const [],
        sleep: SleepRecord(
          id: 's2',
          date: '2026-12-17',
          isEarlySleep: false,
          createdAt: t,
          updatedAt: t,
        ),
        water: WaterRecord(
          id: 'w2',
          date: '2026-12-17',
          isEnoughWater: false,
          createdAt: t,
          updatedAt: t,
        ),
      );
      // 只有运动未记录=中性(50*20=1000)，其余均 bad(0) -> 1000/100 = 10
      expect(minScore, 10);
    });
  });
}
