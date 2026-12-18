import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:intl/intl.dart' hide TextDirection;

/// 用户在分享页选中的日期范围。
///
/// 卡片页眉要跟着「用户选的范围」走，而不是只按实际记录条数猜：
/// 选了「最近 7 天」但 7 天里只记了 1 天时，记录条数只有 1，
/// 若按条数判断会显示成「今日打卡」—— 与选中的范围自相矛盾。
enum ShareCardRange { today, last7Days, last30Days, custom }

/// 分享卡片
///
/// 视觉语言与 App 内保持一致：
/// - 画布：暖奶油 → 米色的极浅渐变（不是冷调蓝粉渐变）
/// - 主色：珊瑚；模块色沿用体重/饮食/运动/睡眠/饮水五色
/// - 字体：标题与数字 Inter Tight，正文与标签 DM Sans
///
/// 旧版用的是 iOS 系统色（#007AFF / #34C759 / #5856D6 / #FF2D55）
/// 加蓝粉渐变底，和 App 内已经是两套设计，分享出去像另一个产品。
class ShareCard extends StatelessWidget {
  final List<DailySummary> summaries;
  final String? customTitle;
  final String? username;
  final bool hideWeight;
  final bool hideNotes;
  final WeightUnit weightUnit;

  /// 分享页当前选中的范围；为 null 时（如其它调用方）按数据跨度推断。
  final ShareCardRange? range;

  const ShareCard({
    super.key,
    required this.summaries,
    this.customTitle,
    this.username,
    this.hideWeight = false,
    this.hideNotes = false,
    this.weightUnit = WeightUnit.kg,
    this.range,
  });

  static const double cardWidth = 360;

  /// 画布。用极浅的暖渐变而不是纯色，导出成 PNG 后不至于一片死白。
  static const Color _canvasTop = GlowColors.canvas; // #FFFBF6
  static const Color _canvasBottom = Color(0xFFFDF3E9);

  static const Color _surface = GlowColors.surface;
  static const Color _hairline = GlowColors.hairline;

  // ---- 文字样式 ----

  /// 品牌小标：只出现在页眉，letterSpacing 拉开当作印章用
  static const TextStyle _eyebrow = TextStyle(
    fontFamily: GlowFonts.display,
    fontSize: 10,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.8,
    height: 1.0,
    color: GlowColors.coral,
  );

  static const TextStyle _title = TextStyle(
    fontFamily: GlowFonts.display,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.16,
    letterSpacing: -0.6,
    color: GlowColors.ink,
  );

  static const TextStyle _subtitle = TextStyle(
    fontFamily: GlowFonts.body,
    fontSize: 13,
    height: 1.3,
    color: GlowColors.inkSecondary,
  );

  static const TextStyle _label = TextStyle(
    fontFamily: GlowFonts.body,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0.2,
    color: GlowColors.inkTertiary,
  );

  /// 分享卡里的用户文字（如饮食补记的内容）。
  /// 比 _label 大一档、颜色深一档：它是要给人读的正文，不是注释。
  static const TextStyle _noteText = TextStyle(
    fontFamily: GlowFonts.body,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: GlowColors.inkSecondary,
  );

