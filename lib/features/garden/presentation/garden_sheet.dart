import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/features/data_overview/presentation/pages/data_overview_page.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_motion.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_share_card.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_view.dart';

/// 打开植物面板。
///
/// 遵守记录相关的硬约定（见 `docs/plant-garden-spec.md`）：
/// 一律底部半屏、主按钮落在下半屏，不做全屏页。
Future<void> showGardenSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    barrierLabel: context.l10n.sheetDismissLabel,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xC7000000),
    isDismissible: true,
    enableDrag: true,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    builder: (context) => const GardenSheet(),
  );
}

/// 植物面板：未种植时是「选择」，已种植时是「成长」。
class GardenSheet extends ConsumerStatefulWidget {
  const GardenSheet({super.key});

  @override
  ConsumerState<GardenSheet> createState() => _GardenSheetState();
}

class _GardenSheetState extends ConsumerState<GardenSheet> {
  /// 选择态里高亮的物种。默认跟随当前植物，没有就罗勒。
  PlantSpecies _selected = PlantSpecies.basil;
  bool _initializedSelection = false;

  /// 长成庆祝是否已播过。纯视觉状态，不需要持久化。
  bool _celebrated = false;

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(gardenViewProvider);

    // 首次进入时把高亮对到当前物种
    if (!_initializedSelection && view.species != null) {
      _selected = view.species!;
      _initializedSelection = true;
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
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
            _buildGrabber(),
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
                  children: view.hasPlant
                      ? _buildGrowing(context, view)
                      : _buildChoosing(context, view),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrabber() {
    return Padding(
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
    );
  }

  // ------------------------------------------------------------------ 成长态

  List<Widget> _buildGrowing(BuildContext context, GardenView view) {
    final l10n = context.l10n;
    final species = view.species!;

    return [
      _buildHeader(
        context,
        eyebrow: l10n.plantSectionLabel,
        title: species.label,
        trailing: view.isMature
            ? null
            : Semantics(
                button: true,
                label: l10n.plantChangeAction,
                child: GlowPressable(
                  onTap: () => _confirmChange(context, view),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      l10n.plantChangeAction,
                      style: TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: context.glowColors.inkTertiary,
                      ),
                    ),
                  ),
                ),
              ),
      ),
      const SizedBox(height: GlowSpace.gap),

