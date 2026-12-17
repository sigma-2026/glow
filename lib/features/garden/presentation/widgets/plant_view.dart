import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_motion.dart';

/// 只画植物本身（透明背景）。
///
/// 所有尺寸都用 `SvgPicture.asset` 的矢量绘制：
/// 分享卡以 pixelRatio 3.0 截图，位图会糊。
class PlantImage extends StatelessWidget {
  final PlantSpecies species;
  final int stage;
  final double size;

  const PlantImage({
    super.key,
    required this.species,
    required this.stage,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      species.assetForStage(stage),
      width: size,
      height: size,
      // 植物是插画而不是图标：禁用系统图标着色
      colorFilter: null,
    );
  }
}

/// 首页摘要行左侧的小植物牌：米色圆角格 + 植物。
///
/// 阶段变化时走 [GrowingPlantImage] 的交叉溶解 + 上顶，
/// 而不是硬切图 —— 一天记一次，用户只会在一早看到变化，
/// 那一瞬间必须能读出「它长大了」。
class PlantTile extends StatelessWidget {
  final PlantSpecies species;
  final int stage;
  final double size;

  /// 是否开启静息呼吸。列表里多株同时呼吸会很吵，默认跟随传入。
  final bool animated;

  const PlantTile({
    super.key,
    required this.species,
    required this.stage,
    this.size = 48,
    this.animated = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        // 暖色底让绿色显干净；深色模式下换成浅半透明
        color: context.glowColors.weightSoft,
        borderRadius: BorderRadius.circular(size * 0.29),
        border: Border.all(color: context.glowColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: GrowingPlantImage(
        species: species,
        stage: stage,
        size: size,
        animated: animated,
      ),
    );
  }
}

/// 空花盆：还没选植物时占位。
///
/// 画成剪影而不是问号，是为了让它看起来像「等着被种下」，
/// 而不是「缺了一块」。
class EmptyPotTile extends StatelessWidget {
  final double size;
  const EmptyPotTile({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.glowColors.sunken,
        borderRadius: BorderRadius.circular(size * 0.29),
        border: Border.all(color: context.glowColors.hairline),
      ),
      child: Center(
        child: CustomPaint(
          size: Size(size * 0.5, size * 0.5),
          painter: _EmptyPotPainter(context.glowColors.inkTertiary),
        ),
      ),
    );
  }
}

class _EmptyPotPainter extends CustomPainter {
  final Color color;
  _EmptyPotPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.09
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.18, h * 0.38)
      ..lineTo(w * 0.82, h * 0.38)
      ..lineTo(w * 0.72, h * 0.9)
      ..lineTo(w * 0.28, h * 0.9)
      ..close();
    canvas.drawPath(path, paint);

    // 一条土壤线，让空盆读起来是「有土、可以种」
    canvas.drawLine(
      Offset(w * 0.16, h * 0.5),
      Offset(w * 0.84, h * 0.5),
      paint..strokeWidth = size.width * 0.06,
    );
  }

  @override
  bool shouldRepaint(_EmptyPotPainter old) => old.color != color;
}

/// 窗台场景：光柱 + 台面 + 影子 + 植物。
///
/// 为什么在 Flutter 里合成而不是做成一张整图：
/// 1. 深色模式要能跟着主题走，整图就得再出一套深色版；
/// 2. 植物高度随阶段变化，背景要能自适应，不能硬编码构图；
/// 3. 分享卡导出时需要干净的大图，矢量比位图更耐放大。
class WindowsillScene extends StatefulWidget {
  final PlantSpecies species;
  final int stage;
  final double height;

  /// 是否让植物呼吸，并在入场时把光柱扫进来。
  /// 分享卡导出时关掉：静态图不需要动，动效还可能截在半路。
  final bool animated;

  /// 强制使用浅色场景（房间、窗台、光柱都按浅色画）。
  ///
  /// 分享卡/标本详情的外框永远是奶油色，如果场景跟着系统深色
  /// 变成深褐，就会出现「深色房间贴在奶油卡片上」的割裂画面，
  /// 导出的 PNG 也一样。这类「固定浅色画布」的地方传 true。
  final bool forceLight;

  const WindowsillScene({
    super.key,
    required this.species,
    required this.stage,
    this.height = 236,
    this.animated = false,
    this.forceLight = false,
  });

  @override
  State<WindowsillScene> createState() => _WindowsillSceneState();
}

