import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/features/garden/models/plant_species.dart';
import 'package:glow_app/features/garden/presentation/widgets/plant_view.dart';

/// 植物动效的共用常量与底层原语。
///
/// 设计原则（改动前务必读）：
/// 1. **只动 Transform 和 Opacity**，绝不动布局 —— 首页这一行在滚动区里，
///    触发 layout 会连带整屏重排。
/// 2. **幅度必须小到「察觉不到在动，但停下来会觉得僵」**。
///    植物是背景情绪，不是播放器；幅度一大就变成贴纸。
/// 3. **只在理解成本为零的时机动**：进场、阶段跃迁、长成。
///    不要让它一直闪，那会变成视觉噪音。
class PlantMotion {
  PlantMotion._();

  /// 静息摆动的周期。5.6 秒是一个不整齐的数：
  /// 整秒周期会和呼吸感的节奏对上，显得机械。
  static const Duration idlePeriod = Duration(milliseconds: 5600);

  /// 摆动角度。0.6° 下，叶尖（距支点约 200px）位移约 2.1px，
  /// 而盆口（距支点约 30px）只位移 0.3px —— 肉眼只看得到叶在动。
  /// 再大就会出现「整盆在晃」的假感。
  static const double idleAngleDeg = 0.6;

  /// 呼吸缩放幅度。与摆动叠乘，让静止时也有极轻微的体积起伏。
  static const double breatheAmplitude = 0.012;

  /// 阶段跃迁的交叉淡入时长
  static const Duration stageCrossFade = Duration(milliseconds: 520);

  /// 长成时刻的总时长
  static const Duration maturityCelebration = Duration(milliseconds: 1100);

  /// 是否应该禁用动效（系统「减少动态效果」）。
  ///
  /// 这是无障碍要求：前庭功能敏感的用户会因持续运动不适。
  /// 关掉后保留瞬时状态变化，只去掉运动本身。
  static bool reducedMotion(BuildContext context) {
    // initState 里不能调 MediaQuery.of（dependOnInheritedWidget 在
    // initState 阶段会抛错）。这里用 getInheritedWidgetOfExactType，
    // 它不注册依赖、可在 initState 安全调用，并且在 build 里也正确。
    final mq = context.getInheritedWidgetOfExactType<MediaQuery>();
    return mq?.data.disableAnimations ?? false;
  }
}

/// 会呼吸的植物。
///
/// 这是让植物「活着」而不是「一张图」的核心 ——
/// 静态 SVG 摆在窗台上，眼睛立刻读出来它是个图标。
class BreathingPlant extends StatefulWidget {
  final PlantSpecies species;
  final int stage;
  final double size;

  /// 是否允许持续摆动。列表里几十株同时呼吸会很吵，
  /// 所以只在「主角位」（首页行、面板大图）打开。
  final bool animated;

  const BreathingPlant({
    super.key,
    required this.species,
    required this.stage,
    this.size = 48,
    this.animated = true,
  });

  @override
  State<BreathingPlant> createState() => _BreathingPlantState();
}