      // 场景先进、植物后进、文字最后 —— 有观看顺序，
      // 一次性全淡入会显得廉价。
      StaggeredReveal(
        initialDelay: const Duration(milliseconds: 80),
        itemDelay: const Duration(milliseconds: 90),
        children: [
          _buildSceneWithMaturity(context, view, species),
          const SizedBox(height: 16),
          _buildDayRow(context, view),
          const SizedBox(height: 10),
          _buildProgress(context, view),
          if (!view.isMature) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.plantNextStage(
                    PlantSpecies.nextThresholdAfter(view.grownDays) ??
                        kPlantRoundTarget,
                  ),
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 11,
                    color: context.glowColors.inkTertiary,
                  ),
                ),
                if (view.recordedToday)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: context.glowColors.successText,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${l10n.commonToday} · ${l10n.commonAchieved}',
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: context.glowColors.successText,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          _buildStats(context, view),
          const SizedBox(height: 16),
          _buildGrowingAction(context, view),
        ],
      ),
    ];
  }

  /// 窗台场景 + 长成时刻的光环。
  /// 长成只播一次：play 由 view.isMature 与已播标记共同决定。
  Widget _buildSceneWithMaturity(
    BuildContext context,
    GardenView view,
    PlantSpecies species,
  ) {
    final celebrate = view.isMature && !_celebrated;

    return MaturityCelebration(
      play: celebrate,
      onCompleted: () {
        if (!mounted) return;
        // 长成是这套功能里唯一配得上 heavy 的时刻
        HapticFeedback.heavyImpact();
        setState(() => _celebrated = true);
      },
      child: WindowsillScene(
        species: species,
        stage: view.stage,
        height: 224,
        animated: true,
      ),
    );
  }

  /// 天数行：主数珊瑚色，滚动变化
  Widget _buildDayRow(BuildContext context, GardenView view) {
    final l10n = context.l10n;
    final c = context.glowColors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // 天数与分母是一个语义整体：只把这一段保持 LTR，避免 RTL 读成 '30 / 13'
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              RollingNumber(
                value: view.grownDays,
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  color: c.coralText,
                ),
              ),
              const SizedBox(width: 3),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '/ $kPlantRoundTarget',
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              view.isMature
                  ? l10n.plantMature
                  : l10n.plantDaysRemaining(view.daysRemaining),
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: GlowFonts.body,
                fontSize: 11,
                color: view.isMature ? c.successText : c.inkSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 进度条：随天数增长，用 TweenAnimationBuilder 平滑推进
  Widget _buildProgress(BuildContext context, GardenView view) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: view.progress),
      duration: const Duration(milliseconds: 720),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => PlantProgressBar(
        progress: value,
        height: 6,
        color: view.isMature ? GlowColors.success : GlowColors.exercise,
      ),
    );
  }

  Widget _buildGrowingAction(BuildContext context, GardenView view) {
    final l10n = context.l10n;
    final c = context.glowColors;
    if (view.isMature) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPrimary(
            label: l10n.plantHarvestAndPlantNext,
            icon: Icons.eco_outlined,
            onTap: () async {
              HapticFeedback.mediumImpact();
              await ref.read(gardenNotifierProvider.notifier).archiveMatured();
            },
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: l10n.plantShareAction,
            child: GlowPressable(
              onTap: () => _sharePlant(context, view),
              child: Container(
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.sunken,
                  borderRadius: BorderRadius.circular(GlowRadius.md),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.ios_share, size: 16, color: c.inkOnWarm),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.plantShareAction,
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: c.inkOnWarm,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    return _buildPrimary(
      label: l10n.plantShareAction,
      icon: Icons.ios_share,
      onTap: () => _sharePlant(context, view),
    );
  }

  Widget _buildStats(BuildContext context, GardenView view) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.glowColors.sunkener,
        borderRadius: BorderRadius.circular(GlowRadius.md),
      ),
      child: Row(
        children: [
          _statCell(
            context,
            value: l10n.plantSpecimenDays(view.grownDays),
            label: l10n.plantRoundRecorded,
          ),
          _statDivider(context),
          _statCell(
            context,
            value: _moduleLabel(context, view.dominantModule),
            label: l10n.plantMostRecorded,
          ),
          _statDivider(context),
          _statCell(
            context,
            value: '${view.specimens.length}',
            label: l10n.plantHerbarium,
            onTap: () {
              final nav = Navigator.of(context);
              nav.pop();
              nav.pushNamed(
                AppRouter.dataOverview,
                arguments: {'initialViewMode': ViewMode.herbarium},
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _statDivider(BuildContext context) => Container(
        width: 1,
        height: 26,
        color: context.glowColors.hairline,
      );

  Widget _statCell(
    BuildContext context, {
    required String value,
    required String label,
    VoidCallback? onTap,
  }) {
    final c = context.glowColors;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: GlowFonts.display,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: onTap != null ? c.coralText : c.ink,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 10,
                  color: onTap != null ? c.coralText : c.inkTertiary,
                ),
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 12,
                color: c.coralText,
                textDirection: Directionality.of(context),
              ),
          ],
        ),
      ],
    );

    if (onTap == null) {
      return Expanded(child: content);
    }

    return Expanded(
      child: GlowPressable(
        semanticLabel: label,
        onTap: onTap,
        child: content,
      ),
    );
  }

  // ------------------------------------------------------------------ 选择态

  List<Widget> _buildChoosing(BuildContext context, GardenView view) {
    final l10n = context.l10n;
    return [
      _buildHeader(
        context,
        eyebrow: l10n.plantSectionLabel,
        title: l10n.plantChooseTitle,
      ),
      const SizedBox(height: 4),
      Text(
        l10n.plantChooseSubtitle,
        style: TextStyle(
          fontFamily: GlowFonts.body,
          fontSize: 12,
          height: 1.4,
          color: context.glowColors.inkSecondary,
        ),
      ),
      const SizedBox(height: GlowSpace.gap),

      StaggeredReveal(
        initialDelay: const Duration(milliseconds: 60),
        itemDelay: const Duration(milliseconds: 80),
        children: [
          Row(
            children: [
              for (final s in PlantSpecies.values) ...[
                Expanded(
                  child: _buildSpeciesCard(
                    context,
                    s,
                    selected: s == _selected,
                  ),
                ),
                if (s != PlantSpecies.values.last) const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 14),

          // 五阶段预览：让用户种下之前就知道它会长成什么样。
          // 这是压低「中途换株」率的主要手段，不是装饰。
          _buildStagePreview(context),
          const SizedBox(height: 16),

          _buildPrimary(
            label: l10n.plantPlantAction(_selected.label),
            onTap: () async {
              HapticFeedback.mediumImpact();
              await ref.read(gardenNotifierProvider.notifier).plant(_selected);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
    ];
  }

  Widget _buildSpeciesCard(
    BuildContext context,
    PlantSpecies species, {
    required bool selected,
  }) {
    final c = context.glowColors;
    return Semantics(
      selected: selected,
      button: true,
      label: '${species.label}, ${species.character}',
      child: GlowPressable(
        onTap: () => setState(() => _selected = species),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? c.sunkener : c.surface,
            borderRadius: BorderRadius.circular(GlowRadius.lg),
            border: Border.all(
              color: selected ? GlowColors.coral : c.hairline,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlantImage(species: species, stage: 4, size: 58),
              const SizedBox(height: 8),
              Text(
                species.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                species.character,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 9,
                  color: c.inkTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStagePreview(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: context.glowColors.sunkener,
        borderRadius: BorderRadius.circular(GlowRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${l10n.plantStagePreview} · ${_selected.label}',
            style: TextStyle(
              fontFamily: GlowFonts.body,
              fontSize: 10,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.4,
              color: context.glowColors.inkTertiary,
            ),
          ),
          const SizedBox(height: 10),
          // 五个阶段逐个「长出来」：从芽到成株依次升起。
          // 这不是装饰 —— 用户种下前唯一能看到「它会长成什么样」的地方，
          // 一排静态小图看不出生长关系，逐个升起才读得懂顺序。
          _StageGrowRow(species: _selected),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ 通用

  Widget _buildHeader(
    BuildContext context, {
    required String eyebrow,
    required String title,
    Widget? trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1.6,
                  color: context.glowColors.inkTertiary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                title,
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: context.glowColors.ink,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: trailing,
          ),
        const SizedBox(width: 8),
        _buildCloseButton(context),
      ],
    );
  }

  Widget _buildCloseButton(BuildContext context) {
    return Semantics(
      button: true,
      label: context.l10n.recordCloseSheet,
      child: GlowPressable(
        onTap: () => Navigator.of(context).maybePop(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: context.glowColors.sunken,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.close,
                size: 18,
                color: context.glowColors.inkOnWarm,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrimary({
    required String label,
    IconData? icon,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GlowPressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: GlowDecorations.coralGradient,
            borderRadius: BorderRadius.circular(GlowRadius.md),
            boxShadow: GlowDecorations.coralGlow(opacity: 0.22),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: Colors.white),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _moduleLabel(BuildContext context, String? key) {
    if (key == null) return '—';
    final l10n = context.l10n;
    switch (key) {
      case 'weight':
        return l10n.moduleWeight;
      case 'meal':
        return l10n.moduleMeal;
      case 'exercise':
        return l10n.moduleExercise;
      case 'sleep':
        return l10n.moduleSleep;
      case 'water':
        return l10n.moduleWater;
      default:
        return '—';
    }
  }

  /// 换株确认。用语必须中性：不用红色警告、不写「确定要放弃吗」。
  Future<void> _confirmChange(BuildContext context, GardenView view) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.glowColors.surface,
        title: Text(
          l10n.plantChangeAction,
          style: TextStyle(
            fontFamily: GlowFonts.display,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: context.glowColors.ink,
          ),
        ),
        content: Text(
          // {days} 是纯占位符，英文模板里周围写的是「The {days} days」。
          // 直接塞整数会出现「The 1 days」「The 0 days」这种硬伤，
          // 所以传**已带单位的本地化片段**（1 day / 2 days / 1 天）：
          // "The 1 day so far will be cleared." 语法正确，
          // 中文「目前的 1 天生长会清空」也成立。
          l10n.plantChangeConfirm(view.grownDays),
          style: TextStyle(
            fontFamily: GlowFonts.body,
            fontSize: 14,
            height: 1.45,
            color: context.glowColors.inkSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.plantChangeCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.plantChangeConfirmAction,
              style: TextStyle(color: dialogContext.glowColors.coralText),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    // 清空当前植株，回到选择态让用户重新挑一株。
    // 注意：这里**不**把旧植株收进标本册 —— 它没长成，
    // 收进去等于把「换株」也变成一条获取路径。
    await ref.read(gardenNotifierProvider.notifier).clearPlanted();
    if (mounted) setState(() {});
  }

  Future<void> _sharePlant(BuildContext context, GardenView view) async {
    // 分享卡由独立的 PlantShareCard 承担，不把植物塞进现有的 ShareCard。
    await showPlantShareCardSheet(context);
  }
}

/// 五阶段依次「长出来」的一排。
///
/// 每个阶段延迟 90ms 升起并轻微放大，形成从左到右的生长节奏。
/// 切换物种时用 key 强制重播，否则换了物种看不到这次的生长顺序。
class _StageGrowRow extends StatefulWidget {
  final PlantSpecies species;

  const _StageGrowRow({required this.species});

  @override
  State<_StageGrowRow> createState() => _StageGrowRowState();
}

class _StageGrowRowState extends State<_StageGrowRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const _perStageMs = 90;
  static const _itemMs = 380;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: _itemMs + _perStageMs * (kPlantStageThresholds.length - 1),
      ),
    );
    if (PlantMotion.reducedMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(_StageGrowRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换物种：重播一次，让用户看到新物种的生长顺序
    if (oldWidget.species != widget.species) {
      if (PlantMotion.reducedMotion(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final elapsedMs = _controller.value * _controller.duration!.inMilliseconds;

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var stage = 0; stage < kPlantStageThresholds.length; stage++)
              _buildStage(context, stage, elapsedMs),
          ],
        );
      },
    );
  }

  Widget _buildStage(BuildContext context, int stage, double elapsedMs) {
    final t = ((elapsedMs - stage * _perStageMs) / _itemMs).clamp(0.0, 1.0);
    final curved = Curves.easeOutBack.transform(t);

    return Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, 14 * (1 - curved)),
        child: Transform.scale(
          scale: 0.7 + 0.3 * curved,
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlantImage(species: widget.species, stage: stage, size: 44),
              const SizedBox(height: 3),
              Text(
                context.l10n.plantSpecimenDays(kPlantStageThresholds[stage]),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 9,
                  color: context.glowColors.inkTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
  // ------------------------------------------------------------------ 通用
