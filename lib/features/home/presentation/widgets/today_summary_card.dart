import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/presentation/garden_sheet.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_view.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';

/// 用户习惯目标（睡眠/饮水），随设置页变化。
///
/// 首页原来把标签写死成「1点前睡觉」「喝水超1L」，
/// 设置里改成 2 点、1.5L 后首页还写 1 点、1L —— 同一事实两处矛盾。
final habitTargetsProvider = FutureProvider<({double sleepHour, double waterLiters})>((ref) async {
  await PreferencesService.instance.init();
  return (
    sleepHour: PreferencesService.instance.getSleepTargetHour(),
    waterLiters: PreferencesService.instance.getWaterTargetLiters(),
  );
});

/// 睡眠目标文案，如「23:30前睡觉 / Asleep before 23:30」
String formatSleepTargetLabel(double hour) {
  final h = hour.floor();
  final hasHalf = (hour - h) >= 0.5;
  final time = hasHalf
      ? '${h.toString().padLeft(2, '0')}:30'
      : '${h.toString().padLeft(2, '0')}:00';
  final l10n = AppLocales.current;
  final base = l10n.settingsBeforeTime(time);
  // 00:xx 是「次日凌晨」，需要点明，否则会被读成当晚 0 点前
  if (h == 0) return '$base (${l10n.settingsAfterMidnight})';
  return base;
}

/// 饮水目标文案，如「喝水超1L」；小数符号跟随语言
String formatWaterTargetLabel(double liters) {
  return AppLocales.current
      .waterLiters(AppNumberFormat.compact(liters));
}

/// 今日概览卡片 - 带流畅动画
/// 点击直接进入详情页查看/管理数据
class TodaySummaryCard extends ConsumerStatefulWidget {
  const TodaySummaryCard({super.key});

  @override
  ConsumerState<TodaySummaryCard> createState() => _TodaySummaryCardState();
}

class _TodaySummaryCardState extends ConsumerState<TodaySummaryCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AnimationConfig.fast,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.98,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: AnimationConfig.springCurve,
    ));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final todaySleep = ref.watch(sleepNotifierProvider);
    final todayWater = ref.watch(waterNotifierProvider);
    final todayMeals = ref.watch(mealNotifierProvider);
    final todayExercise = ref.watch(exerciseNotifierProvider);
    final todayWeight = ref.watch(todayWeightProvider);

    // 各类型当日是否已记录
    // 「已完成」必须与徽章口径一致。
    //
    // 原实现用 `!= null` 判断，导致睡眠/饮水记录了「否」也算完成，
    // 出现「全部完成」旁边写着「喝水超1L · 去记录 →」的自相矛盾。
    final doneMap = <GlowRecordType, bool>{
      GlowRecordType.weight: todayWeight.value != null,
      GlowRecordType.meal: (todayMeals.value?.isNotEmpty ?? false),
      GlowRecordType.exercise: (todayExercise.value?.isNotEmpty ?? false),
      GlowRecordType.sleep: todaySleep.value?.isEarlySleep ?? false,
      GlowRecordType.water: todayWater.value?.isEnoughWater ?? false,
    };
    final doneCount = doneMap.values.where((v) => v).length;

    // 窗台香草园：这一行原来只写「已连续记录 N 天」，
    // 那是个事实陈述，不产生任何情绪。
    // 现在左边换成养着的那株植物，文案改成「第 N/30 天」——
    // 连续天数是最强的断签焦虑源，而植物按累计长，
    // 两者并排会出现「连续 3 天，但第 12 天」的认知冲突。
    final garden = ref.watch(gardenViewProvider);
    // 记录变化时推进生长。副作用放在这里触发一次，
    // 不放进 provider 的 body（那会引发重建循环）。
    ref.watch(gardenSettlementProvider);

    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        );
      },
      child: GestureDetector(
        onTap: () => showGardenSheet(context),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: context.glowColors.surface,
            borderRadius: BorderRadius.circular(GlowRadius.lg),
          ),
          child: Row(
            children: [
              // 植物牌 —— 唯一的常驻视觉钩子
              if (garden.hasPlant)
                PlantTile(
                  species: garden.species!,
                  stage: garden.stage,
                  size: 48,
                )
              else
                const EmptyPotTile(size: 48),
              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      garden.hasPlant
                          ? garden.species!.label
                          : context.l10n.plantChooseTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.glowText.sectionTitle,
                    ),
                    const SizedBox(height: 4),
                    if (garden.hasPlant)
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
                          Text(
                            ltrNumber(
                                '${garden.grownDays}/$kPlantRoundTarget'),
                            style: TextStyle(
                              fontFamily: GlowFonts.body,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: context.glowColors.inkTertiary,
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        doneCount == 5
                            ? context.l10n.homeAllDone
                            : context.l10n.homeRemaining(5 - doneCount),
                        style: context.glowText.caption,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _CompletionRing(done: doneCount, total: 5),
            ],
          ),
        ),
      ),
    );
  }
}

/// 完成环：外圈进度 + 中间数字
class _CompletionRing extends StatelessWidget {
  final int done;
  final int total;

  const _CompletionRing({required this.done, required this.total});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: total == 0 ? 0 : done / total),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        return SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: CircularProgressIndicator(
                  value: value,
                  strokeWidth: 4.5,
                  backgroundColor: context.glowColors.coralSoft,
                  valueColor: const AlwaysStoppedAnimation(GlowColors.coral),
                  strokeCap: StrokeCap.round,
                ),
              ),
              Text(
                // 完成环里的 '3/5'：RTL 下 bidi 会把斜杠两侧交换
                ltrNumber('$done/$total'),
                style: const TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: GlowColors.coral,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
