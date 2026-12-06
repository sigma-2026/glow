import 'package:flutter/material.dart';
import 'animation_config.dart';

/// 高级页面过渡路由
class AdvancedPageRoute<T> extends PageRoute<T> {
  final Widget page;
  final PageTransitionType transitionType;
  
  AdvancedPageRoute({
    required this.page,
    this.transitionType = PageTransitionType.slide,
    super.settings,
  });

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => AnimationConfig.pageTransition;

  @override
  Duration get reverseTransitionDuration => AnimationConfig.pageReverseTransition;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return page;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    switch (transitionType) {
      case PageTransitionType.slide:
        return _buildSlideTransition(animation, secondaryAnimation, child);
      case PageTransitionType.fade:
        return _buildFadeTransition(animation, child);
      case PageTransitionType.scale:
        return _buildScaleTransition(animation, child);
      case PageTransitionType.sharedAxis:
        return _buildSharedAxisTransition(animation, secondaryAnimation, child);
      case PageTransitionType.containerTransform:
        return _buildContainerTransformTransition(animation, secondaryAnimation, child);
    }
  }

  /// iOS 风格滑动过渡 - 业界顶尖
  Widget _buildSlideTransition(
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // 新页面从右边滑入
    final slideIn = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.iosCurve,
    ));

    // 当前页面轻微左移
    final slideOut = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.3, 0.0),
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: AnimationConfig.iosCurve,
    ));

    // 淡入效果
    final fadeIn = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    ));

    // 遮罩效果
    final fadeOut = Tween<double>(
      begin: 1.0,
      end: 0.9,
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: AnimationConfig.iosCurve,
    ));

    return SlideTransition(
      position: slideOut,
      child: FadeTransition(
        opacity: fadeOut,
        child: SlideTransition(
          position: slideIn,
          child: FadeTransition(
            opacity: fadeIn,
            child: child,
          ),
        ),
      ),
    );
  }

  /// 淡入淡出过渡
  Widget _buildFadeTransition(Animation<double> animation, Widget child) {
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: AnimationConfig.standardCurve,
      ),
      child: child,
    );
  }

  /// 缩放淡入过渡
  Widget _buildScaleTransition(Animation<double> animation, Widget child) {
    final scale = Tween<double>(
      begin: 0.92,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.emphasizedCurve,
    ));

    final fade = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
    ));

    return FadeTransition(
      opacity: fade,
      child: ScaleTransition(
        scale: scale,
        child: child,
      ),
    );
  }

  /// Material 3 共享轴过渡
  Widget _buildSharedAxisTransition(
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final slideIn = Tween<Offset>(
      begin: const Offset(0.0, 0.03),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.emphasizedCurve,
    ));

    final scaleOut = Tween<double>(
      begin: 1.0,
      end: 0.95,
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: AnimationConfig.emphasizedCurve,
    ));

    final fadeIn = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    ));

    final fadeOut = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0.0, 0.3, curve: Curves.easeIn),
    ));

    return FadeTransition(
      opacity: fadeOut,
      child: ScaleTransition(
        scale: scaleOut,
        child: SlideTransition(
          position: slideIn,
          child: FadeTransition(
            opacity: fadeIn,
            child: child,
          ),
        ),
      ),
    );
  }

  /// 容器变换过渡
  Widget _buildContainerTransformTransition(
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final scale = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.emphasizedCurve,
    ));

    final fade = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: const Interval(0.1, 0.6, curve: Curves.easeOut),
    ));

    final scaleOut = Tween<double>(
      begin: 1.0,
      end: 1.1,
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: AnimationConfig.emphasizedCurve,
    ));

    final fadeOut = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0.0, 0.3, curve: Curves.easeIn),
    ));

    return FadeTransition(
      opacity: fadeOut,
      child: ScaleTransition(
        scale: scaleOut,
        child: FadeTransition(
          opacity: fade,
          child: ScaleTransition(
            scale: scale,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Hero 增强包装器
class HeroCard extends StatelessWidget {
  final String tag;
  final Widget child;
  final BorderRadius? borderRadius;

  const HeroCard({
    super.key,
    required this.tag,
    required this.child,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: tag,
      flightShuttleBuilder: (
        BuildContext flightContext,
        Animation<double> animation,
        HeroFlightDirection flightDirection,
        BuildContext fromHeroContext,
        BuildContext toHeroContext,
      ) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            return Material(
              color: Colors.transparent,
              borderRadius: borderRadius ?? BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: this.child,
            );
          },
        );
      },
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius ?? BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}
