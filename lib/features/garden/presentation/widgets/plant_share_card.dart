import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/share_image_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_motion.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_view.dart';

/// 竖版植物分享卡。
///
/// 为什么不复用 `share_card.dart`：那张卡已经装了体重/饮食/习惯/进度条，
/// 再塞一株插画会挤成一团。植物卡的分享动机也完全不同 ——
/// 「我养了一株罗勒，它长成这样」比「这是我的体重曲线」更想发出去。
///
/// 沿用 share_card 的两条硬约束（见 docs/plant-garden-spec.md）：
/// 1. hairline 边框界定轮廓，不用投影
///    —— RepaintBoundary 导出 PNG 时会把边界外的阴影裁掉；
/// 2. 画布用 canvas → #FDF3E9 的极浅暖渐变，不用纯色
///    —— 导出后一片死白。
class PlantShareCard extends StatelessWidget {
  final PlantSpecies species;
  final int days;

  /// 日期区间文案，已由调用方按当前语言格式化好
  final String dateRange;

  /// 长成日期（用于标题里的「已长成」）；未长成时传 null
  final bool mature;

  static const double cardWidth = 360;

  static const Color _canvasTop = GlowColors.canvas; // #FFFBF6
  static const Color _canvasBottom = Color(0xFFFDF3E9);

  const PlantShareCard({
    super.key,
    required this.species,
    required this.days,
    required this.dateRange,
    this.mature = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocales.current;

    return Container(
      width: cardWidth,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_canvasTop, _canvasBottom],
        ),
        borderRadius: BorderRadius.circular(GlowRadius.xl),
        border: Border.all(color: GlowColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 页眉：品牌只在这里出现一次
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'GLOW',
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2.8,
                    height: 1.0,
                    color: GlowColors.coral,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  mature
                      ? l10n.plantShareTitle(species.label)
                      : l10n.plantShareSubtitle,
                  style: const TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    height: 1.18,
                    letterSpacing: -0.5,
                    color: GlowColors.ink,
                  ),
                ),
              ],
            ),
          ),

          // 主图：窗台场景，占卡片主体
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: WindowsillScene(
              species: species,
              stage: mature ? 4 : PlantSpecies.stageForDays(days),
              height: 250,
              // 卡片画布固定奶油色：场景也必须浅色，
              // 否则深色模式下导出的 PNG 是「深房间贴奶油卡」。
              forceLight: true,
            ),
          ),

          // 信息带
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        species.label,
                        style: const TextStyle(
                          fontFamily: GlowFonts.display,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: GlowColors.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        dateRange,
                        style: const TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 11,
                          color: GlowColors.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$days',
                      style: const TextStyle(
                        fontFamily: GlowFonts.display,
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        height: 1.0,
                        color: GlowColors.coral,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      // 这里要的是**天数单位**（天 / days），不是日期区间。
                      // 左栏已经写过一次区间了，原来在这里重复一遍，
                      // 结果是「1  11.23 – 11.23」：大数字后面跟着一段
                      // 一模一样的日期，看起来像渲染坏了。
                      AppLocales.current.plantShareDaysUnit(days),
                      style: const TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 11,
                        color: GlowColors.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 打开植物分享面板：预览 + 分享。
Future<void> showPlantShareCardSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xC7000000),
    isDismissible: true,
    enableDrag: true,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    builder: (context) => const _PlantShareSheet(),
  );
}

class _PlantShareSheet extends ConsumerStatefulWidget {
  const _PlantShareSheet();

  @override
  ConsumerState<_PlantShareSheet> createState() => _PlantShareSheetState();
}

class _PlantShareSheetState extends ConsumerState<_PlantShareSheet> {
  final GlobalKey _cardKey = GlobalKey();
  bool _sharing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = ref.watch(gardenViewProvider);
    final species = view.species ?? PlantSpecies.basil;

    return Container(
      decoration: BoxDecoration(
        color: context.glowColors.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(GlowRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.glowColors.hairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  GlowSpace.page,
                  0,
                  GlowSpace.page,
                  GlowSpace.page,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.plantShareAction,
                      style: TextStyle(
                        fontFamily: GlowFonts.display,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        color: context.glowColors.ink,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      // 卡片从下方抬起并轻微回正 —— 像被「放」在桌上，
                      // 而不是凭空出现。
                      child: CardLiftIn(
                        delay: const Duration(milliseconds: 120),
                        child: RepaintBoundary(
                        key: _cardKey,
                        child: PlantShareCard(
                          species: species,
                          days: view.grownDays,
                          dateRange: _dateRangeText(view),
                          mature: view.isMature,
                        ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    AnimatedScale(
                      // 分享中轻微缩小，给出「正在处理」的体感
                      scale: _sharing ? 0.97 : 1.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: GestureDetector(
                      onTap: _sharing ? null : _share,
                      child: Container(
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: GlowDecorations.coralGradient,
                          borderRadius: BorderRadius.circular(GlowRadius.md),
                          boxShadow:
                              GlowDecorations.coralGlow(opacity: 0.22),
                        ),
                        child: _sharing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.ios_share,
                                      size: 17, color: Colors.white),
                                  const SizedBox(width: 8),
                                  Text(
                                    l10n.plantShareAction,
                                    style: const TextStyle(
                                      fontFamily: GlowFonts.body,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      await ShareImageService.instance.captureAndShare(_cardKey);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// 本轮区间：种下日期 → 今天。
  /// 之前这里错误地显示了标本册的累计统计，和卡片上的单株植物对不上。
  String _dateRangeText(GardenView view) {
    final start = view.roundStart;
    if (start == null || start.isEmpty) return '';
    final s = DateTime.tryParse(start);
    final e = DateTime.now();
    if (s == null) return start;
    // 跨年时补年份，否则同名月份会被读成同一年
    if (s.year != e.year) {
      return '${s.year}.${s.month}.${s.day} – ${e.year}.${e.month}.${e.day}';
    }
    return '${s.month}.${s.day} – ${e.month}.${e.day}';
  }
}
