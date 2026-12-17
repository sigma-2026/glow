import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 统一物理按压微反馈组件
///
/// 按下瞬间 0.97 微缩 + 轻微压暗，松手弹回，并按需触发轻触感反馈；
/// 尊重系统「减少动态效果」（disableAnimations），无障碍下仅保留透明度反馈。
class GlowPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final double pressedOpacity;
  final bool haptic;
  final bool enabled;
  final String? semanticLabel;

  /// 语义节点是否带 `onTap` 动作。只给标签不给动作时，读屏只会念出文字，
  /// 双击激活仍落在原始手势上、不会把节点识别为可点按钮（uiautomator 里 class=View 无 clickable）。
  /// 仅在 GlowPressable 自己持有 `onTap` 时生效。
  final bool semanticTapAction;
  final bool semanticButton;

  /// 给了 [semanticLabel] 时，默认把子树语义合并进来（excludeSemantics），
  /// 否则父节点和里面每个 Text/Icon 会各成一个同位置的节点，读屏逐条念两遍。
  /// 只有里面还嵌着独立可交互控件时才应关掉。
  final bool excludeChildSemantics;
  final HitTestBehavior behavior;

  const GlowPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
    this.pressedOpacity = 0.88,
    this.haptic = true,
    this.enabled = true,
    this.semanticLabel,
    this.semanticTapAction = true,
    this.semanticButton = true,
    this.excludeChildSemantics = true,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<GlowPressable> createState() => _GlowPressableState();
}

class _GlowPressableState extends State<GlowPressable> {
  bool _pressed = false;

  bool get _isInteractive =>
      widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _handleTap() {
    if (!_isInteractive || widget.onTap == null) return;
    if (widget.haptic) {
      HapticFeedback.selectionClick();
    }
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final activePress = _pressed && _isInteractive;

    Widget content = AnimatedScale(
      scale: (activePress && !reducedMotion) ? widget.pressedScale : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: !widget.enabled
            ? 0.45
            : (activePress ? widget.pressedOpacity : 1.0),
        duration: const Duration(milliseconds: 110),
        child: widget.child,
      ),
    );

    content = GestureDetector(
      behavior: widget.behavior,
      onTapDown: _isInteractive ? (_) => _setPressed(true) : null,
      onTapUp: _isInteractive ? (_) => _setPressed(false) : null,
      onTapCancel: _isInteractive ? () => _setPressed(false) : null,
      onTap: _isInteractive && widget.onTap != null ? _handleTap : null,
      onLongPress: _isInteractive ? widget.onLongPress : null,
      child: content,
    );

    if (widget.semanticLabel != null) {
      final interactive =
          _isInteractive && (widget.onTap != null || widget.onLongPress != null);
      return Semantics(
        container: true,
        excludeSemantics: widget.excludeChildSemantics,
        button: widget.semanticButton,
        enabled: widget.enabled,
        label: widget.semanticLabel,
        onTap: (widget.semanticTapAction && interactive)
            ? (widget.onTap != null ? _handleTap : () => widget.onLongPress?.call())
            : null,
        child: content,
      );
    }

    return content;
  }
}
