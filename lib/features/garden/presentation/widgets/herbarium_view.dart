import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/features/garden/models/garden_state.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/presentation/garden_sheet.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_motion.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_share_card.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_view.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';

/// 标本册视图，挂在「数据总览」的第三个视图上。
///
/// 为什么不新增导航入口：数据总览已经有 list / calendar 两个视图，
/// 标本册本质上是「按另一种方式回看自己的时间」，属于同一类内容。
/// 加入口会让首页四个图标变成五个，稀释主视觉。
class HerbariumView extends ConsumerWidget {
  const HerbariumView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(gardenViewProvider);
    final l10n = context.l10n;

    if (view.specimens.isEmpty) {
      return _buildEmpty(context);
    }

    final isLargeText = MediaQuery.textScalerOf(context).scale(1) >= 1.35;

    return HerbariumStagger(
      duration: Duration(
        milliseconds: HerbariumStaggerState.itemMs +
            HerbariumStaggerState.perItemMs * view.specimens.length,
      ),
      child: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              GlowSpace.page,
              8,
              GlowSpace.page,
              14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.plantHerbarium,
                  style: context.glowText.screenTitle,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.plantHerbariumSummary(
                    view.specimens.length,
                    view.specimenTotalDays,
                  ),
                  style: context.glowText.caption,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            GlowSpace.page,
            0,
            GlowSpace.page,
            24,
          ),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: isLargeText ? 2 : 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: isLargeText ? 0.85 : 0.78,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                // 反序：最新的标本排在最前，
                // 用户一进来看到的是「最近养成了什么」
                final specimen =
                    view.specimens[view.specimens.length - 1 - index];
                // 错峰入场。每张卡各自监听同一个 controller，
                // 不用整体重建 —— 一册几十枚时差别很明显。
                return StaggeredHerbariumItem(
                  index: index,
                  child: _SpecimenCard(specimen: specimen),
                );
              },
              childCount: view.specimens.length,
            ),
          ),
        ),
      ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final l10n = context.l10n;
    final c = context.glowColors;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: c.successSoft,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: PlantImage(
                  species: PlantSpecies.mint,
                  stage: 4,
                  size: 58,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              l10n.plantHerbariumEmpty,
              textAlign: TextAlign.center,
              style: context.glowText.sectionTitle,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.plantHerbariumEmptyHint,
              textAlign: TextAlign.center,
              style: context.glowText.caption,
            ),
            const SizedBox(height: 18),
            Semantics(
              button: true,
              label: l10n.plantChooseTitle,
              child: GlowPressable(
                onTap: () => showGardenSheet(context),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: c.sunken,
                    borderRadius: BorderRadius.circular(GlowRadius.md),
                  ),
                  child: Text(
                    l10n.plantChooseTitle,
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// 标本详情：大图 + 区间 + 天数，可分享同一张植物卡。
///
/// 分享复用 [PlantShareCard]：标本本身已经长成（stage 4），
/// 与「刚长成」的植株在视觉上完全一致，没必要再造一套。
Future<void> _showSpecimenDetail(
    BuildContext context, PlantSpecimen specimen) {
  return showModalBottomSheet(
    context: context,
    barrierLabel: context.l10n.sheetDismissLabel,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xC7000000),
    builder: (context) => _SpecimenDetailSheet(specimen: specimen),
  );
}

class _SpecimenDetailSheet extends StatelessWidget {
  final PlantSpecimen specimen;
  const _SpecimenDetailSheet({required this.specimen});

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final l10n = context.l10n;
    // 标本与分享卡的口径保持一致：区间只写月.日，跨年补年份
    final s = DateTime.tryParse(specimen.start);
    final e = DateTime.tryParse(specimen.end);
    String range = specimen.start;
    if (s != null && e != null) {
      range = s.year != e.year
          ? '${s.year}.${s.month}.${s.day} – ${e.year}.${e.month}.${e.day}'
          : '${s.month}.${s.day} – ${e.month}.${e.day}';
    }

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GlowRadius.xl),
          border: Border.all(color: c.hairline),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 220,
                child: WindowsillScene(
                  species: specimen.species,
                  stage: 4,
                  height: 220,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                specimen.species.label,
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                ltrNumber(range),
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 12,
                  color: c.inkTertiary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.plantSpecimenDays(specimen.days),
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: c.successText,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: l10n.plantShareAction,
                      child: GlowPressable(
                        onTap: () {
                          final navigator = Navigator.of(context);
                          navigator.pop();
                          showPlantShareCardSheet(
                            navigator.context,
                            specimen: specimen,
                          );
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 46),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.coralSoft,
                            borderRadius: BorderRadius.circular(GlowRadius.md),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.ios_share,
                                  size: 16, color: c.coralText),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  l10n.plantShareAction,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: GlowFonts.body,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: c.coralText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: l10n.commonClose,
                      child: GlowPressable(
                        onTap: () => Navigator.of(context).maybePop(),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 46),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.sunken,
                            borderRadius: BorderRadius.circular(GlowRadius.md),
                          ),
                          child: Text(
                            l10n.commonClose,
                            style: TextStyle(
                              fontFamily: GlowFonts.body,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.inkOnWarm,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 一枚标本卡：压平的植物 + 物种名 + 区间 + 天数。
class _SpecimenCard extends StatelessWidget {
  final PlantSpecimen specimen;

  const _SpecimenCard({required this.specimen});

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final l10n = context.l10n;

    // 可点：弹出大图 + 区间 + 天数。
    //
    // 原来这里是一张纯展示卡，点上去毫无反应 —— 标本册看起来
    // 像一张静态截图，用户会怀疑「是不是还没做完」。
    return GestureDetector(
      onTap: () => _showSpecimenDetail(context, specimen),
      behavior: HitTestBehavior.opaque,
      child: Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GlowRadius.md),
        border: Border.all(color: c.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 图区：用柔和的浅底把植物压成「标本纸」的感觉
          Expanded(
            child: ColoredBox(
              color: c.successSoft,
              child: Center(
                child: Opacity(
                  // 标本不是活着的那一株，压一档不透明度，
                  // 视觉上区分「册子里的」和「窗台上的」
                  opacity: 0.85,
                  child: PlantImage(
                    species: specimen.species,
                    stage: 4,
                    size: 62,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  specimen.species.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ltrNumber(_rangeLabel()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 9,
                    color: c.inkTertiary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  l10n.plantSpecimenDays(specimen.days),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                    color: c.successText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  /// 区间显示成「9.1 – 10.24」，和分享卡上的日期口径一致。
  /// 跨年时补上年份，否则同名月份会被读成同一年。
  String _rangeLabel() {
    final s = _parse(specimen.start);
    final e = _parse(specimen.end);
    if (s == null || e == null) return specimen.start;
    if (s.year != e.year) {
      return '${s.year}.${s.month}.${s.day} – ${e.year}.${e.month}.${e.day}';
    }
    return '${s.month}.${s.day} – ${e.month}.${e.day}';
  }

  DateTime? _parse(String value) => DateTime.tryParse(value);
}
