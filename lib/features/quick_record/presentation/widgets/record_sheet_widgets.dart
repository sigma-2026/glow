part of '../glow_record_sheet.dart';

// ------------------------------------------------------------------ 组件

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GlowPressable(
      semanticLabel: context.l10n.recordCloseSheet,
      onTap: onTap,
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
            child: Icon(icon, size: 18, color: context.glowColors.inkOnWarm),
          ),
        ),
      ),
    );
  }
}

/// 主路径：巨大的拍照按钮
class _BigCaptureButton extends StatelessWidget {
  final bool busy;
  final String label;
  final String sub;
  final VoidCallback onTap;

  /// 键盘弹起时用横条形态，省一半高度
  final bool compact;

  const _BigCaptureButton({
    required this.busy,
    required this.label,
    required this.sub,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return GlowPressable(
      enabled: !busy,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: compact ? 58 : 148,
        decoration: BoxDecoration(
          gradient: GlowDecorations.coralGradient,
          borderRadius: BorderRadius.circular(GlowRadius.lg),
          boxShadow: GlowDecorations.coralGlow(),
        ),
        child: busy
            ? const Center(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              )
            : compact
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.photo_camera_outlined,
                          size: 22, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          fontFamily: GlowFonts.display,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.photo_camera_outlined,
                          size: 38, color: Colors.white),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          fontFamily: GlowFonts.display,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sub,
                        style: const TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 12,
                          color: Color(0xFFFFE4E2),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _SecondaryButton({
    required this.icon,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return GlowPressable(
      enabled: onTap != null,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minHeight: 48),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? c.coralSoft : c.sunken,
          borderRadius: BorderRadius.circular(GlowRadius.md),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18,
                color: selected ? c.coralText : c.inkOnWarm),
            const SizedBox(width: 7),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: selected ? c.coralText : c.inkOnWarm,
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

class _BigSaveButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onTap;

  const _BigSaveButton({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // 显式给出 button + label 语义：只有视觉按钮、语义树里却不可点击时，
    // 读屏用户点不到保存。
    return Semantics(
      button: true,
      enabled: !busy,
      label: label,
      onTap: busy ? null : onTap,
      excludeSemantics: true,
      child: GlowPressable(
        enabled: !busy,
        onTap: onTap,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: GlowColors.coralText,
            borderRadius: BorderRadius.circular(19),
            boxShadow: GlowDecorations.coralGlow(),
          ),
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// 体重数值编辑区
///
/// 只有 ±0.1 的按钮时，从 60 调到 70 要点 100 次。
/// 这里补上长按连续调整：按住持续变化，越按越快，
/// 一个拇指动作就能跨越整个量程。
class _WeightValueEditor extends StatefulWidget {
  final double weightKg;
  final WeightUnit unit;
  final bool loaded;
  final ValueChanged<double> onChanged;

  const _WeightValueEditor({
    required this.weightKg,
    required this.unit,
    required this.loaded,
    required this.onChanged,
  });

  @override
  State<_WeightValueEditor> createState() => _WeightValueEditorState();
}

class _WeightValueEditorState extends State<_WeightValueEditor> {
  Timer? _timer;
  int _holdTicks = 0;
  /// 连续调整时的本地游标（当前展示单位，见 _startHold 注释）
  late double _cursorDisplay;

  void _startHold(int direction) {
    HapticFeedback.selectionClick();
    _holdTicks = 0;
    _timer?.cancel();
    // 用本地游标累加，不能每次读 widget.weightKg ——
    // 父组件 rebuild 之前 widget 还是旧值，
    // 连续触发时会反复算同一个数，看起来像「只动一步」。
    _cursorDisplay = widget.unit.fromKg(widget.weightKg);
    _applyStep(direction, widget.unit.fineStep);
    // 按住越久步子越大，但封顶在 2×fine（约 2 kg/s）：
    // 原先最后阶段按 coarse*2/80ms 冲到 12.5 kg/s，用户想停在某个数根本停不住。
    _timer = Timer.periodic(const Duration(milliseconds: 90), (t) {
      _holdTicks++;
      final fine = widget.unit.fineStep;
      final step = _holdTicks < 6
          ? fine
          : _holdTicks < 14
              ? fine * 2
              : fine * 3;
      _applyStep(direction, step);
    });
  }

  void _applyStep(int direction, double step) {
    final nextDisplay =
        double.parse((_cursorDisplay + direction * step).toStringAsFixed(1));
    if (nextDisplay >= widget.unit.minDisplay &&
        nextDisplay <= widget.unit.maxDisplay) {
      _cursorDisplay = nextDisplay;
      widget.onChanged(widget.unit.toKg(nextDisplay));
    }
  }

  void _stopHold() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 数值编辑区整体锁定 LTR：
    //
    // 1) 阿语 RTL 下，Row 会自动镜像，'减' 跑到右边、'加' 跑到左边，
    //    但 keyboard_arrow_left/right 这两个图标本身不随方向翻转，
    //    结果两个箭头都朝内指着数字 —— 用户很容易按反方向。
    // 2) 数字 + 单位也必须保持 LTR 阅读顺序。
    //
    // 锁定后布局与 LTR 完全一致：左减右加，箭头朝外。
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 左侧热区：长按连续减
        _HoldZone(
          icon: Icons.remove_rounded,
          onStart: () => _startHold(-1),
          onEnd: _stopHold,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: GlowPressable(
            semanticLabel: widget.loaded
                ? '${widget.unit.format(widget.weightKg)}, ${context.l10n.weightEditTitle}'
                : context.l10n.weightEditTitle,
            onTap: () async {
              final typedKg = await showWeightNumericInputDialog(
                context,
                initialWeightKg: widget.weightKg,
                unit: widget.unit,
              );
              if (typedKg != null) {
                widget.onChanged(typedKg);
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  // 小数符号跟随语言（德语 60,1 / 英语 60.1）；
                  // 这里只用于显示，解析仍走 double。
                  widget.loaded
                      ? widget.unit.formatValue(widget.weightKg)
                      : '--',
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 46,
                    fontWeight: FontWeight.w600,
                    color: context.glowColors.ink,
                    height: 1.05,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.unit.localizedSymbol,
                      style: TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: context.glowColors.successText,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      Icons.edit_outlined,
                      size: 14,
                      color: context.glowColors.inkTertiary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      context.l10n.recordWeightTapToType,
                      style: TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 11,
                        color: context.glowColors.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        // 右侧热区：长按连续加
        _HoldZone(
          icon: Icons.add_rounded,
          onStart: () => _startHold(1),
          onEnd: _stopHold,
        ),
      ],
      ),
    );
  }
}

class _HoldZone extends StatelessWidget {
  final IconData icon;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  const _HoldZone({
    required this.icon,
    required this.onStart,
    required this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    final label = icon == Icons.add_rounded
        ? context.l10n.recordWeightIncreaseHold
        : context.l10n.recordWeightDecreaseHold;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        // 用 tapDown 而不是 longPress：按住立刻开始连续调整，
        // 松手停止。单击 = 按住后立即松手，同样走一步。
        onTapDown: (_) => onStart(),
        onTapUp: (_) => onEnd(),
        onTapCancel: onEnd,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Icon(icon, size: 24, color: context.glowColors.inkTertiary),
        ),
      ),
    );
  }
}

/// 标题与副标题的拼接标点：中文/日文用全角停顿，其余按英文句点。
String _joinTitleSub(BuildContext context, String title, String sub) {
  final code = Localizations.localeOf(context).languageCode;
  if (code == 'zh') return '$title，$sub';
  if (code == 'ja') return '$title、$sub';
  return '$title. $sub';
}

class _WeightQuickDeltaChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _WeightQuickDeltaChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GlowPressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: GlowFonts.display,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: c.inkOnWarm,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}


/// 日期两侧的 ‹ › 小步进按钮：一次只回退/前进一天，比反复开日历快。
class _DateStepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _DateStepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: SizedBox(
            width: 44,
            height: 48,
            child: Icon(
              icon,
              size: 22,
              color: enabled
                  ? c.inkSecondary
                  : c.inkTertiary.withValues(alpha: 0.35),
            ),
          ),
        ),
      ),
    );
  }
}
