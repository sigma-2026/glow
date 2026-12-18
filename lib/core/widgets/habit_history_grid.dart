import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';

/// 30 天习惯交互格子（供睡眠页与饮水页共用）
class HabitHistoryGrid extends StatelessWidget {
  final String title;
  final Map<String, bool> statusByDate; // true=达标, false=未达标, 缺失=未记录
  final Color achievedColor;
  final ValueChanged<String> onTapDate;
  final String? selectedDateStr;

  const HabitHistoryGrid({
    super.key,
    required this.title,
    required this.statusByDate,
    required this.achievedColor,
    required this.onTapDate,
    this.selectedDateStr,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final gt = context.glowText;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayStr = AppDateUtils.dateToString(today);

    final days = [
      for (var i = 29; i >= 0; i--)
        DateTime(today.year, today.month, today.day - i),
    ];
    final leadingBlanks = days.first.weekday - 1;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: gt.sectionTitle.copyWith(color: c.ink),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  context.l10n.habitTapDayToToggle,
                  maxLines: 2,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: gt.label.copyWith(color: c.inkTertiary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var w = 1; w <= 7; w++)
                Expanded(
                  child: Center(
                    child: Text(
                      AppDateUtils.weekdayShortNameByNumber(w),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: gt.label.copyWith(
                        fontSize: 11,
                        color: c.inkTertiary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: leadingBlanks + days.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              if (index < leadingBlanks) {
                return const SizedBox.shrink();
              }
              final day = days[index - leadingBlanks];
              final dateStr = AppDateUtils.dateToString(day);
              final status = statusByDate[dateStr];
              final isToday = dateStr == todayStr;
              final isSelected = selectedDateStr != null && dateStr == selectedDateStr;
              final isFirstOfMonth = day.day == 1;

              final Color bg;
              final Color fg;
              final Border? border;
              final String statusLabel;
              if (status == true) {
                bg = achievedColor;
                fg = Colors.white;
                border = isSelected && !isToday
                    ? Border.all(color: GlowColors.coral, width: 2)
                    : null;
                statusLabel = context.l10n.commonAchieved;
              } else if (status == false) {
                bg = c.chartNotAchieved.withValues(alpha: 0.14);
                fg = c.chartNotAchieved;
                border = isSelected && !isToday
                    ? Border.all(color: GlowColors.coral, width: 2)
                    : null;
                statusLabel = context.l10n.commonNotAchieved;
              } else {
                bg = c.sunkener;
                fg = (isSelected || isToday) ? c.coralText : c.inkTertiary;
                border = isSelected
                    ? Border.all(color: GlowColors.coral, width: 2)
                    : isToday
                        ? Border.all(color: GlowColors.coral, width: 1.5)
                        : Border.all(color: c.hairline, width: 1);
                statusLabel = context.l10n.commonNotRecorded;
              }
              final dateLabel = AppDateUtils.formatDisplayDate(day);

              return Semantics(
                button: true,
                label: '$dateLabel, $statusLabel',
                onTap: () => onTapDate(dateStr),
                excludeSemantics: true,
                child: GlowPressable(
                  onTap: () => onTapDate(dateStr),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(10),
                      border: border,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              ltrNumber('${day.day}'),
                              style: TextStyle(
                                fontFamily: GlowFonts.display,
                                fontSize: 12,
                                fontWeight: isToday || status != null
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: fg,
                              ),
                            ),
                          ),
                        ),
                        if (isFirstOfMonth)
                          Positioned(
                            bottom: 3,
                            child: Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: status == true
                                    ? Colors.white.withValues(alpha: 0.9)
                                    : GlowColors.coral.withValues(alpha: 0.75),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendChip(
                color: achievedColor,
                label: context.l10n.commonAchieved,
              ),
              _LegendChip(
                color: c.chartNotAchieved.withValues(alpha: 0.14),
                borderColor: c.chartNotAchieved.withValues(alpha: 0.35),
                label: context.l10n.commonNotAchieved,
              ),
              _LegendChip(
                color: c.sunkener,
                borderColor: c.hairline,
                label: context.l10n.commonNotRecorded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  final Color color;
  final Color? borderColor;
  final String label;

  const _LegendChip({
    required this.color,
    this.borderColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final gt = context.glowText;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: borderColor != null ? Border.all(color: borderColor!) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: gt.label.copyWith(fontSize: 11, color: c.inkSecondary),
        ),
      ],
    );
  }
}
