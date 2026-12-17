import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/data/models/exercise_record.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/data/models/sleep_record.dart';
import 'package:glow_app/data/models/water_record.dart';
import 'package:glow_app/data/repositories/exercise_repository.dart';
import 'package:glow_app/data/repositories/meal_repository.dart';
import 'package:glow_app/data/repositories/sleep_repository.dart';
import 'package:glow_app/data/repositories/water_repository.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/fasting/logic/fasting_calculator.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';

class _FakeMealRepo extends MealRepository {
  final List<MealRecord> items = [];
  Completer<void>? gate;
  bool shouldThrow = false;

  @override
  Future<List<MealRecord>> getTodayRecords() async =>
      items.where((e) => e.date == AppDateUtils.today).toList();

  @override
  Future<MealRecord> addRecord({
    required String date,
    required MealType mealType,
    required String imagePath,
    String? note,
  }) async {
    if (gate != null) await gate!.future;
    if (shouldThrow) throw StateError('db write failed');
    final now = DateTime.now();
    final record = MealRecord(
      id: 'meal-${items.length + 1}',
      date: date,
      mealType: mealType,
      imagePath: imagePath,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    items.insert(0, record);
    return record;
  }

  @override
  Future<void> deleteRecord(String id) async {
    items.removeWhere((e) => e.id == id);
  }

  @override
  Future<MealRecord> updateNote(String id, String? note) async {
    final trimmed = note?.trim();
    final idx = items.indexWhere((e) => e.id == id);
    if (idx < 0) throw Exception('记录不存在');
    items[idx] = items[idx].copyWith(
      note: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      clearNote: trimmed == null || trimmed.isEmpty,
      updatedAt: DateTime.now(),
    );
    return items[idx];
  }
}

class _FakeExerciseRepo extends ExerciseRepository {
  final List<ExerciseRecord> items = [];
  Completer<void>? gate;
  bool shouldThrow = false;

  @override
  Future<List<ExerciseRecord>> getTodayRecords() async =>
      items.where((e) => e.date == AppDateUtils.today).toList();

  @override
  Future<ExerciseRecord> addRecord({
    required String date,
    required String imagePath,
    String? note,
  }) async {
    if (gate != null) await gate!.future;
    if (shouldThrow) throw StateError('db write failed');
    final now = DateTime.now();
    final record = ExerciseRecord(
      id: 'ex-${items.length + 1}',
      date: date,
      imagePath: imagePath,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    items.insert(0, record);
    return record;
  }

  @override
  Future<void> deleteRecord(String id) async {
    items.removeWhere((e) => e.id == id);
  }

  @override
  Future<ExerciseRecord> updateNote(String id, String? note) async {
    final trimmed = note?.trim();
    final idx = items.indexWhere((e) => e.id == id);
    if (idx < 0) throw Exception('记录不存在');
    items[idx] = items[idx].copyWith(
      note: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      clearNote: trimmed == null || trimmed.isEmpty,
      updatedAt: DateTime.now(),
    );
    return items[idx];
  }
}

class _FakeSleepRepo extends SleepRepository {
  final Map<String, SleepRecord> byDate = {};

  @override
  Future<SleepRecord?> getTodayRecord() async => byDate[AppDateUtils.today];

  @override
  Future<SleepRecord?> getRecordByDate(String date) async => byDate[date];

  @override
  Future<SleepRecord> saveRecord(String date, bool isEarlySleep) async {
    final now = DateTime.now();
    final record = SleepRecord(
      id: 'sleep-$date',
      date: date,
      isEarlySleep: isEarlySleep,
      createdAt: now,
      updatedAt: now,
    );
    byDate[date] = record;
    return record;
  }

  @override
  Future<void> deleteRecord(String id) async {
    byDate.removeWhere((_, v) => v.id == id);
  }
}

class _FakeWaterRepo extends WaterRepository {
  final Map<String, WaterRecord> byDate = {};

  @override
  Future<WaterRecord?> getTodayRecord() async => byDate[AppDateUtils.today];

  @override
  Future<WaterRecord?> getRecordByDate(String date) async => byDate[date];

  @override
  Future<WaterRecord> saveRecord(String date, bool isEnoughWater) async {
    final now = DateTime.now();
    final record = WaterRecord(
      id: 'water-$date',
      date: date,
      isEnoughWater: isEnoughWater,
      createdAt: now,
      updatedAt: now,
    );
    byDate[date] = record;
    return record;
  }

