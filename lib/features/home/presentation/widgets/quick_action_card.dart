import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';

/// 快捷操作数据
class QuickActionData {
  final IconData icon;
  final String label;
  final Color color;
  final String route;
  final GlowRecordType? quickRecordType;

  const QuickActionData({
    required this.icon,
    required this.label,
    required this.color,
    required this.route,
    this.quickRecordType,
  });
}

/// 快捷操作卡片 - 简洁横向列表样式
/// 点击打开快速记录弹窗，长按进入详情页
class QuickActionCard extends StatefulWidget {
  final QuickActionData data;
  final int index;

  const QuickActionCard({
    super.key,
    required this.data,
    this.index = 0,
  });

  @override
  State<QuickActionCard> createState() => _QuickActionCardState();
}

class _QuickActionCardState extends State<QuickActionCard>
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
      end: 0.92,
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

  void _onTapDown(TapDownDetails details) {
    _controller.forward();
    HapticFeedback.lightImpact();
  }

  void _onTapUp(TapUpDetails details) {
    _controller.reverse();
  }

  void _onTapCancel() {
    _controller.reverse();
  }

  void _onTap() {
    HapticFeedback.mediumImpact();
    // 点击打开快速记录弹窗
    if (widget.data.quickRecordType != null) {
      showGlowRecordSheet(
        context,
        initialType: widget.data.quickRecordType!,
      );
    } else {
      Navigator.pushNamed(context, widget.data.route);
    }
  }

  void _onLongPress() {
    HapticFeedback.heavyImpact();
    // 长按进入详情页面
    Navigator.pushNamed(context, widget.data.route);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    
    // 使用 ScaleTransition 替代 AnimatedBuilder + Transform.scale
    return ScaleTransition(
      scale: _scaleAnimation,
      child: GestureDetector(
        onTapDown: _onTapDown,
        onTapUp: _onTapUp,
        onTapCancel: _onTapCancel,
        onTap: _onTap,
        onLongPress: _onLongPress,
        // 使用 AnimatedBuilder 监听动画状态控制边框和阴影
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final isPressed = _controller.value > 0;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    widget.data.color.withOpacity(isDark ? 0.25 : 0.15),
                    widget.data.color.withOpacity(isDark ? 0.15 : 0.08),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isPressed 
                      ? widget.data.color.withOpacity(0.6) 
                      : widget.data.color.withOpacity(isDark ? 0.3 : 0.2),
                  width: isPressed ? 2 : 1,
                ),
                boxShadow: isPressed
                    ? [
                        BoxShadow(
                          color: widget.data.color.withOpacity(0.3),
                          blurRadius: 12,
                          spreadRadius: 0,
                        ),
                      ]
                    : null,
              ),
              child: child,
            );
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.data.icon,
                size: 20,
                color: isDark 
                    ? widget.data.color.withOpacity(0.9) 
                    : widget.data.color,
              ),
              const SizedBox(width: 8),
              Text(
                widget.data.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? colorScheme.onSurface
                      : widget.data.color.withOpacity(0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 快捷操作横向列表组件
class QuickActionRow extends StatelessWidget {
  final List<QuickActionData> actions;

  const QuickActionRow({
    super.key,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: actions.asMap().entries.map((entry) {
          final index = entry.key;
          final action = entry.value;
          return Padding(
            padding: EdgeInsets.only(
              left: index == 0 ? 0 : 8,
              right: 0,
            ),
            child: QuickActionCard(
              data: action,
              index: index,
            ),
          );
        }).toList(),
      ),
    );
  }
}
