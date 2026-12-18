import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/presentation/garden_sheet.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_motion.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_view.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/quick_record/presentation/fast_camera_page.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';

/// 今日记录工作台（植物 + 五项就地 1-Tap 记录）
///
/// 首页**不展示照片**，保持画面安静干净；
/// 但每行右侧都提供**就地快捷记录**：
/// - 饮食 / 运动：点相机直入极速取景，快门即记完；运动还可一键无图打卡
/// - 睡眠 / 饮水：右侧直接「是 / 否」单点落盘（带 4 秒可撤销）
/// - 体重：就地展开步进条（±0.5 / ±0.1），两下确认
/// 点击行左侧仍进入对应模块详情页查看历史与照片。
class TodayRecordsSummary extends ConsumerStatefulWidget {
  const TodayRecordsSummary({super.key});

  @override
  ConsumerState<TodayRecordsSummary> createState() =>
      _TodayRecordsSummaryState();
}

class _TodayRecordsSummaryState extends ConsumerState<TodayRecordsSummary> {
  bool _weightExpanded = false;
  double _draftWeight = 60.0;

  /// 进入步进条后是否真的调过数值。没有任何体重记录（也没有历史体重）时，
  /// 初始 60.0 只是占位值，没调过就点 ✓ 等于凭空写一条体重，必须拦住。
  /// 已有今日/历史体重的用户沿用原值直接点 ✓ 视为确认，不拦。
  bool _weightTouched = false;
  double? _weightDraftBase;

  /// 「是/否」再点已选项 = 删除。手快连点两下「是」会被当成「记了又删」，
  /// 所以同一切换 600ms 内的第二次点击直接忽略。
  int _lastSleepToggleMs = 0;
  int _lastWaterToggleMs = 0;
  int _lastExerciseLogMs = 0;
  static const int _toggleDebounceMs = 600;

