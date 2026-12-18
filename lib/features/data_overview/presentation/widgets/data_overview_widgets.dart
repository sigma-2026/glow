part of '../pages/data_overview_page.dart';

class _Statistics {
  final int totalDays;
  final int weightRecords;
  final int sleepTotal;
  final int sleepAchieved;
  final int waterTotal;
  final int waterAchieved;
  final int exerciseDays;
  final int breakfastCount;
  final int lunchCount;
  final int dinnerCount;
  final int snackCount;
  final int beverageCount;
  final int snackDays;
  final double snackPercentage;
  final double avgSnacksPerDay;
  
  _Statistics({
    required this.totalDays,
    required this.weightRecords,
    required this.sleepTotal,
    required this.sleepAchieved,
    required this.waterTotal,
    required this.waterAchieved,
    required this.exerciseDays,
    required this.breakfastCount,
    required this.lunchCount,
    required this.dinnerCount,
    required this.snackCount,
    required this.beverageCount,
    required this.snackDays,
    required this.snackPercentage,
    required this.avgSnacksPerDay,
  });
}

class _StatSection extends StatelessWidget {
  final String title;
  final List<_StatItem> items;
  
  const _StatSection({
    required this.title,
    required this.items,
  });
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        ...items.map((item) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(item.icon, size: 16, color: item.color),
              const SizedBox(width: 8),
              Text(item.label),
              const Spacer(),
              Text(
                item.value,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: item.color,
                ),
              ),
            ],
          ),
        )),
      ],
    );
  }
}

class _StatItem {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  
  _StatItem(this.label, this.value, this.icon, this.color);
}

/// 日历标题栏右侧的「周 / 月」两段切换
class _CalendarFormatToggle extends StatelessWidget {
  final CalendarFormat format;
  final ValueChanged<CalendarFormat> onChanged;

