import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// 业界顶尖动画配置 - 参考 iOS/Android 原生动画和 Framer Motion
class AnimationConfig {
  AnimationConfig._();

  // ==================== 时长配置 ====================
  
  /// 极快动画 - 用于微交互
  static const Duration instant = Duration(milliseconds: 100);
  
  /// 快速动画 - 用于小型状态变化
  static const Duration fast = Duration(milliseconds: 200);
  
  /// 标准动画 - 用于大多数过渡
  static const Duration normal = Duration(milliseconds: 300);
  
  /// 中等动画 - 用于页面过渡
  static const Duration medium = Duration(milliseconds: 400);
  
  /// 慢速动画 - 用于复杂过渡
  static const Duration slow = Duration(milliseconds: 500);
  
  /// 超慢动画 - 用于入场动画
  static const Duration slower = Duration(milliseconds: 600);

  // ==================== 缓动曲线 ====================
  
  /// 标准缓动 - 用于大多数动画
  static const Curve standardCurve = Curves.easeOutCubic;
  
  /// 弹性缓动 - 用于强调动画
  static const Curve bouncyCurve = Curves.elasticOut;
  
  /// 回弹缓动 - 用于按钮点击
  static const Curve springCurve = Curves.easeOutBack;
  
  /// 减速缓动 - 用于入场
  static const Curve decelerateCurve = Curves.decelerate;
  
  /// 加速缓动 - 用于退场
  static const Curve accelerateCurve = Curves.easeIn;
  
  /// iOS 风格缓动
  static const Curve iosCurve = Cubic(0.25, 0.1, 0.25, 1.0);
  
  /// Material 3 强调缓动
  static const Curve emphasizedCurve = Cubic(0.2, 0.0, 0.0, 1.0);
  
  /// Material 3 标准缓动
  static const Curve standardDecelerate = Cubic(0.0, 0.0, 0.2, 1.0);
  
  /// Material 3 加速缓动  
  static const Curve standardAccelerate = Cubic(0.3, 0.0, 1.0, 1.0);

  // ==================== 弹簧物理配置 ====================
  
  /// 轻柔弹簧 - 用于卡片
  static SpringDescription get gentleSpring => const SpringDescription(
    mass: 1.0,
    stiffness: 200.0,
    damping: 20.0,
  );
  
  /// 标准弹簧 - 用于列表项
  static SpringDescription get standardSpring => const SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 25.0,
  );
  
  /// 弹性弹簧 - 用于按钮反馈
  static SpringDescription get bouncySpring => const SpringDescription(
    mass: 1.0,
    stiffness: 400.0,
    damping: 15.0,
  );
  
  /// 紧凑弹簧 - 用于快速动画
  static SpringDescription get snappySpring => const SpringDescription(
    mass: 1.0,
    stiffness: 500.0,
    damping: 30.0,
  );

  // ==================== 页面过渡配置 ====================
  
  /// 页面过渡时长
  static const Duration pageTransition = Duration(milliseconds: 350);
  
  /// 页面返回过渡时长
  static const Duration pageReverseTransition = Duration(milliseconds: 300);
  
  /// 共享元素过渡时长
  static const Duration heroTransition = Duration(milliseconds: 400);

  // ==================== 入场动画延迟 ====================
  
  /// 错开动画基础延迟
  static const Duration staggerDelay = Duration(milliseconds: 50);
  
  /// 错开动画计算
  static Duration staggerDelayFor(int index) {
    return Duration(milliseconds: 50 * index);
  }
}

/// 自定义弹簧曲线
class SpringCurve extends Curve {
  final SpringDescription spring;
  final double velocity;

  const SpringCurve({
    this.spring = const SpringDescription(mass: 1.0, stiffness: 300.0, damping: 25.0),
    this.velocity = 0.0,
  });

  @override
  double transformInternal(double t) {
    final simulation = SpringSimulation(spring, 0.0, 1.0, velocity);
    return simulation.x(t);
  }
}

/// 页面过渡动画类型
enum PageTransitionType {
  /// iOS 风格滑动
  slide,
  /// 淡入淡出
  fade,
  /// 缩放淡入
  scale,
  /// 共享轴
  sharedAxis,
  /// 容器变换
  containerTransform,
}
