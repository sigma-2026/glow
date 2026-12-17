import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 契约测试：导入 / 清除数据后必须刷新所有的数据 provider。
///
/// 真实事故：设置页导入备份后，数据已经写进 SQLite，
/// 但首页、数据总览、图表仍显示导入前的旧值，
/// 必须杀掉进程重进才能看到数据。
/// 根因是导出/导入服务直接操作数据库，绕过了各模块的 Notifier，
/// 而没有任何地方 invalidate 这些 FutureProvider。
///
/// 修复方式是把「刷新整个世界」收进 lib/core/providers/data_refresh.dart，
/// 由导入和清库两处调用。这个测试保证：
///   1. 每个定义了 FutureProvider 的模块都被刷新到；
///   2. 名单里的 provider 仍然存在（防止改名后静默失效）。
///
/// 新增一个模块或一个 FutureProvider 而忘了加进刷新清单时，
/// 这个测试会直接失败——这正是当年那次事故能溜过去的地方。
void main() {
  /// 定义了数据 provider 的模块目录 → 该模块内所有顶层提供者名。
  ///
  /// 只扫描 FutureProvider（真正缓存数据库查询结果的那种）。
  /// StateProvider / Provider 不缓存异步查询，漏刷新不会导致「数据不显示」。
  const moduleDirs = {
    'weight': 'lib/features/weight/providers/weight_provider.dart',
    'sleep': 'lib/features/sleep/providers/sleep_provider.dart',
    'water': 'lib/features/water/providers/water_provider.dart',
    'meal': 'lib/features/meal/providers/meal_provider.dart',
    'exercise': 'lib/features/exercise/providers/exercise_provider.dart',
    'data_overview':
        'lib/features/data_overview/providers/data_overview_provider.dart',
  };

  late String refreshSource;

  setUpAll(() {
    final file = File('lib/core/providers/data_refresh.dart');
    expect(file.existsSync(), isTrue,
        reason: '刷新入口文件不见了，导入后不刷新会立刻回归');
    refreshSource = file.readAsStringSync();
  });

  group('refreshAllModules 契约', () {
    for (final entry in moduleDirs.entries) {
      test('${entry.key} 模块的所有 FutureProvider 都在刷新清单里', () {
        final providerFile = File(entry.value);
        expect(providerFile.existsSync(), isTrue,
            reason: '${entry.value} 不存在，模块结构变了，请同步更新本测试');

        final source = providerFile.readAsStringSync();

        // 匹配顶层 `final xxxProvider = FutureProvider...`
        final providerPattern =
            RegExp(r'final\s+(\w+Provider)\s*=\s*FutureProvider');
        final names = providerPattern
            .allMatches(source)
            .map((m) => m.group(1)!)
            .toSet();

        expect(names, isNotEmpty,
            reason: '${entry.key} 模块里没扫到任何 FutureProvider，正则可能过时了');

        final missing =
            names.where((name) => !refreshSource.contains(name)).toList()
              ..sort();

        expect(missing, isEmpty,
            reason: '${entry.key} 模块有未纳入刷新清单的 provider：$missing\n'
                '导入/清库后它们会停留在旧值，用户又得杀进程。\n'
                '请把它们加进 lib/core/providers/data_refresh.dart。');
      });
    }

    test('刷新清单里的每个 provider 名字都真实存在', () {
      // 反向检查：防止 provider 改名后清单里留下死名字。
      // 死名字不会报错，只会让「以为刷新了」变成一句空话。
      final pattern = RegExp(r'ref\.invalidate\((\w+Provider)\)');
      final listed = pattern
          .allMatches(refreshSource)
          .map((m) => m.group(1)!)
          .toSet();

      expect(listed, isNotEmpty);

      final allSources = StringBuffer();
      for (final path in moduleDirs.values) {
        allSources.write(File(path).readAsStringSync());
      }
      // 部分被 inflight 的 provider 只在导航/首页里引用，一并查一遍。
      for (final extra in [
        'lib/core/providers/habit_targets_provider.dart',
        // 导入备份会覆盖设置（用户名/目标/主题/语言）与花园，
        // 这几个 Notifier 只在构造时读一次设置，必须一起重建。
        'lib/core/theme/app_theme.dart',
        'lib/core/l10n/app_locales.dart',
        'lib/features/garden/providers/garden_provider.dart',
        'lib/features/fasting/providers/fasting_provider.dart',
      ]) {
        final f = File(extra);
        if (f.existsSync()) allSources.write(f.readAsStringSync());
      }

      final missing = listed
          .where((name) => !allSources.toString().contains('final $name'))
          .toList()
        ..sort();

      expect(missing, isEmpty,
          reason: '刷新清单引用了不存在的 provider：$missing\n'
              '多半是改名后没同步，请更新 data_refresh.dart。');
    });
  });

  group('Provider 本身的可用性', () {
    test('provider 列表非空（防止误删整个文件）', () {
      expect(refreshSource.contains('Future<void> refreshAllModules'), isTrue);
    });
  });
}