class _BreathingPlantState extends State<BreathingPlant>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: PlantMotion.idlePeriod,
    );
    // 初始相位随机一点：同一屏有两株时不会同步摆动。
    // 用 index 无关的常量偏移即可，不必真的随机（那会让测试不可复现）。
    _controller.value = (widget.size % 7) / 7;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(BreathingPlant oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final reduce = PlantMotion.reducedMotion(context);
    if (widget.animated && !reduce) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else if (_controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = PlantMotion.reducedMotion(context);
    if (!widget.animated || reduce) {
      return PlantImage(
        species: widget.species,
        stage: widget.stage,
        size: widget.size,
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      // 子树只是 SvgPicture，用 child 传进去避免每帧重建
      child: PlantImage(
        species: widget.species,
        stage: widget.stage,
        size: widget.size,
      ),
      builder: (context, child) {
        final t = _controller.value * 2 * math.pi;

        // 摆动：主频 + 一个几乎听不见的二次谐波。
        // 纯正弦看起来像节拍器，叠一点点谐波才有「风」的随机感。
        final sway = math.sin(t) * 0.75 + math.sin(t * 2.13 + 0.7) * 0.25;
        final angle = sway * PlantMotion.idleAngleDeg * math.pi / 180;

        // 呼吸：与摆动错开相位，避免「一挺一挺」
        final breathe = 1 + math.cos(t + 1.1) * PlantMotion.breatheAmplitude * 0.5;

        return Transform.rotate(
          angle: angle,
          // 支点在下沿：盆底不动，只有叶子在摆
          alignment: Alignment.bottomCenter,
          child: Transform.scale(
            scaleX: breathe,
            scaleY: 2 - breathe,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        );
      },
    );
  }
}

/// 阶段跃迁：植物长大一档时的交叉溶解 + 从下往上顶起。
///
/// 不做单纯的淡入淡出，因为那样像「换了一张图」。
/// 加一点上顶和 scale 过冲，读起来才是「长出来」。
class GrowingPlantImage extends StatelessWidget {
  final PlantSpecies species;
  final int stage;
  final double size;
  final bool animated;
  final bool breathe;

  const GrowingPlantImage({
    super.key,
    required this.species,
    required this.stage,
    this.size = 48,
    this.animated = true,
    this.breathe = true,
  });

  @override
  Widget build(BuildContext context) {
    final stageKey = ValueKey('${species.id}_$stage');
    final child = breathe
        ? BreathingPlant(
            key: stageKey,
            species: species,
            stage: stage,
            size: size,
            animated: animated,
          )
        : PlantImage(
            key: stageKey,
            species: species,
            stage: stage,
            size: size,
          );

    if (PlantMotion.reducedMotion(context)) return child;

    return AnimatedSwitcher(
      duration: PlantMotion.stageCrossFade,
      // 让新阶段和旧阶段在交叉期同时存在，且都贴底对齐
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.bottomCenter,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (widget, animation) {
        // AnimatedSwitcher 里：新子件的动画正向播放，旧子件反向播放。
        // 用状态区分，而不是靠静态 key 猜。
        final outgoing = animation.status == AnimationStatus.reverse;

        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              // 新阶段从下方升起；旧阶段原地淡出
              begin: outgoing ? Offset.zero : const Offset(0, 0.10),
              end: Offset.zero,
            ).animate(CurvedAnimation(
              parent: animation,
              curve: outgoing ? Curves.easeIn : Curves.easeOutCubic,
            )),
            child: ScaleTransition(
              scale: Tween<double>(
                begin: outgoing ? 1.0 : 0.94,
                end: 1.0,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: outgoing ? Curves.easeIn : Curves.easeOutBack,
              )),
              alignment: Alignment.bottomCenter,
              child: widget,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// 天数滚动：数字位逐位滚动，读数变化时有分量感。
///
/// 直接换数字会「跳」，而「第 12/30 天」是整个功能里唯一在增长的
/// 量化指标，值得给它一点重量。
class RollingNumber extends StatelessWidget {
  final int value;
  final TextStyle style;
  final Duration duration;

  const RollingNumber({
    super.key,
    required this.value,
    required this.style,
    this.duration = const Duration(milliseconds: 420),
  });

  @override
  Widget build(BuildContext context) {
    if (PlantMotion.reducedMotion(context)) {
      return Text('$value', style: style);
    }

    final digits = '$value'.split('');
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        for (var i = 0; i < digits.length; i++)
          _RollingDigit(
            // 位数变化时（9→10）位置会挪一档，用位置做 key 更稳定
            key: ValueKey(i),
            digit: digits[i],
            place: digits.length - 1 - i,
            style: style,
            duration: duration,
          ),
      ],
    );
  }
}

class _RollingDigit extends StatelessWidget {
  final String digit;
  final int place;
  final TextStyle style;
  final Duration duration;

  const _RollingDigit({
    super.key,
    required this.digit,
    required this.place,
    required this.style,
    required this.duration,
  });

  @override
  Widget build(BuildContext context) {
    final fontSize = style.fontSize ?? 16;
    final textScale = MediaQuery.textScalerOf(context).scale(fontSize) / fontSize;
    // 留 8% 余量：正好卡行高会切掉数字的上下沿，并随系统字体放大倍数缩放
    final height = fontSize * (style.height ?? 1.2) * 1.08 * textScale;

    return ClipRect(
      child: SizedBox(
        height: height,
        child: AnimatedSwitcher(
          // 位数越多滚得越慢：十位不该和个位一样快
          duration: duration + Duration(milliseconds: place * 60),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.center,
            children: [...previous, if (current != null) current],
          ),
          transitionBuilder: (child, animation) {
            final outgoing = animation.status == AnimationStatus.reverse;
            return SlideTransition(
              position: Tween<Offset>(
                begin: Offset(0, outgoing ? -0.9 : 0.9),
                end: Offset.zero,
              ).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: Text(
            digit,
            key: ValueKey(digit),
            style: style.copyWith(
              // 等宽数字：滚动过程中宽度不跳
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// 长成时刻的庆祝：一圈暖光从盆底扩开 + 植株弹性落定。
///
/// 刻意不用粒子：碎屑在小尺寸里像噪点，而且没有「成长完成」
/// 这种收束的语义。一圈扩散开的光读起来是「它成了」，更准。
class MaturityCelebration extends StatefulWidget {
  final Widget child;
  final bool play;
  final VoidCallback? onCompleted;
  final Color glowColor;

  const MaturityCelebration({
    super.key,
    required this.child,
    required this.play,
    this.onCompleted,
    this.glowColor = GlowColors.honey,
  });

  @override
  State<MaturityCelebration> createState() => _MaturityCelebrationState();
}

class _MaturityCelebrationState extends State<MaturityCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: PlantMotion.maturityCelebration,
    );
    if (widget.play) _start();
  }

  @override
  void didUpdateWidget(MaturityCelebration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.play && !oldWidget.play) _start();
  }

  void _start() {
    if (PlantMotion.reducedMotion(context)) {
      // 不播动画，但回调必须照发：调用方靠它推进状态
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onCompleted?.call();
      });
      return;
    }
    _controller.forward(from: 0).then((_) {
      if (mounted) widget.onCompleted?.call();
    });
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
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;

        // 光环：0 → 0.28 展开到最亮，之后淡出
        final ringT = Curves.easeOutCubic.transform((t / 0.28).clamp(0.0, 1.0));
        final ringOpacity = t < 0.12
            ? t / 0.12
            : (1 - (t - 0.12) / 0.72).clamp(0.0, 1.0);

        // 植株：先轻轻一压（蓄力），再用弹性曲线回弹到 1.0 之上再落定
        final bounce = t < 0.22
            ? 1 - 0.04 * Curves.easeOut.transform(t / 0.22)
            : 1 +
                0.055 *
                    Curves.elasticOut.transform(
                      ((t - 0.22) / 0.78).clamp(0.0, 1.0),
                    );

        return Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            if (t > 0 && t < 1)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Transform.scale(
                      scale: 0.45 + ringT * 1.5,
                      child: Opacity(
                        opacity: ringOpacity * 0.6,
                        child: Container(
                          width: 200,
                          height: 200,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                widget.glowColor.withValues(alpha: 0),
                                widget.glowColor.withValues(alpha: 0.5),
                                widget.glowColor.withValues(alpha: 0),
                              ],
                              stops: const [0.44, 0.72, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Transform.scale(
              scale: bounce,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ],
        );
      },
    );
  }
}

/// 面板内分段入场：窗台 → 植物 → 文字。
///
/// 一次性全淡入会显得「廉价」。分开进场能让人先看到场景，
/// 再注意到植物，最后读到数字 —— 这是有观看顺序的。
///
/// 用一个 controller 驱动所有子项，不为每个子项起独立 controller
/// 和 Future.delayed（那些在面板快速开关时无法取消）。
class StaggeredReveal extends StatefulWidget {
  final List<Widget> children;
  final Duration initialDelay;
  final Duration itemDelay;
  final Duration itemDuration;
  final Offset beginOffset;

  const StaggeredReveal({
    super.key,
    required this.children,
    this.initialDelay = Duration.zero,
    this.itemDelay = const Duration(milliseconds: 70),
    this.itemDuration = const Duration(milliseconds: 420),
    this.beginOffset = const Offset(0, 14),
  });

  @override
  State<StaggeredReveal> createState() => _StaggeredRevealState();
}

class _StaggeredRevealState extends State<StaggeredReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.initialDelay +
          widget.itemDelay * widget.children.length +
          widget.itemDuration,
    );

    if (PlantMotion.reducedMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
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
        final totalMs = _controller.duration?.inMilliseconds ?? 1;
        final elapsedMs = _controller.value * totalMs;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              _buildItem(i, elapsedMs),
          ],
        );
      },
    );
  }

  Widget _buildItem(int index, double elapsedMs) {
    final startMs =
        widget.initialDelay.inMilliseconds + widget.itemDelay.inMilliseconds * index;
    final t = ((elapsedMs - startMs) / widget.itemDuration.inMilliseconds)
        .clamp(0.0, 1.0);
    final curved = Curves.easeOutCubic.transform(t);

    return Opacity(
      opacity: curved,
      child: Transform.translate(
        offset: Offset(
          widget.beginOffset.dx * (1 - curved),
          widget.beginOffset.dy * (1 - curved),
        ),
        child: widget.children[index],
      ),
    );
  }
}

