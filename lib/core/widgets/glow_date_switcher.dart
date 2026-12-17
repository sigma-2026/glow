import 'package:flutter/material.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';

/// 饮食/运动页头部极简切天胶囊（< 今天 >，点击中间日期可直跳日历）
class GlowDateSwitcher extends StatelessWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onChanged;

  const GlowDateSwitcher({
    super.key,
    required this.selectedDate,
    required this.onChanged,
  });

  bool _isToday(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = selectedDate.isAfter(today) ? today : selectedDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (picked != null) {
      onChanged(DateTime(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final canGoForward = !_isToday(selectedDate);
    // 与日期选择器的 firstDate 对齐：到 2020-01-01 就不能再往前翻，
    // 否则会翻进一个永远空白的日期。
    final canGoBackward = selectedDate.isAfter(DateTime(2020, 1, 1));
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final prevIcon =
        isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded;
    final nextIcon =
        isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded;

    final mL10n = MaterialLocalizations.of(context);
    final dateLabel = AppRelativeDate.shortLabel(selectedDate);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ArrowBtn(
            icon: prevIcon,
            semanticLabel: mL10n.previousPageTooltip,
            enabled: canGoBackward,
            onTap: canGoBackward
                ? () {
                    onChanged(DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day - 1,
                    ));
                  }
                : null,
          ),
          GlowPressable(
            semanticLabel: dateLabel,
            onTap: () => _pickDate(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dateLabel,
                      style: TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.expand_more_rounded,
                      size: 16,
                      color: c.inkSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          _ArrowBtn(
            icon: nextIcon,
            semanticLabel: mL10n.nextPageTooltip,
            enabled: canGoForward,
            onTap: canGoForward
                ? () {
                    onChanged(DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day + 1,
                    ));
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

class _ArrowBtn extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback? onTap;

  const _ArrowBtn({
    required this.icon,
    required this.semanticLabel,
    required this.enabled,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return GlowPressable(
      semanticLabel: semanticLabel,
      enabled: enabled,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        child: Center(
          child: Icon(
            icon,
            size: 20,
            color: enabled ? c.ink : c.hairline,
          ),
        ),
      ),
    );
  }
}
