import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/presentation/garden_sheet.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_motion.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_view.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';

/// 今日记录摘要
///
/// 首页**不展示照片**。
/// 随手拍的照片多数不好看（光线、构图都不可控），
/// 直接铺在首页会破坏整体观感 —— 照片只在用户主动进入
/// 饮食 / 运动页时才呈现。
///
/// 这里只回答一个问题：今天记了什么、还差什么。
class TodayRecordsSummary extends ConsumerWidget {
  const TodayRecordsSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.glowColors;
    final gt = context.glowText;
    final weight = ref.watch(todayWeightProvider).valueOrNull;
    final meals = ref.watch(todayMealRecordsProvider).valueOrNull ?? const [];
    final exercises =
        ref.watch(todayExerciseRecordsProvider).valueOrNull ?? const [];
    final sleep = ref.watch(sleepNotifierProvider).valueOrNull;
    final water = ref.watch(waterNotifierProvider).valueOrNull;

    final l10n = context.l10n;
    final items = <_SummaryItem>[
      _SummaryItem(
        label: l10n.moduleWeight,
        value: weight == null
            ? l10n.commonNotRecorded
            // 数值 + 单位是同一个语义整体，RTL 下 bidi 会把它排成
            // 'kg 59.5'（实测见 docs/audit-2026-11-29 B-1）
            : ltrNumber('${AppNumberFormat.decimal1(weight.weight)} kg'),
        done: weight != null,
        color: GlowColors.weight,
        route: AppRouter.weight,
      ),
      _SummaryItem(
        label: l10n.moduleMeal,
        // 照片不放在首页，但要让用户知道照片在哪
        value: meals.isEmpty
            ? l10n.commonNotRecorded
            : (meals.any((m) => m.imagePath.isNotEmpty)
                ? l10n.homeRecordsWithPhoto(meals.length)
                : l10n.homeRecords(meals.length)),
        done: meals.isNotEmpty,
        color: GlowColors.meal,
        route: AppRouter.meal,
      ),
      _SummaryItem(
        label: l10n.moduleExercise,
        value: exercises.isEmpty
            ? l10n.commonNotRecorded
            : (exercises.any((e) => e.imagePath.isNotEmpty)
                ? l10n.homeRecordsWithPhoto(exercises.length)
                : l10n.homeRecords(exercises.length)),
        done: exercises.isNotEmpty,
        color: GlowColors.exercise,
        route: AppRouter.exercise,
      ),
      _SummaryItem(
        label: l10n.moduleSleep,
        value: sleep == null
            ? l10n.commonNotRecorded
            : (sleep.isEarlySleep
                ? l10n.commonAchieved
                : l10n.commonNotAchieved),
        done: sleep?.isEarlySleep ?? false,
        color: GlowColors.sleep,
        route: AppRouter.sleep,
      ),
      _SummaryItem(
        label: l10n.moduleWater,
        value: water == null
            ? l10n.commonNotRecorded
            : (water.isEnoughWater
                ? l10n.commonAchieved
                : l10n.commonNotAchieved),
        done: water?.isEnoughWater ?? false,
        color: GlowColors.water,
        route: AppRouter.water,
      ),
    ];

    final doneCount = items.where((i) => i.done).length;

    final garden = ref.watch(gardenViewProvider);
    // 记录变化时推进生长（副作用，不放 provider body）
    ref.watch(gardenSettlementProvider);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 窗台香草园：唯一常驻的情绪钩子。
          // 放在「今天记录」标题上方，因为它是这一屏里唯一会
          // 随时间长大的东西；五行记录本身是事实，不给情绪。
          _buildGardenRow(context, ref, garden),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(l10n.homeTodayRecords,
                  style: gt.sectionTitle.copyWith(color: c.ink)),
              const Spacer(),
              Text(
                // 完成数/总数：RTL 下 '3 / 5' 会整体翻成 '5 / 3'
                ltrNumber('$doneCount / ${items.length}'),
                style: gt.caption.copyWith(
                  color: doneCount == items.length
                      ? GlowColors.success
                      : c.inkTertiary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 五行：每行是「色点 + 名称 …… 状态」。
          // 没有照片、没有缩略图、没有大卡片。
          for (var i = 0; i < items.length; i++) ...[
            _buildRow(context, items[i]),
            if (i < items.length - 1) const SizedBox(height: 2),
          ],
        ],
      ),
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