/// 分享卡的入场：从下方抬起并轻微回正。
///
/// 一点旋转（-1.2° → 0）让卡片像被「放」在桌上，而不是凭空出现。
/// 幅度必须小，大了会像故障。
class CardLiftIn extends StatefulWidget {
  final Widget child;
  final Duration delay;

  const CardLiftIn({super.key, required this.child, this.delay = Duration.zero});

  @override
  State<CardLiftIn> createState() => _CardLiftInState();
}

class _CardLiftInState extends State<CardLiftIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.delay + const Duration(milliseconds: 620),
    );

    if (PlantMotion.reducedMotion(context)) {
      _controller.value = 1;
      return;
    }
    // 延迟也由 controller 承担：widget 提前销毁时一并释放，
    // 不会留下 Future.delayed 那种悬挂回调。
    _controller.forward(from: 0);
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
      child: widget.child,
      builder: (context, child) {
        final total = _controller.duration!.inMilliseconds;
        final t = ((_controller.value * total - widget.delay.inMilliseconds) /
                620)
            .clamp(0.0, 1.0);

        // 前 70% 抬升，后 55% 回正（两段有重叠，避免动作断开）
        final rise = Curves.easeOutCubic.transform((t / 0.7).clamp(0.0, 1.0));
        final straighten =
            Curves.easeOutCubic.transform(((t - 0.45) / 0.55).clamp(0.0, 1.0));

        return Opacity(
          opacity: rise,
          child: Transform.translate(
            offset: Offset(0, 28 * (1 - rise)),
            child: Transform.rotate(
              angle: (-1.2 * (1 - straighten)) * math.pi / 180,
              child: Transform.scale(
                scale: 0.97 + 0.03 * rise,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 标本卡的错峰入场。
///
/// 关键：GridView 只构建一次，每张卡各自用 AnimatedBuilder 监听
/// 同一个 controller。若把整个网格塞进一个 AnimatedBuilder，
/// 每帧都会重建所有卡片 —— 一册几十枚时会明显掉帧。
class HerbariumStagger extends StatefulWidget {
  final Duration duration;
  final Widget child;

  /// 单张卡的动画进度（0..1）。由 [StaggeredHerbariumItem] 调用。
  const HerbariumStagger({
    super.key,
    required this.duration,
    required this.child,
  });

  @override
  State<HerbariumStagger> createState() => HerbariumStaggerState();
}

class HerbariumStaggerState extends State<HerbariumStagger>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;

  static const int perItemMs = 45;
  static const int itemMs = 380;

  /// 只让前 12 张真正错峰：再往后的卡片入场时早已滚出屏幕
  static const int staggerLimit = 12;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(vsync: this, duration: widget.duration);
    if (PlantMotion.reducedMotion(context)) {
      controller.value = 1;
    } else {
      controller.forward();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  /// 第 [index] 张卡的进度
  double progressFor(int index) {
    if (index >= staggerLimit) return 1;
    final elapsedMs = controller.value * controller.duration!.inMilliseconds;
    return ((elapsedMs - index * perItemMs) / itemMs).clamp(0.0, 1.0);
  }
}

/// 用 [HerbariumStagger] 的进度做进场的单张卡
class StaggeredHerbariumItem extends StatelessWidget {
  final int index;
  final Widget child;

  const StaggeredHerbariumItem({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final stagger = context.findAncestorStateOfType<HerbariumStaggerState>();
    if (stagger == null || PlantMotion.reducedMotion(context)) {
      return child;
    }

    return AnimatedBuilder(
      animation: stagger.controller,
      child: child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(stagger.progressFor(index));
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - t)),
            child: Transform.scale(scale: 0.94 + 0.06 * t, child: child),
          ),
        );
      },
    );
  }
}