  const _CalendarFormatToggle({required this.format, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final theme = Theme.of(context);
    final segments = [
      (format: CalendarFormat.week, label: context.l10n.calendarFormatWeek),
      (format: CalendarFormat.month, label: context.l10n.calendarFormatMonth),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: segments.map((s) {
          final selected = format == s.format;
          return Semantics(
            selected: selected,
            button: true,
            label: s.label,
            child: GlowPressable(
              onTap: () => onChanged(s.format),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 36),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: selected ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  s.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected ? c.coralText : c.inkSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ViewModeSegmentedBar extends StatelessWidget {
  final ViewMode mode;
  final ValueChanged<ViewMode> onChanged;

  const _ViewModeSegmentedBar({
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    final theme = Theme.of(context);
    final segments = [
      (
        mode: ViewMode.calendar,
        icon: Icons.calendar_month_rounded,
        label: context.l10n.overviewCalendarView,
      ),
      (
        mode: ViewMode.list,
        icon: Icons.view_agenda_outlined,
        label: context.l10n.overviewListView,
      ),
      (
        mode: ViewMode.herbarium,
        icon: Icons.eco_outlined,
        label: context.l10n.plantHerbarium,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.hairline),
      ),
      child: Row(
        children: segments.map((s) {
          final selected = mode == s.mode;
          return Expanded(
            child: Semantics(
              selected: selected,
              button: true,
              label: s.label,
              child: GlowPressable(
                onTap: () => onChanged(s.mode),
                child: AnimatedContainer(
                  constraints: const BoxConstraints(minHeight: 40),
                  duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selected ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      s.icon,
                      size: 16,
                      color: selected ? c.coralText : c.inkSecondary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        s.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: selected ? c.ink : c.inkSecondary,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _DaySummaryCard extends ConsumerWidget {
  final DailySummary summary;
  final FastingLogEntry? fastingEntry;
  final int index;

  const _DaySummaryCard({
    required this.summary,
    this.fastingEntry,
    required this.index,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final weightUnit = ref.watch(weightUnitProvider);
    
    final date = AppDateUtils.stringToDate(summary.date);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 日期行
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        AppDateUtils.formatDisplayDate(date),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppDateUtils.getWeekdayName(date),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    // 不再重复显示 summary.date（库里的 yyyy-MM-dd）：
                    // 同一行已经有「Today / Sunday」，右侧再放一个
                    // 2026-11-29 既重复、又是用户不该看到的存储格式
                    //（docs/audit-2026-11-29 M-2）。
                  ],
                ),
              ],
            ),
            
            const Divider(height: 24),
            
            // 五个模块一视同仁：每格 = 模块色点 + 名称 + 状态。
            // 未记录统一灰色「—」，不再用空心图标占位——空心月亮/水滴
            // 长得像「记录过但没达标」，与真正未达标（红叉）混淆。
            LayoutBuilder(
              builder: (context, constraints) {
                final tileWidth = (constraints.maxWidth - 8) / 2;
                final sleepAchieved = summary.isSleepAchieved;
                final waterAchieved = summary.isWaterAchieved;
                final okColor = context.glowColors.successText;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.weight,
                      icon: Icons.monitor_weight_outlined,
                      label: context.l10n.moduleWeight,
                      value: summary.weight != null
                          ? weightUnit.format(summary.weight!.weight)
                          : null,
                      valueColor: context.glowColors.weightText,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.sleep,
                      icon: Icons.bedtime_outlined,
                      label: context.l10n.chartsSleepEarly,
                      value: sleepAchieved == null
                          ? null
                          : sleepAchieved
                              ? context.l10n.commonAchieved
                              : context.l10n.commonNotAchieved,
                      valueColor: sleepAchieved == true
                          ? okColor
                          : GlowColors.danger,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.water,
                      icon: Icons.water_drop_outlined,
                      label: context.l10n.moduleWater,
                      value: waterAchieved == null
                          ? null
                          : waterAchieved
                              ? context.l10n.commonAchieved
                              : context.l10n.commonNotAchieved,
                      valueColor: waterAchieved == true
                          ? okColor
                          : GlowColors.danger,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.meal,
                      icon: Icons.restaurant_rounded,
                      label: context.l10n.moduleMeal,
                      value: summary.meals.isNotEmpty
                          ? AppNumberFormat.decimal0(summary.meals.length)
                          : null,
                      valueColor: context.glowColors.coralText,
                    ),
                    _MetricTile(
                      width: tileWidth,
                      color: GlowColors.exercise,
                      icon: Icons.fitness_center_rounded,
                      label: context.l10n.moduleExercise,
                      value: summary.exercises.isNotEmpty
                          ? AppNumberFormat.decimal0(summary.exercises.length)
                          : null,
                      valueColor: okColor,
                    ),
                  ],
                );
              },
            ),

            // 餐别细分 / 断食时长
            //
            // 下方缩略图只收录**有照片**的记录，纯文字补记在总览里
            // 完全不可见。这里补一份按餐别的计数，让文字记录也能被读到。
            //
            // 原来这里还有一条粉色「吃了 N 次零食」提示条，
            // 有了餐别计数后「零食 2」已经说明了同一件事，
            // 两条并排是重复信息，故移除。
            if (summary.meals.isNotEmpty || fastingEntry != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in _mealTypeCounts(summary.meals).entries)
                    _buildCountChip(
                      context,
                      icon: entry.key.icon,
                      label:
                          '${entry.key.label} ${AppNumberFormat.decimal0(entry.value)}',
                      accent: GlowColors.meal,
                    ),
                  if (fastingEntry != null)
                    _buildCountChip(
                      context,
                      icon: Icons.timelapse_rounded,
                      label:
                          '${context.l10n.fastingTitle} ${formatFastingDuration(context, Duration(minutes: fastingEntry!.durationMinutes))}',
                      accent: Theme.of(context).brightness == Brightness.dark
                          ? GlowColors.honey
                          : const Color(0xFF9A6B32),
                    ),
                ],
              ),
            ],

            // 图片缩略图
            if (summary.hasMeals || summary.hasExercises) ...[
              const SizedBox(height: 16),
              _buildImageThumbnails(context),
            ],
          ],
        ),
      ),
    ).animate()
        // 延迟必须封顶。
        //
        // 原来 delay = index * 50ms，而 index 是这一行在**全部历史**里的
        // 位置：用了一年（index 300）时，滚到下面的卡片要先空白 15 秒
        // 才开始淡入，看起来像「数据没加载出来」。列表是懒构建的，
        // 被滚到的行才 build，按 build 顺序做 0~6 行的轻微错峰即可。
        .fadeIn(
          duration: 240.ms,
          delay: Duration(milliseconds: 40 * (index.clamp(0, 6))),
        )
        .slideX(begin: 0.05, end: 0);
  }

  /// 当天各餐别的记录条数（按早餐→午餐→晚餐→零食→饮料的顺序）
  Map<MealType, int> _mealTypeCounts(List<MealRecord> meals) {
    final counts = <MealType, int>{};
    for (final m in meals) {
      counts[m.mealType] = (counts[m.mealType] ?? 0) + 1;
    }
    const order = [
      MealType.breakfast,
      MealType.lunch,
      MealType.dinner,
      MealType.snack,
      MealType.beverage,
    ];
    return {
      for (final t in order)
        if (counts.containsKey(t)) t: counts[t]!,
    };
  }

  Widget _buildCountChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color accent,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageThumbnails(BuildContext context) {
    final allImages = _collectDayImages(context, summary);

    if (allImages.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: allImages.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final imageData = allImages[index];
          return _ImageThumbnail(
            imagePath: imageData.path,
            label: imageData.type,
            heroTag: imageData.heroTag,
            isSnack: imageData.isSnack,
            allImages: allImages,
            index: index,
          );
        },
      ),
    );
  }
}

List<_ImageData> _collectDayImages(
  BuildContext context,
  DailySummary summary, {
  String tagPrefix = 'overview',
}) {
  final allImages = <_ImageData>[];

  // 只收集真正有照片的记录。
  for (int i = 0; i < summary.meals.length; i++) {
    final path = summary.meals[i].imagePath;
    if (path.isEmpty) continue;
    allImages.add(_ImageData(
      path: path,
      type: summary.meals[i].mealLabel,
      heroTag: '${tagPrefix}_meal_${summary.date}_$i',
      isSnack: summary.meals[i].mealType == MealType.snack,
    ));
  }

  for (int i = 0; i < summary.exercises.length; i++) {
    final path = summary.exercises[i].imagePath;
    if (path.isEmpty) continue;
    allImages.add(_ImageData(
      path: path,
      type: context.l10n.moduleExercise,
      heroTag: '${tagPrefix}_exercise_${summary.date}_$i',
      isSnack: false,
    ));
  }

  return allImages;
}

class _ImageData {
  final String path;
  final String type;
  final String heroTag;
  final bool isSnack;

  _ImageData({
    required this.path,
    required this.type,
    required this.heroTag,
    required this.isSnack,
  });
}

class _ImageThumbnail extends StatelessWidget {
  final String imagePath;
  final String label;
  final String heroTag;
  final bool isSnack;
  final List<_ImageData> allImages;
  final int index;

  const _ImageThumbnail({
    required this.imagePath,
    required this.label,
    required this.heroTag,
    required this.isSnack,
    required this.allImages,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final c = context.glowColors;

    // 尝试同步获取路径
    final syncPath = FileService.instance.getFullPathSync(imagePath);

    return GlowPressable(
      onTap: () => _viewPhoto(context),
      child: Column(
        children: [
          Hero(
            tag: heroTag,
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: colorScheme.surfaceContainerHighest,
                border: isSnack
                    ? Border.all(
                        color: GlowColors.coral.withValues(alpha: 0.55),
                        width: 2,
                      )
                    : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: syncPath != null
                  ? Image.file(
                      File(syncPath),
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                      cacheHeight: 120,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.broken_image_outlined,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    )
                  : FutureBuilder<String>(
                      future: FileService.instance.getFullPath(imagePath),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          );
                        }
                        return Image.file(
                          File(snapshot.data!),
                          fit: BoxFit.cover,
                          cacheWidth: 120,
                          cacheHeight: 120,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.broken_image_outlined,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10,
              color: isSnack ? c.coralText : colorScheme.onSurfaceVariant,
              fontWeight: isSnack ? FontWeight.w500 : null,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _viewPhoto(BuildContext context) {
    Navigator.pushNamed(
      context,
      AppRouter.photoViewer,
      arguments: {
        'imagePath': imagePath,
        'heroTag': heroTag,
        'imagePaths': allImages.map((e) => e.path).toList(),
        'heroTags': allImages.map((e) => e.heroTag).toList(),
        'initialIndex': index,
      },
    );
  }
}

/// 列表视图里的单个模块指标格：色点 + 模块名 + 值 / 状态
class _MetricTile extends StatelessWidget {
  final double width;
  final Color color;
  final IconData icon;
  final String label;
  /// null 表示未记录，显示灰色「—」
  final String? value;
  final Color valueColor;

  const _MetricTile({
    required this.width,
    required this.color,
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.glowColors;
    final hasValue = value != null;
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.sunken,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    hasValue ? value! : '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: hasValue ? FontWeight.w600 : FontWeight.w500,
                      color: hasValue ? valueColor : c.inkTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 圆环记录指示器绘制器
class _RecordRingPainter extends CustomPainter {
  final DailySummary? summary;
  final bool hasFasting;
  final Color ringColor;

  _RecordRingPainter({
    this.summary,
    this.hasFasting = false,
    required this.ringColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;
    const strokeWidth = 2.2;
    const gapAngle = 0.16; // 弧段之间的间隙（弧度）

    final s = summary;
    // 每记了一类画一段弧：体重（棕）、睡眠（深棕褐）、饮水（橄榄）、
    // 餐（珊瑚）、运动（绿）、断食（蜂蜜）。一眼能分辨「只记了体重」
    // 和「五类记全」，而不再是有记录就画同一整环。
    final recordTypes = <({bool hasRecord, Color color})>[
      (hasRecord: s?.hasWeight ?? false, color: GlowColors.weight),
      (hasRecord: s?.hasSleep ?? false, color: GlowColors.sleep),
      (hasRecord: s?.hasWater ?? false, color: GlowColors.water),
      (hasRecord: s?.hasMeals ?? false, color: GlowColors.meal),
      (hasRecord: s?.hasExercises ?? false, color: GlowColors.exercise),
      (hasRecord: hasFasting, color: GlowColors.honey),
    ];

    final activeRecords = recordTypes.where((r) => r.hasRecord).toList();
    if (activeRecords.isEmpty) return;

    if (activeRecords.length == 1) {
      // 只记录了一类：画整环，并用该类自己的颜色
      final paint = Paint()
        ..color = activeRecords.first.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final totalGap = gapAngle * activeRecords.length;
    final availableAngle = 2 * math.pi - totalGap;
    final sweepAngle = availableAngle / activeRecords.length;

    var startAngle = -math.pi / 2; // 从12点方向开始
    for (final record in activeRecords) {
      final paint = Paint()
        ..color = record.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );

      startAngle += sweepAngle + gapAngle;
    }
  }
  
  @override
  bool shouldRepaint(covariant _RecordRingPainter oldDelegate) {
    return oldDelegate.summary != summary ||
        oldDelegate.hasFasting != hasFasting ||
        oldDelegate.ringColor != ringColor;
  }
}