  /// 刚长成那一刻：planted 已被自动归档清空（见 settle()），
  /// 所以不能走常规分支 —— 否则用户会看到「刚养大就变回空花盆」。
  /// 这里显示刚长成的那一株 + 一圈暖光，播完由 notifier 清标记。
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
        // 长成是这套功能里唯一配得上 heavy 的时刻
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

  /// 标题：刚长成 > 在养 > 空花盆。
  String _gardenTitle(BuildContext context, WidgetRef ref, GardenView garden) {
    final justMatured =
        ref.read(gardenNotifierProvider.notifier).justMaturedSpecies;
    if (justMatured != null) return justMatured.label;
    if (garden.hasPlant) return garden.species!.label;
    return context.l10n.plantChooseTitle;
  }

  /// 植物行：植物牌 + 名字 + 进度条 + 天数。
  ///
  /// 已有记录时点进成长面板；空花盆时点进选择态。
  Widget _buildGardenRow(
    BuildContext context,
    WidgetRef ref,
    GardenView garden,
  ) {
    final c = context.glowColors;
    final l10n = context.l10n;
    final justMatured =
        ref.read(gardenNotifierProvider.notifier).justMaturedSpecies;

    return GestureDetector(
      onTap: () => showGardenSheet(context),
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          // 优先级：刚长成 > 在养 > 空花盆
          if (justMatured != null)
            _buildJustMaturedTile(context, ref, justMatured)
          else if (garden.hasPlant)
            // 首页是植物唯一的常驻位，所以这里开着静息呼吸：
            // 静态 SVG 摆在窗台上，眼睛立刻读出来它是个图标。
            _buildPlantTile(context, garden)
          else
            const EmptyPotTile(size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _gardenTitle(context, ref, garden),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 5),
                if (justMatured != null)
                  Text(
                    l10n.plantMatureHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: GlowColors.successDeep,
                    ),
                  )
                else if (garden.hasPlant)
                  Row(
                    children: [
                      Expanded(
                        child: PlantProgressBar(
                          progress: garden.progress,
                          height: 4,
                          color: garden.isMature
                              ? GlowColors.success
                              : GlowColors.exercise,
                        ),
                      ),
                      const SizedBox(width: 8),
                      garden.isMature
                          ? Text(
                              l10n.plantMature,
                              style: TextStyle(
                                fontFamily: GlowFonts.body,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: GlowColors.successDeep,
                              ),
                            )
                          : Text(
                              // 天数与分母合成**一个** Text 再整体隔离。
                              //
                              // 之前是 RollingNumber + '/30' 两个并排组件：
                              // RTL 下即便给 Row 指定 ltr，数字与斜杠
                              // 仍会被 bidi 拆开重排，实测渲染成
                              // '3130/'（docs/audit-2026-11-29 B-1）。
                              // 合成单段文本后，隔离符能覆盖整串。
                              ltrNumber(
                                  '${garden.grownDays}/$kPlantRoundTarget'),
                              style: TextStyle(
                                fontFamily: GlowFonts.body,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: c.inkTertiary,
                              ),
                            ),
                    ],
                  )
                else
                  Text(
                    l10n.plantChooseSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 10,
                      color: c.inkTertiary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right, size: 18, color: c.inkTertiary),
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, _SummaryItem item) {
    final c = context.glowColors;
    final gt = context.glowText;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.pushNamed(context, item.route);
        },
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: item.done ? item.color : context.glowColors.hairline,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                item.label,
                style: gt.body.copyWith(
                  color: item.done ? c.ink : c.inkSecondary,
                  fontWeight: item.done ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
              const Spacer(),
              Text(
                item.value,
                style: gt.secondary.copyWith(
                  color: item.done ? c.inkOnWarm : c.inkTertiary,
                  fontWeight:
                      item.done ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 16, color: c.hairline,
                  textDirection: Directionality.of(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryItem {
  final String label;
  final String value;
  final bool done;
  final Color color;
  final String route;

  const _SummaryItem({
    required this.label,
    required this.value,
    required this.done,
    required this.color,
    required this.route,
  });
}