  /// 没有可沿用的体重时，点数字或 ✓ 都直接弹数字键盘输入；保存后收起步进条。
  Future<void> _typeWeight() async {
    final weightUnit = ref.read(weightUnitProvider);
    final weight = ref.read(todayWeightProvider).valueOrNull;
    final typedKg = await showWeightNumericInputDialog(
      context,
      initialWeightKg: _weightDraftBase ?? _draftWeight,
      unit: weightUnit,
    );
    if (typedKg == null || !mounted) return;
    setState(() {
      _draftWeight = typedKg;
      _weightTouched = true;
      _weightExpanded = false;
    });
    final previous = weight;
    final weightNotifier = ref.read(weightNotifierProvider.notifier);
    HapticFeedback.mediumImpact();
    await weightNotifier.saveWeight(AppDateUtils.today, typedKg);
    if (!context.mounted) return;
    showUndoSnackBar(
      context,
      message: context.l10n.recordWeightSaved,
      onUndo: () => weightNotifier.restoreToday(previous),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final gt = context.glowText;
    final weight = ref.watch(todayWeightProvider).valueOrNull;
    final latestWeight = ref.watch(latestWeightProvider).valueOrNull;
    // 直接 watch Notifier，确保乐观写入在 0ms 首帧立刻反映到计数与圆点
    final meals = ref.watch(mealNotifierProvider).valueOrNull ?? const [];
    final exercises =
        ref.watch(exerciseNotifierProvider).valueOrNull ?? const [];
    final sleep = ref.watch(sleepNotifierProvider).valueOrNull;
    final water = ref.watch(waterNotifierProvider).valueOrNull;
    final targets = ref.watch(habitTargetsProvider).valueOrNull ??
        (
          sleepHour: 0.0,
          waterLiters: 1.0,
        );
    final weightUnit = ref.watch(weightUnitProvider);

    final l10n = context.l10n;
    final isLargeText = MediaQuery.textScalerOf(context).scale(14) > 20;

    // 首页回答「今天记了吗」：诚实记录「否」也属于已记录，不惩罚坦诚记录的用户
    final doneCount = [
      weight != null,
      meals.isNotEmpty,
      exercises.isNotEmpty,
      sleep != null,
      water != null,
    ].where((v) => v).length;

    final garden = ref.watch(gardenViewProvider);
    // 记录变化时推进生长（副作用，不放 provider body）
    ref.watch(gardenSettlementProvider);
    // 还没领植物时花园排到 5 项记录之后：新用户第一眼先看到「今天记了哪些」，
    // 植物空盆排在标题之上会像一张营销卡挡在核心功能前面。
    final justMatured =
        ref.read(gardenNotifierProvider.notifier).justMaturedSpecies;
    final gardenFirst = garden.hasPlant || justMatured != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (gardenFirst) ...[
            _buildGardenRow(context, ref, garden),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Text(
                l10n.homeTodayRecords,
                style: gt.sectionTitle.copyWith(color: c.ink),
              ),
              const Spacer(),
              Text(
                ltrNumber('$doneCount / 5'),
                // 5/5 时用深绿：success（#7BA688）当文字对白底只有 2.6:1
                style: gt.caption.copyWith(
                  color: doneCount == 5 ? c.successText : c.inkTertiary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 1. 体重：左侧看趋势，右侧就地展开步进
          _buildActionRow(
            context,
            isLargeText: isLargeText,
            label: l10n.moduleWeight,
            value: weight == null
                ? l10n.commonNotRecorded
                : weightUnit.format(weight.weight),
            done: weight != null,
            color: GlowColors.weight,
            route: AppRouter.weight,
            trailing: _ActionPill(
              icon: _weightExpanded
                  ? Icons.expand_less_rounded
                  : Icons.tune_rounded,
              semanticLabel: weight != null
                  ? '${l10n.moduleWeight} ${weightUnit.format(weight.weight)}, ${l10n.homeWeightAdjust}'
                  : (latestWeight != null
                      ? '${l10n.moduleWeight} ${weightUnit.format(latestWeight.weight)}, ${l10n.homeWeightAdjust}'
                      : '${l10n.moduleWeight}, ${l10n.homeWeightAdjust}'),
              // 已记录时左侧主值已经是「60.0 kg」，胶囊里再报一遍数字
              // 既重复又挤掉了动作含义；改成动词「记体重/调整」。
              // 完整数值仍留在 semanticLabel 里给读屏。
              label: weight != null
                  ? l10n.homeWeightAdjust
                  : (latestWeight != null
                      ? '${ltrNumber(weightUnit.formatValue(latestWeight.weight))} ${weightUnit.localizedSymbol}'
                      : l10n.homeWeightLog),
              active: weight != null,
              activeColor: c.weightText,
              activeSoftColor: c.weightSoft,
              onTap: () {
                setState(() {
                  if (!_weightExpanded) {
                    _weightDraftBase = weight?.weight ?? latestWeight?.weight;
                    _draftWeight = _weightDraftBase ?? 60.0;
                    _weightTouched = false;
                  }
                  _weightExpanded = !_weightExpanded;
                });
              },
            ),
          ),

          // 就地体重步进抽屉
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _weightExpanded
                ? _InlineWeightStepper(
                    weightKg: _weightDraftBase == null && !_weightTouched
                        ? null
                        : _draftWeight,
                    unit: weightUnit,
                    onTapNumber: () => _typeWeight(),
                    onChanged: (vKg) => setState(() {
                      _draftWeight = vKg;
                      _weightTouched = true;
                    }),
                    onSave: () async {
                      if (_weightDraftBase == null && !_weightTouched) {
                        // 没有可沿用的体重且没调过：60.0 只是占位，点 ✓ 直接弹键盘输入
                        await _typeWeight();
                        return;
                      }
                      final previous = weight;
                      final target = _draftWeight;
                      final weightNotifier =
                          ref.read(weightNotifierProvider.notifier);
                      HapticFeedback.mediumImpact();
                      setState(() => _weightExpanded = false);
                      await weightNotifier.saveWeight(
                        AppDateUtils.today,
                        target,
                      );
                      if (!context.mounted) return;
                      showUndoSnackBar(
                        context,
                        message: l10n.recordWeightSaved,
                        onUndo: () => weightNotifier.restoreToday(previous),
                      );
                    },
                  )
                : const SizedBox.shrink(),
          ),

          const SizedBox(height: 4),

          // 2. 饮食：左侧看饮食页，右侧直开极速拍照（长按进补录面板）
          _buildActionRow(
            context,
            isLargeText: isLargeText,
            label: l10n.moduleMeal,
            value: meals.isEmpty
                ? l10n.commonNotRecorded
                : (meals.any((m) => m.imagePath.isNotEmpty)
                    ? l10n.homeRecordsWithPhoto(meals.length)
                    : l10n.homeRecords(meals.length)),
            done: meals.isNotEmpty,
            color: GlowColors.meal,
            route: AppRouter.meal,
            trailing: _IconPill(
              icon: Icons.photo_camera_outlined,
              semanticLabel: '${l10n.moduleMeal}: ${l10n.recordCapture}',
              color: c.coralText,
              bgColor: c.coralSoft,
              onTap: () => launchFastCaptureAndSave(
                context,
                ref,
                initialMode: FastCameraMode.meal,
              ),
              onLongPress: () => showGlowRecordSheet(
                context,
                initialType: GlowRecordType.meal,
                stayOpenForNext: true,
              ),
            ),
          ),
          const SizedBox(height: 4),

          // 3. 运动：左侧看运动页，右侧「无图一键打卡 + 拍照」
          _buildActionRow(
            context,
            isLargeText: isLargeText,
            label: l10n.moduleExercise,
            value: exercises.isEmpty
                ? l10n.commonNotRecorded
                : (exercises.any((e) => e.imagePath.isNotEmpty)
                    ? l10n.homeRecordsWithPhoto(exercises.length)
                    : l10n.homeRecords(exercises.length)),
            done: exercises.isNotEmpty,
            color: GlowColors.exercise,
            route: AppRouter.exercise,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _IconPill(
                  icon: Icons.check_rounded,
                  // 与相机按钮同尺寸的图标胶囊：各语言里「记运动」/「Eintragen」/
                  // 「Registrar」都太长，会把这一行挤歪；语义交给读屏标签。
                  semanticLabel: l10n.exerciseCheckIn,
                  color: c.successText,
                  bgColor: c.exerciseSoft,
                  // 长按默认会回落成 tap 再写一条；吞掉长按，避免误触多记。
                  onLongPress: () {},
                  onTap: () async {
                    // 手快连点两下 Log 不应记成两次运动；同时 Notifier 内
                    // 还有 60 秒同源去重兜底。
                    final nowMs = DateTime.now().millisecondsSinceEpoch;
                    if (nowMs - _lastExerciseLogMs < _toggleDebounceMs) return;
                    _lastExerciseLogMs = nowMs;
                    HapticFeedback.mediumImpact();
                    final exerciseNotifier =
                        ref.read(exerciseNotifierProvider.notifier);
                    final messenger = ScaffoldMessenger.of(context);
                    final saveFuture = exerciseNotifier.addExerciseCheckIn();
                    unawaited(saveFuture.then<void>((_) {}, onError: (Object e) {
                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: GlowColors.danger,
                          content: Text(l10n.commonSaveFailed('$e')),
                        ),
                      );
                    }));
                    showUndoSnackBarWithMessenger(
                      messenger,
                      l10n: l10n,
                      message: l10n.homeLoggedItem(l10n.moduleExercise),
                      onUndo: () async {
                        try {
                          final created = await saveFuture;
                          await exerciseNotifier.deleteExercise(created.id);
                        } catch (_) {}
                      },
                      extraActionLabel: l10n.cameraAddNote,
                      onExtraAction: () async {
                        final dialogContext = glowNavigatorKey.currentContext;
                        if (dialogContext == null || !dialogContext.mounted) {
                          return;
                        }
                        final result =
                            await showExerciseNoteDialog(dialogContext);
                        if (result == null) return;
                        try {
                          final created = await saveFuture;
                          await exerciseNotifier.updateExerciseNote(
                            created.id,
                            result,
                          );
                        } catch (e) {
                          messenger.hideCurrentSnackBar();
                          messenger.showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: GlowColors.danger,
                              content: Text(l10n.commonSaveFailed('$e')),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
                const SizedBox(width: 6),
                _IconPill(
                  icon: Icons.photo_camera_outlined,
                  semanticLabel: '${l10n.moduleExercise}: ${l10n.recordCapture}',
                  color: c.inkOnWarm,
                  bgColor: c.sunken,
                  onTap: () => launchFastCaptureAndSave(
                    context,
                    ref,
                    initialMode: FastCameraMode.exercise,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),

          // 4. 睡眠：左侧看睡眠页，右侧 1-Tap「是 / 否」（再点已选项可取消）
          _buildActionRow(
            context,
            isLargeText: isLargeText,
            label: l10n.moduleSleep,
            value: sleep == null
                ? l10n.commonNotRecorded
                : (sleep.isEarlySleep
                    ? l10n.commonAchieved
                    : l10n.commonNotAchieved),
            // 未记录时目标只做次级提示：主值必须是「未记录」，
            // 否则和已记录的「达标/未达标」混在一起，第一眼看不出记没记。
            hint: sleep == null ? formatSleepTargetLabel(targets.sleepHour) : null,
            recorded: sleep != null,
            done: sleep?.isEarlySleep ?? false,
            color: GlowColors.sleep,
            route: AppRouter.sleep,
            trailing: _BinaryQuickToggle(
              groupLabel: l10n.moduleSleep,
              selectedValue: sleep?.isEarlySleep,
              yesLabel: l10n.recordSleepGood,
              noLabel: l10n.recordSleepBad,
              // Yes 选中用统一的语义绿，而不是睡眠模块的棕褐/饮水的黄褐：
              // 后两者承载白字对比度不足，且与「达标」语义无关。
              yesColor: c.yesSelected,
              onSelect: (value) async {
                final nowMs = DateTime.now().millisecondsSinceEpoch;
                if (nowMs - _lastSleepToggleMs < _toggleDebounceMs) return;
                _lastSleepToggleMs = nowMs;
                HapticFeedback.selectionClick();
                final previous = sleep;
                final sleepNotifier = ref.read(sleepNotifierProvider.notifier);
                try {
                  if (previous != null && previous.isEarlySleep == value) {
                    await sleepNotifier.restoreToday(null);
                    if (!context.mounted) return;
                    showUndoSnackBar(
                      context,
                      message: l10n.commonDeleted,
                      onUndo: () => sleepNotifier.restoreToday(previous),
                    );
                    return;
                  }
                  await sleepNotifier.saveSleep(AppDateUtils.today, value);
                  if (!context.mounted) return;
                  showUndoSnackBar(
                    context,
                    message: l10n.recordSleepSaved,
                    onUndo: () => sleepNotifier.restoreToday(previous),
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: GlowColors.danger,
                      content: Text(l10n.commonSaveFailed('$e')),
                    ),
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 4),

          // 5. 饮水：左侧看饮水页，右侧 1-Tap「是 / 否」（再点已选项可取消）
          _buildActionRow(
            context,
            isLargeText: isLargeText,
            label: l10n.moduleWater,
            value: water == null
                ? l10n.commonNotRecorded
                : (water.isEnoughWater
                    ? l10n.commonAchieved
                    : l10n.commonNotAchieved),
            // 写明这是目标值：只写「1 L」会被读成已记录的饮水量
            hint: water == null
                ? '${l10n.commonGoalLabel} ${formatWaterTargetLabel(targets.waterLiters)}'
                : null,
            recorded: water != null,
            done: water?.isEnoughWater ?? false,
            color: GlowColors.water,
            route: AppRouter.water,
            trailing: _BinaryQuickToggle(
              groupLabel: l10n.moduleWater,
              selectedValue: water?.isEnoughWater,
              yesLabel: l10n.recordWaterGood,
              noLabel: l10n.recordWaterBad,
              yesColor: c.yesSelected,
              onSelect: (value) async {
                final nowMs = DateTime.now().millisecondsSinceEpoch;
                if (nowMs - _lastWaterToggleMs < _toggleDebounceMs) return;
                _lastWaterToggleMs = nowMs;
                HapticFeedback.selectionClick();
                final previous = water;
                final waterNotifier = ref.read(waterNotifierProvider.notifier);
                try {
                  if (previous != null && previous.isEnoughWater == value) {
                    await waterNotifier.restoreToday(null);
                    if (!context.mounted) return;
                    showUndoSnackBar(
                      context,
                      message: l10n.commonDeleted,
                      onUndo: () => waterNotifier.restoreToday(previous),
                    );
                    return;
                  }
                  await waterNotifier.saveWater(AppDateUtils.today, value);
                  if (!context.mounted) return;
                  showUndoSnackBar(
                    context,
                    message: l10n.recordWaterSaved,
                    onUndo: () => waterNotifier.restoreToday(previous),
                  );
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: GlowColors.danger,
                      content: Text(l10n.commonSaveFailed('$e')),
                    ),
                  );
                }
              },
            ),
          ),
          if (!gardenFirst) ...[
            const SizedBox(height: 10),
            Divider(height: 1, thickness: 1, color: c.hairline),
            const SizedBox(height: 12),
            _buildGardenRow(context, ref, garden),
          ],
        ],
      ),
    );
  }

  Widget _buildActionRow(
    BuildContext context, {
    required bool isLargeText,
    required String label,
    required String value,
    required bool done,
    bool? recorded,
    required Color color,
    required String route,
    required Widget trailing,
    String? hint,
  }) {
    final c = context.glowColors;
    final gt = context.glowText;
    final isRecorded = recorded ?? done;

    final leftInfo = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.pushNamed(context, route);
        },
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: done
                      ? color
                      : (isRecorded ? c.inkTertiary : c.hairline),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: gt.body.copyWith(
                        color: isRecorded ? c.ink : c.inkSecondary,
                        fontWeight: isRecorded ? FontWeight.w600 : FontWeight.w500,
                        height: 1.25,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        text: value,
                        children: [
                          if (hint != null && hint.isNotEmpty)
                            TextSpan(
                              text: ' · $hint',
                              style: TextStyle(color: c.inkTertiary),
                            ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: gt.label.copyWith(
                        color: done ? c.inkOnWarm : c.inkSecondary,
                        fontWeight: done ? FontWeight.w500 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (isLargeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          leftInfo,
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: trailing,
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: leftInfo),
        const SizedBox(width: 8),
        trailing,
      ],
    );
  }

  /// 首页的植物牌。呼吸与阶段跃迁都在 PlantTile 内部处理。
  Widget _buildPlantTile(BuildContext context, GardenView garden) {
    return PlantTile(
      species: garden.species!,
      stage: garden.stage,
      size: 46,
      animated: true,
    );
  }

  Widget _buildJustMaturedTile(
    BuildContext context,
    WidgetRef ref,
    PlantSpecies species,
  ) {
    final notifier = ref.read(gardenNotifierProvider.notifier);

    return MaturityCelebration(
      play: true,
      glowColor: GlowColors.honey,
      onCompleted: () {
        if (!context.mounted) return;
        HapticFeedback.heavyImpact();
        notifier.clearJustMatured();
      },
      child: PlantTile(
        species: species,
        stage: kPlantStageThresholds.length - 1,
        size: 46,
        animated: true,
      ),
    );
  }

  String _gardenTitle(BuildContext context, WidgetRef ref, GardenView garden) {
    final justMatured =
        ref.read(gardenNotifierProvider.notifier).justMaturedSpecies;
    if (justMatured != null) return justMatured.label;
    if (garden.hasPlant) return garden.species!.label;
    return context.l10n.plantChooseTitle;
  }

  Widget _buildGardenRow(
    BuildContext context,
    WidgetRef ref,
    GardenView garden,
  ) {
    final c = context.glowColors;
    final l10n = context.l10n;
    final justMatured =
        ref.read(gardenNotifierProvider.notifier).justMaturedSpecies;

    // 读屏拿到的应是完整标题+说明，而不是被省略号截断后的文本。
    // 分隔符走语义停顿（逗号）：英文的「. 」在中文里会变成半角句点夹空格。
    final gardenSemantic = (justMatured != null || garden.isMature)
        ? '${_gardenTitle(context, ref, garden)}, ${l10n.plantMatureHint}'
        : (garden.hasPlant
            ? '${_gardenTitle(context, ref, garden)}, ${l10n.plantProgressDays(garden.grownDays, kPlantRoundTarget)}'
            : '${_gardenTitle(context, ref, garden)}, ${l10n.plantChooseSubtitle}');

    return GlowPressable(
      semanticLabel: gardenSemantic,
      onTap: () => showGardenSheet(context),
      child: Row(
        children: [
          if (justMatured != null)
            _buildJustMaturedTile(context, ref, justMatured)
          else if (garden.hasPlant)
            _buildPlantTile(context, garden)
          else
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: GlowColors.honey.withValues(alpha: 0.45),
                  width: 1.2,
                ),
              ),
              child: const EmptyPotTile(size: 46),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _gardenTitle(context, ref, garden),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 5),
                if (justMatured != null || garden.isMature)
                  Text(
                    l10n.plantMatureHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: c.successText,
                    ),
                  )
                else if (garden.hasPlant)
                  Row(
                    children: [
                      Expanded(
                        child: PlantProgressBar(
                          progress: garden.progress,
                          height: 4,
                          color: GlowColors.exercise,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.plantProgressDays(garden.grownDays, kPlantRoundTarget),
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    l10n.plantChooseSubtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 11,
                      height: 1.35,
                      color: c.inkSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.chevron_right,
            size: 18,
            color: c.inkTertiary,
            textDirection: Directionality.of(context),
          ),
        ],
      ),
    );
  }
}

/// 胶囊图标快捷按钮（饮食拍照 / 运动打卡 / 运动拍照）
class _IconPill extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _IconPill({
    required this.icon,
    required this.semanticLabel,
    required this.color,
    required this.bgColor,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return GlowPressable(
      semanticLabel: semanticLabel,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 18, color: color),
      ),
    );
  }
}

/// 体重触发胶囊
class _ActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String semanticLabel;
  final bool active;
  final Color activeColor;
  final Color activeSoftColor;
  final VoidCallback onTap;

  const _ActionPill({
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.active,
    required this.activeColor,
    required this.activeSoftColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return GlowPressable(
      semanticLabel: semanticLabel,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active ? activeSoftColor : c.sunken,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: GlowFonts.display,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? activeColor : c.inkOnWarm,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              icon,
              size: 15,
              color: active ? activeColor : c.inkTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 睡眠 / 饮水：行内 1-Tap「是 / 否」双选胶囊
class _BinaryQuickToggle extends StatelessWidget {
  final String groupLabel;
  final bool? selectedValue;
  final Color yesColor;
  final ValueChanged<bool> onSelect;

  /// 「是」和「否」在具体场景下的说法（如睡眠：睡得不错 / 睡得不好）。
  /// 通用「是 / 否」放在睡眠和饮水行里，用户得先回想问题是什么。
  final String yesLabel;
  final String noLabel;

  const _BinaryQuickToggle({
    required this.groupLabel,
    required this.selectedValue,
    required this.yesColor,
    required this.onSelect,
    required this.yesLabel,
    required this.noLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final yesSelected = selectedValue == true;
    final noSelected = selectedValue == false;

    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleChip(
            label: yesLabel,
            semanticLabel: '$groupLabel: $yesLabel',
            selected: yesSelected,
            selectedBg: yesColor,
            selectedFg: Colors.white,
            unselectedFg: c.inkOnWarm,
            onTap: () => onSelect(true),
          ),
          const SizedBox(width: 2),
          _ToggleChip(
            label: noLabel,
            semanticLabel: '$groupLabel: $noLabel',
            selected: noSelected,
            selectedBg: c.surface,
            selectedFg: c.ink,
            unselectedFg: c.inkTertiary,
            borderColor: noSelected ? c.hairline : null,
            onTap: () => onSelect(false),
          ),
        ],
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final bool selected;
  final Color selectedBg;
  final Color selectedFg;
  final Color unselectedFg;
  final Color? borderColor;
  final VoidCallback onTap;

  const _ToggleChip({
    required this.label,
    required this.semanticLabel,
    required this.selected,
    required this.selectedBg,
    required this.selectedFg,
    required this.unselectedFg,
    required this.onTap,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: GlowPressable(
      haptic: false,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? selectedBg : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: borderColor != null ? Border.all(color: borderColor!) : null,
        ),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? selectedFg : unselectedFg,
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// 就地体重步进器：±coarse / ±fine（支持长按连续调节）+ 一键保存
class _InlineWeightStepper extends StatefulWidget {
  /// null = 还没有可沿用的体重，显示「--」占位，点数字直接弹输入框
  final double? weightKg;
  final WeightUnit unit;
  final ValueChanged<double> onChanged;
  final VoidCallback onTapNumber;
  final VoidCallback onSave;

  const _InlineWeightStepper({
    required this.weightKg,
    required this.unit,
    required this.onChanged,
    required this.onTapNumber,
    required this.onSave,
  });

  @override
  State<_InlineWeightStepper> createState() => _InlineWeightStepperState();
}

class _InlineWeightStepperState extends State<_InlineWeightStepper> {
  Timer? _holdTimer;
  int _ticks = 0;
  late double _cursorDisplay;

  double get _currentKg => widget.weightKg ?? 60.0;

  void _step(double deltaDisplay) {
    final current = widget.unit.fromKg(_currentKg);
    final next = double.parse((current + deltaDisplay).toStringAsFixed(1));
    if (next >= widget.unit.minDisplay && next <= widget.unit.maxDisplay) {
      HapticFeedback.selectionClick();
      widget.onChanged(widget.unit.toKg(next));
    }
  }

  void _startHold(int direction) {
    HapticFeedback.selectionClick();
    _ticks = 0;
    _holdTimer?.cancel();
    _cursorDisplay = widget.unit.fromKg(_currentKg);
    _applyCursor(direction * widget.unit.fineStep);
    // 长按先细后快，但最快只到 2×fine（约 2 kg/s）：原先最后阶段按 coarse/80ms
    // 冲到 6.25 kg/s，用户想停在某个数根本停不住。
    _holdTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
      _ticks++;
      final fine = widget.unit.fineStep;
      final step = _ticks < 6 ? fine : fine * 2;
      _applyCursor(direction * step);
    });
  }

  void _applyCursor(double deltaDisplay) {
    final next =
        double.parse((_cursorDisplay + deltaDisplay).toStringAsFixed(1));
    if (next >= widget.unit.minDisplay && next <= widget.unit.maxDisplay) {
      _cursorDisplay = next;
      widget.onChanged(widget.unit.toKg(next));
    }
  }

  void _stopHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final coarse = widget.unit.coarseStep;
    final coarseLabel = AppNumberFormat.compact(coarse);

    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: c.sunkener,
        borderRadius: BorderRadius.circular(14),
      ),
      // 整行跟随界面方向（阿语下从右往左）：之前外面包了一层
      // Directionality(ltr)，阿语用户会看到「− 减号按钮」跑到左侧，
      // 与整页的 RTL 阅读顺序相反。数值本身与「−0.5 / +0.5」这类
      // 数字+符号用 ltrNumber 钉成 LTR 整体，避免 bidi 重排成「0.5−」。
      child: Row(
        children: [
          _StepTextChip(
              semanticLabel: context.l10n.recordWeightDecreaseBy(coarseLabel),
              label: ltrNumber('−$coarseLabel'),
              onTap: () => _step(-coarse)),
          const SizedBox(width: 4),
          _HoldArrowButton(
            icon: Icons.remove_rounded,
            semanticLabel: context.l10n.recordWeightDecreaseHold,
            onStart: () => _startHold(-1),
            onEnd: _stopHold,
          ),
          Expanded(
            child: GlowPressable(
              semanticLabel: widget.weightKg == null
                  ? context.l10n.homeWeightLog
                  : '${widget.unit.format(widget.weightKg!)}, ${context.l10n.recordWeightTapToType}',
              onTap: widget.onTapNumber,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.weightKg == null
                            ? '--'
                            : widget.unit.format(widget.weightKg!),
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: GlowFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (widget.weightKg == null)
                        Text(
                          context.l10n.recordWeightTapToType,
                          style: TextStyle(
                            fontFamily: GlowFonts.body,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: c.inkSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _HoldArrowButton(
            icon: Icons.add_rounded,
            semanticLabel: context.l10n.recordWeightIncreaseHold,
            onStart: () => _startHold(1),
            onEnd: _stopHold,
          ),
          const SizedBox(width: 4),
          _StepTextChip(
              semanticLabel: context.l10n.recordWeightIncreaseBy(coarseLabel),
              label: ltrNumber('+$coarseLabel'),
              onTap: () => _step(coarse)),
          const SizedBox(width: 6),
          GlowPressable(
            semanticLabel: context.l10n.recordSave,
            haptic: false,
            onTap: widget.onSave,
            // 触控区至少 44–48dp：36 的圆点在大拇指下很容易点偏
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                // 白勾压在加深后的珊瑚上，对比度 ≥4.6:1
                color: c.coralText,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded,
                  color: Colors.white, size: 21),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepTextChip extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  const _StepTextChip({
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return GlowPressable(
      semanticLabel: semanticLabel,
      haptic: false,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: GlowFonts.display,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: c.inkOnWarm,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class _HoldArrowButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  const _HoldArrowButton({
    required this.icon,
    required this.semanticLabel,
    required this.onStart,
    required this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTapDown: (_) => onStart(),
        onTapUp: (_) => onEnd(),
        onTapCancel: onEnd,
        child: Container(
          width: 40,
          height: 44,
          decoration: BoxDecoration(
            color: c.surface,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: c.ink),
        ),
      ),
    );
  }
}