class _WindowsillSceneState extends State<WindowsillScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    if (widget.animated) {
      // 不能在 initState 里读 MediaQuery —— 那会抛异常导致
      // forward() 根本没执行，动画停在 0，植物永远不出现。
      // reducedMotion 已改成 getInheritedWidgetOfExactType，可安全调用。
      _enter.forward();
    } else {
      _enter.value = 1;
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = !widget.forceLight &&
        Theme.of(context).brightness == Brightness.dark;
    final c = context.glowColors;
    final height = widget.height;
    final species = widget.species;
    final stage = widget.stage;

    // 浅色：奶油→蜂蜜的暖光；深色：低饱和的暖褐色
    final roomTop = isDark ? const Color(0xFF2A2420) : const Color(0xFFFFF3E4);
    final roomBottom = isDark ? const Color(0xFF242019) : const Color(0xFFF9E9D4);
    final beamColor =
        isDark ? const Color(0xFFFFE3BC).withValues(alpha: 0.10) : const Color(0xFFFFE3BC).withValues(alpha: 0.75);
    final shelf = isDark ? const Color(0xFF3A322A) : const Color(0xFFF0DFC6);
    final shadow = isDark
        ? Colors.black.withValues(alpha: 0.35)
        : const Color(0xFFDFC7A8).withValues(alpha: 0.5);

    return ClipRRect(
      borderRadius: BorderRadius.circular(GlowRadius.lg),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _enter,
          builder: (context, _) {
            // 这些必须在 builder 内部算：放在 build() 顶部只在首帧求值一次，
            // 闭包会一直捕获首批（全 0）的值 ——
            // 表现就是动画跑完了、植物却永远不可见。
            final beamT = Curves.easeOutCubic.transform(
              ((_enter.value - 0.1) / 0.55).clamp(0.0, 1.0),
            );
            final shelfT = Curves.easeOutCubic.transform(
              ((_enter.value - 0.25) / 0.5).clamp(0.0, 1.0),
            );
            // easeOutBack 起步会返回负值，Opacity 收到负值会隐藏整棵子树，
            // 所以透明度用单调曲线，位移/缩放才用回弹曲线。
            final plantRaw = ((_enter.value - 0.3) / 0.7).clamp(0.0, 1.0);
            final plantOpacity = Curves.easeOutCubic.transform(plantRaw);
            final plantRise = Curves.easeOutBack.transform(plantRaw);

            return Stack(
          children: [
            // 房间底色
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [roomTop, roomBottom],
                  ),
                ),
              ),
            ),

            // 窗光：一道从右上斜下来的光柱。
            // 入场时它先「亮起来」—— 场景先暗一秒再被光点着，
            // 比所有元素同时淡入有层次得多。
            Positioned.fill(
              child: Opacity(
                opacity: beamT,
                child: Transform.translate(
                  offset: Offset(18 * (1 - beamT), 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [beamColor, beamColor.withValues(alpha: 0)],
                        stops: const [0.0, 0.62],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 台面：比光晚一拍
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: height * 0.17,
              child: Opacity(
                opacity: shelfT,
                child: ColoredBox(color: shelf),
              ),
            ),

            // 影子：随植物一起出现，并横向张开
            Positioned(
              left: 0,
              right: 0,
              bottom: height * 0.13,
              child: Center(
                child: Opacity(
                  opacity: shelfT * plantOpacity,
                  child: Container(
                    width: height * 0.52 * (0.6 + 0.4 * shelfT),
                    height: height * 0.045,
                    decoration: BoxDecoration(
                      color: shadow,
                      borderRadius: BorderRadius.circular(height),
                    ),
                  ),
                ),
              ),
            ),

            // 植物：最后升起。用 GrowingPlantImage 而不是 PlantImage，
            // 这样阶段变化时会有一次交叉溶解 + 上顶，而不是硬切图。
            Positioned(
              left: 0,
              right: 0,
              bottom: height * 0.15,
              child: Center(
                child: Opacity(
                  opacity: plantOpacity,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - plantRise)),
                    child: GrowingPlantImage(
                      species: species,
                      stage: stage,
                      size: height * 0.92,
                      animated: widget.animated,
                      breathe: widget.animated,
                    ),
                  ),
                ),
              ),
            ),

            // 极轻的内描边，和 App 的 hairline 语言一致
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(GlowRadius.lg),
                    border: Border.all(
                      color: widget.forceLight ? GlowColors.hairline : c.hairline,
                    ),
                  ),
                ),
              ),
            ),
          ],
            );
          },
        ),
      ),
    );
  }
}

/// 细进度条。首页和面板共用，避免两处圆角/高度不一致。
class PlantProgressBar extends StatelessWidget {
  final double progress;
  final double height;
  final Color? color;

  const PlantProgressBar({
    super.key,
    required this.progress,
    this.height = 4,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Stack(
        children: [
          Container(height: height, color: c.sunken),
          FractionallySizedBox(
            widthFactor: progress.clamp(0.0, 1.0),
            child: Container(
              height: height,
              color: color ?? GlowColors.exercise,
            ),
          ),
        ],
      ),
    );
  }
}
