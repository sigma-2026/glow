import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';

/// 底部拇指区导航条
///
/// 产品准则：所有操作都应在单手拇指够得到的位置。
/// 手机上半部分（尤其是左上角）是最难够到的地方，
/// 所以二级页面的「返回」不能钉在 AppBar 左上角。
///
/// 用法：页面去掉 AppBar 的 leading，改成
/// `bottomNavigationBar: GlowThumbBar(...)`。
class GlowThumbBar extends StatelessWidget {
  /// 主操作（可选）。不传则只显示返回。
  final Widget? primaryAction;

  /// 主操作左侧的次要圆钮（可选），例如相册、筛选。
  final Widget? secondaryAction;

  /// 顶部是否加一条分割线
  final bool showDivider;

  const GlowThumbBar({
    super.key,
    this.primaryAction,
    this.secondaryAction,
    this.showDivider = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: c.canvas,
        border: showDivider
            ? Border(top: BorderSide(color: c.hairline, width: 1))
            : null,
      ),
      child: Row(
        children: [
          _GlowBackButton(),
          if (secondaryAction != null) ...[
            const SizedBox(width: 10),
            secondaryAction!,
          ],
          if (primaryAction != null) ...[
            const SizedBox(width: 10),
            Expanded(child: primaryAction!),
          ],
        ],
      ),
    );
  }
}

class _GlowBackButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return GlowPressable(
      // 17 种语言下都念「返回」是最刺眼的无障碍缺陷：
      // commonBack 在每套 ARB 里都有本地化写法。
      semanticLabel: context.l10n.commonBack,
      haptic: false,
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).maybePop();
      },
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: c.surface,
          shape: BoxShape.circle,
          border: Border.all(color: c.hairline),
        ),
        child: Icon(
          Icons.arrow_back_rounded,
          size: 22,
          color: c.inkOnWarm,
          // RTL 下「返回」箭头应指向右侧
          textDirection: Directionality.of(context),
        ),
      ),
    );
  }
}

/// 珊瑚色主操作按钮，配合 [GlowThumbBar] 使用
class GlowPrimaryAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final Color? backgroundColor;

  const GlowPrimaryAction({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final active = enabled && onTap != null;
    final c = context.glowColors;
    return GlowPressable(
      enabled: active,
      semanticLabel: label,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          gradient: active && backgroundColor == null
              ? GlowDecorations.coralGradient
              : null,
          color: !active
              ? c.sunken
              : backgroundColor,
          borderRadius: BorderRadius.circular(28),
          boxShadow: active ? GlowDecorations.coralGlow() : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 21,
              color: active ? Colors.white : c.inkTertiary,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : c.inkTertiary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