  @override
  Future<void> deleteRecord(String id) async {
    byDate.removeWhere((_, v) => v.id == id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('乐观记录与撤销契约', () {
    test('MealNotifier.addMealByText 在落盘前立即乐观上屏，失败时回滚', () async {
      final repo = _FakeMealRepo();
      final container = ProviderContainer(
        overrides: [mealRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      // 等待初始加载完成
      container.read(mealNotifierProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(mealNotifierProvider).valueOrNull, isEmpty);

      // 卡住写盘，验证乐观上屏立即生效
      repo.gate = Completer<void>();
      final future = container.read(mealNotifierProvider.notifier).addMealByText(
            mealType: MealType.lunch,
            note: 'Salad',
          );
      expect(container.read(mealNotifierProvider).valueOrNull?.length, 1);
      expect(
        container.read(mealNotifierProvider).valueOrNull?.first.id,
        startsWith('pending_'),
      );

      repo.gate!.complete();
      final persisted = await future;
      expect(persisted.id, 'meal-1');
      expect(
        container.read(mealNotifierProvider).valueOrNull?.first.id,
        'meal-1',
      );

      // 写入失败时回滚到之前状态
      repo.gate = null;
      repo.shouldThrow = true;
      await expectLater(
        container.read(mealNotifierProvider.notifier).addMealByText(
              mealType: MealType.dinner,
              note: 'Fail',
            ),
        throwsStateError,
      );
      expect(container.read(mealNotifierProvider).valueOrNull?.length, 1);
    });

    test('ExerciseNotifier.addExerciseCheckIn 支持无图一键打卡与删除撤销', () async {
      final repo = _FakeExerciseRepo();
      final container = ProviderContainer(
        overrides: [exerciseRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      container.read(exerciseNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final created = await container
          .read(exerciseNotifierProvider.notifier)
          .addExerciseCheckIn();
      expect(created.imagePath, isEmpty);
      expect(container.read(exerciseNotifierProvider).valueOrNull?.length, 1);

      await container
          .read(exerciseNotifierProvider.notifier)
          .deleteExercise(created.id);
      expect(container.read(exerciseNotifierProvider).valueOrNull, isEmpty);
    });

    test('updateMealNote 与 updateExerciseNote 支持编辑与清空备注', () async {
      final mealRepo = _FakeMealRepo();
      final exerciseRepo = _FakeExerciseRepo();
      final container = ProviderContainer(
        overrides: [
          mealRepositoryProvider.overrideWithValue(mealRepo),
          exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
        ],
      );
      addTearDown(container.dispose);

      container.read(mealNotifierProvider);
      container.read(exerciseNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final mealNotifier = container.read(mealNotifierProvider.notifier);
      final meal = await mealNotifier.addMealByText(
        mealType: MealType.lunch,
        note: 'Initial salad',
      );
      await mealNotifier.updateMealNote(meal.id, 'Edited salad');
      expect(mealRepo.items.first.note, 'Edited salad');
      await mealNotifier.updateMealNote(meal.id, '   ');
      expect(mealRepo.items.first.note, isNull);

      final exerciseNotifier =
          container.read(exerciseNotifierProvider.notifier);
      final ex = await exerciseNotifier.addExerciseCheckIn(note: 'Morning run');
      await exerciseNotifier.updateExerciseNote(ex.id, '5km run');
      expect(exerciseRepo.items.first.note, '5km run');
      await exerciseNotifier.updateExerciseNote(ex.id, '');
      expect(exerciseRepo.items.first.note, isNull);
    });

    test('MealType.beverage 不自动结束轻断食，而正餐/零食会结束当前断食',
        () async {
      final mealRepo = _FakeMealRepo();
      final container = ProviderContainer(
        overrides: [mealRepositoryProvider.overrideWithValue(mealRepo)],
      );
      addTearDown(container.dispose);

      container.read(mealNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final fastingNotifier = container.read(fastingNotifierProvider.notifier);
      await fastingNotifier.startFastNow(
        at: DateTime.now().subtract(const Duration(hours: 2)),
      );
      try {
        expect(
          computeFastingSnapshot(container.read(fastingNotifierProvider), DateTime.now()).phase,
          FastingPhase.fasting,
        );

        final mealNotifier = container.read(mealNotifierProvider.notifier);
        await mealNotifier.addMealByText(
          mealType: MealType.beverage,
          note: 'Black coffee',
        );
        expect(
          computeFastingSnapshot(container.read(fastingNotifierProvider), DateTime.now()).phase,
          FastingPhase.fasting,
        );

        await mealNotifier.addMealByText(
          mealType: MealType.lunch,
          note: 'Bowl',
        );
        expect(
          computeFastingSnapshot(container.read(fastingNotifierProvider), DateTime.now()).phase,
          FastingPhase.eating,
        );
      } finally {
        await fastingNotifier.clear();
      }
    });

    test('pending 乐观记录尚未落盘时点击撤销删除，应等待写盘完成后删除真实记录',
        () async {
      final mealRepo = _FakeMealRepo();
      final exerciseRepo = _FakeExerciseRepo();
      final container = ProviderContainer(
        overrides: [
          mealRepositoryProvider.overrideWithValue(mealRepo),
          exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
        ],
      );
      addTearDown(container.dispose);

      container.read(mealNotifierProvider);
      container.read(exerciseNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      // Meal: 乐观记录仍在写盘时发起 deleteMeal(pendingId)
      mealRepo.gate = Completer<void>();
      final mealNotifier = container.read(mealNotifierProvider.notifier);
      final mealSaveFuture = mealNotifier.addMealByText(
        mealType: MealType.lunch,
        note: 'Pending undo',
      );
      final pendingMealId =
          container.read(mealNotifierProvider).valueOrNull!.first.id;
      expect(pendingMealId, startsWith('pending_'));

      final mealDeleteFuture = mealNotifier.deleteMeal(pendingMealId);
      mealRepo.gate!.complete();
      await mealSaveFuture;
      await mealDeleteFuture;
      expect(mealRepo.items, isEmpty);
      expect(container.read(mealNotifierProvider).valueOrNull, isEmpty);

      // Exercise: 乐观打卡仍在写盘时发起 deleteExercise(pendingId)
      exerciseRepo.gate = Completer<void>();
      final exerciseNotifier =
          container.read(exerciseNotifierProvider.notifier);
      final exerciseSaveFuture = exerciseNotifier.addExerciseCheckIn();
      final pendingExerciseId =
          container.read(exerciseNotifierProvider).valueOrNull!.first.id;
      expect(pendingExerciseId, startsWith('pending_'));

      final exerciseDeleteFuture =
          exerciseNotifier.deleteExercise(pendingExerciseId);
      exerciseRepo.gate!.complete();
      await exerciseSaveFuture;
      await exerciseDeleteFuture;
      expect(exerciseRepo.items, isEmpty);
      expect(container.read(exerciseNotifierProvider).valueOrNull, isEmpty);
    });

    test('SleepNotifier 与 WaterNotifier 的 restoreToday 正确恢复未记与已记状态',
        () async {
      final sleepRepo = _FakeSleepRepo();
      final waterRepo = _FakeWaterRepo();
      final container = ProviderContainer(
        overrides: [
          sleepRepositoryProvider.overrideWithValue(sleepRepo),
          waterRepositoryProvider.overrideWithValue(waterRepo),
        ],
      );
      addTearDown(container.dispose);

      container.read(sleepNotifierProvider);
      container.read(waterNotifierProvider);
      await Future<void>.delayed(Duration.zero);

      final sleepNotifier = container.read(sleepNotifierProvider.notifier);
      final waterNotifier = container.read(waterNotifierProvider.notifier);

      // 从未记录 → 点是 → 撤销回到 null
      await sleepNotifier.saveSleep(AppDateUtils.today, true);
      expect(container.read(sleepNotifierProvider).valueOrNull?.isEarlySleep,
          isTrue);
      await sleepNotifier.restoreToday(null);
      expect(container.read(sleepNotifierProvider).valueOrNull, isNull);

      // 从已有记录(false) → 改为(true) → 撤销恢复为(false)
      await waterNotifier.saveWater(AppDateUtils.today, false);
      final prevWater = container.read(waterNotifierProvider).valueOrNull;
      await waterNotifier.saveWater(AppDateUtils.today, true);
      expect(container.read(waterNotifierProvider).valueOrNull?.isEnoughWater,
          isTrue);
      await waterNotifier.restoreToday(prevWater);
      expect(container.read(waterNotifierProvider).valueOrNull?.isEnoughWater,
          isFalse);
    });
  });

  group('PreferencesService 启动即进拍照开关', () {
    test('默认关闭，切换后立即生效', () async {
      await PreferencesService.instance.setLaunchToCamera(false);
      expect(PreferencesService.instance.getLaunchToCamera(), isFalse);

      await PreferencesService.instance.setLaunchToCamera(true);
      expect(PreferencesService.instance.getLaunchToCamera(), isTrue);

      await PreferencesService.instance.setLaunchToCamera(false);
      expect(PreferencesService.instance.getLaunchToCamera(), isFalse);
    });
  });
}