  /// 主数字：等宽数字，导出时不会因字形宽度不同而跳动
  static const TextStyle _metric = TextStyle(
    fontFamily: GlowFonts.display,
    fontSize: 40,
    fontWeight: FontWeight.w600,
    height: 1.0,
    letterSpacing: -1.4,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle _sectionTitle = TextStyle(
    fontFamily: GlowFonts.display,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.2,
    color: GlowColors.ink,
  );

  @override
  Widget build(BuildContext context) {
    final isSingleDay = summaries.length == 1;
    final mq = MediaQuery.of(context);

    return MediaQuery(
      data: mq.copyWith(
        textScaler: mq.textScaler.clamp(maxScaleFactor: 1.25),
      ),
      child: Container(
      width: cardWidth,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_canvasTop, _canvasBottom],
        ),
        borderRadius: BorderRadius.circular(GlowRadius.xl),
        // 导出时 RepaintBoundary 会把边界外的阴影裁掉，
        // 所以卡片的轮廓靠一条 hairline 界定，而不是投影。
        border: Border.all(color: _hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(
            context,
            isSingleDay,
            doneCount: isSingleDay ? _doneCount(summaries.first) : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
            child: isSingleDay
                ? _buildSingleDay(context, summaries.first)
                : _buildMultiDay(context),
          ),
          const SizedBox(height: 18),
          _buildFooter(),
        ],
      ),
      ),
    );
  }

  // ==================== 页眉 ====================

  /// 单日卡的完成度：五项里记了几项（睡眠/饮水记过即算，不看是否达标）。
  /// 隐藏体重时不把体重算进分母，避免分子分母都看不出对应关系。
  (int, int) _doneCount(DailySummary s) {
    var done = 0;
    var total = 0;
    if (!hideWeight) {
      total++;
      if (s.hasWeight) done++;
    }
    total += 4;
    if (s.isSleepAchieved != null) done++;
    if (s.isWaterAchieved != null) done++;
    if (s.hasMeals) done++;
    if (s.hasExercises) done++;
    return (done, total);
  }

  Widget _buildHeader(
    BuildContext context,
    bool isSingleDay, {
    (int, int)? doneCount,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text('GLOW', style: _eyebrow),
              const Spacer(),
              if (doneCount != null)
                Text(
                  context.l10n.shareCardDoneCount(doneCount.$1, doneCount.$2),
                  style: const TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                    color: GlowColors.inkSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(_headerTitle(context, isSingleDay), style: _title),
          const SizedBox(height: 5),
          Text(_headerSubtitle(context, isSingleDay), style: _subtitle),
        ],
      ),
    );
  }

  String _headerTitle(BuildContext context, bool isSingleDay) {
    if (customTitle != null) return customTitle!;
    final l10n = context.l10n;
    switch (range) {
      case ShareCardRange.today:
        return l10n.shareCardToday;
      case ShareCardRange.last7Days:
        return l10n.shareCardWeekly;
      case ShareCardRange.last30Days:
        return l10n.shareCardMonthly;
      case ShareCardRange.custom:
      case null:
        break;
    }
    if (isSingleDay) {
      final date = DateTime.parse(summaries.first.date);
      return _isToday(date) ? l10n.shareCardToday : l10n.shareCardHealthRecord;
    }
    final spanDays = _spanDays;
    if (spanDays <= 7) return l10n.shareCardWeekly;
    if (spanDays <= 31) return l10n.shareCardMonthly;
    return l10n.shareCardHealthRecord;
  }

  String _headerSubtitle(BuildContext context, bool isSingleDay) {
    if (customTitle != null) return '';
    final locale = appLocaleToIntlLocale(AppLocales.current);
    // 「今天」与「自定义」的单日：直接写当天完整日期（星期几一眼可读）。
    // 多日预设（最近 7/30 天）即使只记了 1 天，也走下面的
    // 「日期 · 记录 N 天」写法 —— 标题已是周报/月报，副标题不能退回单日。
    final singleDayDateLayout = isSingleDay &&
        (range == null ||
            range == ShareCardRange.today ||
            range == ShareCardRange.custom);
    if (singleDayDateLayout) {
      final date = DateTime.parse(summaries.first.date);
      // 必须是已注册的 intl 骨架（此处 yMMMMEEEEd）。
      // 之前写的是 'yMMMdEEEE'，它不在任何语言的 pattern 表里，
      // intl 会把它当字面模板逐字段拼接，输出「2026Nov23Monday」
      // 这种没有分隔符的串 —— 而这是分享图上最显眼的一行字。
      final fmt = DateFormat.yMMMMEEEEd(locale)..useNativeDigits = false;
      return fmt.format(date);
    }
    final dates = summaries.map((s) => s.date).toList()..sort();
    final start = DateTime.parse(dates.first);
    final end = DateTime.parse(dates.last);
    final fmt = DateFormat.MMMd(locale)..useNativeDigits = false;
    final String rangeText;
    if (start == end) {
      // 多日预设里只有一天有记录：只写这一天，不写「12月17日 – 12月17日」
      final ymd = DateFormat.yMMMd(locale)..useNativeDigits = false;
      final sameYear = start.year == DateTime.now().year;
      rangeText = sameYear ? fmt.format(start) : ymd.format(start);
    } else if (start.year == end.year) {
      rangeText = '${fmt.format(start)} – ${fmt.format(end)}';
    } else {
      final ymd = DateFormat.yMMMd(locale)..useNativeDigits = false;
      rangeText = '${ymd.format(start)} – ${ymd.format(end)}';
    }
    // 只写日期范围时看不出「记录了多少天」，一并给出
    return context.l10n.shareCardRecordedDays(rangeText, summaries.length);
  }

  int get _spanDays {
    final dates = summaries.map((s) => s.date).toList()..sort();
    return DateTime.parse(dates.last).difference(DateTime.parse(dates.first)).inDays + 1;
  }

  // ==================== 单日 ====================

  Widget _buildSingleDay(BuildContext context, DailySummary summary) {
    final hasSnack = summary.meals.any((m) => m.mealType == MealType.snack);
    final fastingConfig = PreferencesService.instance.getFastingConfig();
    final fastingCompleted = fastingConfig.enabled &&
        fastingConfig.history.any((e) => e.date == summary.date && e.reached);

    return Column(
      children: [
        if (!hideWeight && summary.hasWeight) ...[
          _buildHeroStat(
            label: context.l10n.moduleWeight,
            value: weightUnit.formatValue(summary.weight!.weight),
            unit: weightUnit.localizedSymbol,
            icon: Icons.monitor_weight_outlined,
            color: GlowColors.weight,
            background: GlowColors.weightSoft,
          ),
          const SizedBox(height: 12),
        ],
        _buildHabitPanel(context, summary),
        if (fastingCompleted) ...[
          const SizedBox(height: 10),
          _buildFastingBadge(
            context,
            ratioLabel: fastingConfig.ratioLabel,
          ),
        ],
        if (summary.hasMeals) ...[
          const SizedBox(height: 20),
          _buildPhotoSection(
            context: context,
            title: context.l10n.moduleMeal,
            icon: Icons.restaurant_outlined,
            color: GlowColors.meal,
            photos: [
              for (final meal in summary.meals)
                if (meal.imagePath.isNotEmpty)
                  _Photo(meal.imagePath, meal.mealLabel),
            ],
            extraCount: summary.meals.where((m) => m.imagePath.isEmpty).length,
            notes: hideNotes
                ? const []
                : [
                    for (final meal in summary.meals)
                      if (meal.imagePath.isEmpty &&
                          (meal.note ?? '').trim().isNotEmpty)
                        meal.note!.trim(),
                  ],
          ),
        ],
        if (summary.hasExercises) ...[
          const SizedBox(height: 20),
          _buildPhotoSection(
            context: context,
            title: context.l10n.moduleExercise,
            icon: Icons.fitness_center_outlined,
            color: GlowColors.exercise,
            photos: [
              for (final e in summary.exercises)
                if (e.imagePath.isNotEmpty)
                  _Photo(e.imagePath, context.l10n.moduleExercise),
            ],
            extraCount:
                summary.exercises.where((e) => e.imagePath.isEmpty).length,
            notes: hideNotes
                ? const []
                : [
                    for (final e in summary.exercises)
                      if (e.imagePath.isEmpty &&
                          (e.note ?? '').trim().isNotEmpty)
                        e.note!.trim(),
                  ],
            photoAspect: 16 / 9,
          ),
        ],
        if (hasSnack) ...[
          const SizedBox(height: 14),
          _buildSnackNote(context, summary),
        ],
      ],
    );
  }

  /// 主指标卡：用模块浅色底，让它在一堆白卡里成为视觉锚点
  Widget _buildHeroStat({
    required String label,
    required String value,
    required String unit,
    required IconData icon,
    required Color color,
    required Color background,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: _surface,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 13),
          // 标签在上、数值在下，整块作为一个单元垂直居中。
          // 之前标签和数值分处两列时会和左侧图标错位。
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: _label),
                const SizedBox(height: 2),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            value,
                            style: _metric.copyWith(color: color),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        unit,
                        style: const TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: GlowColors.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 四项打卡状态：一张白卡里分四列，中间用 hairline 分隔。
  /// 旧版是四张各自带投影的小卡，视觉上碎，而且百分比被塞进
  /// 32px 圆里只能排到 10px 字。
  Widget _buildHabitPanel(BuildContext context, DailySummary summary) {
    final items = <_HabitCell>[
      _HabitCell(
        label: context.l10n.chartsSleepEarly,
        icon: Icons.bedtime_outlined,
        color: GlowColors.sleep,
        value: _statusText(context, summary.isSleepAchieved),
        valueColor: _statusColor(summary.isSleepAchieved),
      ),
      _HabitCell(
        label: context.l10n.moduleWater,
        icon: Icons.water_drop_outlined,
        color: GlowColors.water,
        value: _statusText(context, summary.isWaterAchieved),
        valueColor: _statusColor(summary.isWaterAchieved),
      ),
      _HabitCell(
        label: context.l10n.moduleMeal,
        icon: Icons.restaurant_outlined,
        color: GlowColors.meal,
        value: summary.hasMeals
            ? context.l10n.commonUnitMeals(summary.meals.length)
            : context.l10n.shareCardStatusNotRecorded,
        valueColor: summary.hasMeals ? GlowColors.ink : GlowColors.inkTertiary,
      ),
      _HabitCell(
        label: context.l10n.moduleExercise,
        icon: Icons.fitness_center_outlined,
        color: GlowColors.exercise,
        value: summary.hasExercises
            ? context.l10n.commonUnitTimes(summary.exercises.length)
            : context.l10n.shareCardStatusNotRecorded,
        valueColor: summary.hasExercises ? GlowColors.ink : GlowColors.inkTertiary,
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
        border: Border.all(color: _hairline),
      ),
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) Container(width: 1, height: 36, color: _hairline),
            // 每列左右各留 2pt：分隔线是 1pt 实线，
            // 文字贴到边上会和线粘连在一起，看起来像连成了一串。
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _buildHabitCell(items[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHabitCell(_HabitCell item) {
    return Column(
      // stretch 而不是默认的 center：居中对齐下每个子项按自身固有宽度排版，
      // FittedBox 拿到的约束会是「无限宽」，缩放比恒为 1（等于没缩放）。
      // stretch 把列宽强制传给子项，FittedBox 才有上界可依。
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: item.color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(item.icon, size: 17, color: item.color),
          ),
        ),
        const SizedBox(height: 6),
        // 先类别、后状态：图标本身有歧义（水滴/餐盘只靠猜），
        // 标签在状态上面时一眼就是「早睡 · 已达成」，不用回头看图标。
        // 四列等宽、定宽卡片（360pt），每列实际只有 ~75pt 可用。
        // 德语「Früher Schlaf」、俄语「Ранний сон」都比英文长，
        // 用 FittedBox 保一行并等比缩小，而不是换行 —— 换行会把四列高度拉不齐。
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.label,
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: _label,
            ),
          ),
        ),
        const SizedBox(height: 3),
        // 「Not recorded」在 12pt 下实测 78.5pt —— 撑爆，
        // 德语「Nicht erfasst」、俄语「Нет записи」更长，同样靠 FittedBox 兜底。
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.value,
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontFamily: GlowFonts.body,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: item.valueColor,
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _statusText(BuildContext context, bool? achieved) {
    final l10n = context.l10n;
    if (achieved == null) return l10n.shareCardStatusNotRecorded;
    return achieved
        ? l10n.shareCardStatusAchieved
        : l10n.shareCardStatusNotAchieved;
  }

  Color _statusColor(bool? achieved) {
    if (achieved == null) return GlowColors.inkTertiary;
    return achieved ? GlowColors.successText : GlowColors.inkSecondary;
  }

  Widget _buildFastingBadge(
    BuildContext context, {
    required String ratioLabel,
    String? trailingCount,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: GlowColors.honey.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(GlowRadius.md),
        border: Border.all(
          color: GlowColors.honey.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.hourglass_bottom_rounded,
            size: 16,
            color: GlowColors.honey,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.fastingShareCompleted(ratioLabel),
              style: const TextStyle(
                fontFamily: GlowFonts.body,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: GlowColors.ink,
              ),
            ),
          ),
          if (trailingCount != null) ...[
            const SizedBox(width: 8),
            Text(
              trailingCount,
              style: const TextStyle(
                fontFamily: GlowFonts.display,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: GlowColors.inkSecondary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ==================== 多日 ====================

  Widget _buildMultiDay(BuildContext context) {
    final total = summaries.length;
    final weights = summaries.where((s) => s.hasWeight).toList();
    final avgWeight = weights.isEmpty
        ? null
        : weights.map((s) => s.weight!.weight).reduce((a, b) => a + b) /
            weights.length;
    final fastingConfig = PreferencesService.instance.getFastingConfig();
    final dateSet = {for (final s in summaries) s.date};
    final fastingDays = fastingConfig.enabled
        ? fastingConfig.history
            .where((e) => e.reached && dateSet.contains(e.date))
            .map((e) => e.date)
            .toSet()
            .length
        : 0;

    final rows = <_ProgressRow>[
      if (!hideWeight)
        _ProgressRow(context.l10n.moduleWeight, Icons.monitor_weight_outlined,
            GlowColors.weight, summaries.where((s) => s.hasWeight).length),
      _ProgressRow(context.l10n.chartsSleepEarly, Icons.bedtime_outlined,
          GlowColors.sleep, summaries.where((s) => s.isSleepAchieved == true).length),
      _ProgressRow(context.l10n.moduleWater, Icons.water_drop_outlined,
          GlowColors.water, summaries.where((s) => s.isWaterAchieved == true).length),
      _ProgressRow(context.l10n.moduleMeal, Icons.restaurant_outlined,
          GlowColors.meal, summaries.where((s) => s.hasMeals).length),
      _ProgressRow(context.l10n.moduleExercise, Icons.fitness_center_outlined,
          GlowColors.exercise, summaries.where((s) => s.hasExercises).length),
    ];

    return Column(
      children: [
        if (!hideWeight && avgWeight != null) ...[
          _buildHeroStat(
            label: context.l10n.shareCardAvgWeight,
            value: weightUnit.formatValue(avgWeight),
            unit: weightUnit.localizedSymbol,
            icon: Icons.monitor_weight_outlined,
            color: GlowColors.weight,
            background: GlowColors.weightSoft,
          ),
          const SizedBox(height: 12),
        ],
        _buildProgressCard(rows, total),
        if (fastingDays > 0) ...[
          const SizedBox(height: 10),
          _buildFastingBadge(
            context,
            ratioLabel: fastingConfig.ratioLabel,
            trailingCount: ltrNumber('$fastingDays / $total'),
          ),
        ],
      ],
    );
  }

  /// 五个模块的完成情况：横向进度条比「百分比塞进小圆圈」好读，
  /// 也顺手修掉了旧版 3+2 排布右侧留下的空位。
  Widget _buildProgressCard(List<_ProgressRow> rows, int total) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: _hairline),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _buildProgressRow(rows[i], total),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProgressRow(_ProgressRow row, int total) {
    final fraction = total == 0 ? 0.0 : row.done / total;

    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: row.color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(row.icon, size: 15, color: row.color),
        ),
        const SizedBox(width: 10),
        // 标签列给足宽度并允许换行：德语 "Gewicht"、"Früh schlafen"
        // 比中文长得多，原来的 30px 固定宽度会把词逐字折行
        // （Gewi / cht），在分享图上非常显眼。
        SizedBox(
          width: 74,
          child: Text(
            row.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: GlowFonts.body,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.15,
              color: GlowColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 5,
            decoration: BoxDecoration(
              color: GlowColors.sunken,
              borderRadius: BorderRadius.circular(3),
            ),
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: fraction,
              child: Container(
                decoration: BoxDecoration(
                  color: row.color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 34,
          child: Text(
            // '3/5' 在 RTL 下会被 bidi 排成 '5/3'，与左边的进度条方向不符
            ltrNumber('${row.done}/$total'),
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontFamily: GlowFonts.display,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: GlowColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  // ==================== 照片 ====================

  Widget _buildPhotoSection({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color color,
    required List<_Photo> photos,
    required int extraCount,
    List<String> notes = const [],
    double photoAspect = 4 / 3,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 9),
            Text(title, style: _sectionTitle),
            const Spacer(),
            if (extraCount > 0)
              Text(context.l10n.shareCardTextRecords(extraCount),
                  style: _label),
          ],
        ),
        const SizedBox(height: 10),
        if (photos.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(GlowRadius.md),
              border: Border.all(color: _hairline),
            ),
            // 只有文字记录时，把用户写的内容显示出来。
            //
            // 原来这里只放一句「Text-only entry」，用户写的话完全没出现 ——
            // 分享卡是他要发给朋友的东西，内容却是空的。
            // 最多列 3 条，每条一行，超出部分用「+N」收尾。
            child: notes.isEmpty
                ? Text(
                    context.l10n.shareCardTextOnly,
                    textAlign: TextAlign.center,
                    style: _label,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final note in notes.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('• ', style: _label),
                              Expanded(
                                child: Text(
                                  note,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _noteText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (notes.length > 3)
                        Text('+${notes.length - 3}', style: _label),
                    ],
                  ),
          )
        else
          _buildPhotoLayout(photos, photoAspect),
      ],
    );
  }

  Widget _buildPhotoLayout(List<_Photo> photos, double singleAspect) {
    final shown = photos.take(4).toList();
    final count = shown.length;

    if (count == 1) {
      return AspectRatio(
        aspectRatio: singleAspect,
        child: _buildPhoto(shown[0]),
      );
    }

    if (count == 2) {
      return Row(
        children: [
          Expanded(child: AspectRatio(aspectRatio: 1, child: _buildPhoto(shown[0]))),
          const SizedBox(width: 8),
          Expanded(child: AspectRatio(aspectRatio: 1, child: _buildPhoto(shown[1]))),
        ],
      );
    }

    // 3–4 张：两列网格
    const spacing = 8.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final item = (constraints.maxWidth - spacing) / 2;
        return Column(
          children: [
            for (int row = 0; row < 2; row++) ...[
              if (row > 0) const SizedBox(height: spacing),
              Row(
                children: [
                  for (int col = 0; col < 2; col++) ...[
                    if (col > 0) const SizedBox(width: spacing),
                    SizedBox(
                      width: item,
                      height: item,
                      child: row * 2 + col < count
                          ? _buildPhoto(shown[row * 2 + col])
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildPhoto(_Photo photo) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(GlowRadius.md),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildImage(photo.path),
          // 只在底部铺一层很薄的遮罩，让白色标签有底气，
          // 而不是把整张照片压暗
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 46,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0),
                    Colors.black.withValues(alpha: 0.28),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                photo.label,
                style: const TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: GlowColors.ink,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImage(String imagePath) {
    if (kIsWeb || imagePath.isEmpty) {
      return _buildImagePlaceholder(Icons.image_outlined);
    }
    final fullPath = FileService.instance.getFullPathSync(imagePath);
    if (fullPath == null) {
      return _buildImagePlaceholder(Icons.image_outlined);
    }
    final file = File(fullPath);

    // 不再用 Transform.scale 放大：那会把食物照的边缘裁掉，
    // 一份菜只剩中间一坨。cover 铺满、保持原比例就够了。
    return Image.file(
      file,
      fit: BoxFit.cover,
      alignment: Alignment.center,
      errorBuilder: (_, __, ___) =>
          _buildImagePlaceholder(Icons.broken_image_outlined),
    );
  }

  Widget _buildImagePlaceholder(IconData icon) {
    return Container(
      color: GlowColors.sunken,
      child: Center(
        child: Icon(icon, size: 26, color: GlowColors.inkTertiary),
      ),
    );
  }

  Widget _buildSnackNote(BuildContext context, DailySummary summary) {
    final snackCount = summary.meals.where((m) => m.mealType == MealType.snack).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: GlowColors.honey.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(GlowRadius.sm),
        border: Border.all(color: GlowColors.honey.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cookie_outlined, size: 15, color: GlowColors.honey),
          const SizedBox(width: 7),
          Text(
            context.l10n.shareCardSnackNote(snackCount),
            style: const TextStyle(
              fontFamily: GlowFonts.body,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: GlowColors.inkOnWarm,
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 页脚 ====================

  Widget _buildFooter() {
    final displayName = username ?? PreferencesService.instance.getUsername();

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: GlowFonts.body,
                fontSize: 13,
                color: GlowColors.inkSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'Glow',
            style: TextStyle(
              fontFamily: GlowFonts.display,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: GlowColors.coral,
            ),
          ),
        ],
      ),
    );
  }

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }
}

/// 打卡格子里的一列
class _HabitCell {
  final String label;
  final IconData icon;
  final Color color;
  final String value;
  final Color valueColor;

  const _HabitCell({
    required this.label,
    required this.icon,
    required this.color,
    required this.value,
    required this.valueColor,
  });
}

/// 多日报告里的一行完成情况
class _ProgressRow {
  final String label;
  final IconData icon;
  final Color color;
  final int done;

  const _ProgressRow(this.label, this.icon, this.color, this.done);
}

/// 照片 + 左下角标签
class _Photo {
  final String path;
  final String label;

  const _Photo(this.path, this.label);
}
