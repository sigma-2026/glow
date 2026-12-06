import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/data/models/weight_record.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';

/// 体重页
///
/// 用户来这里只想知道一个问题：我在变轻还是变重。
/// 所以趋势图是主角，日历不该占掉上半屏 ——
/// 上半屏恰恰是单手最难够到的地方。
class WeightPage extends ConsumerStatefulWidget {
  const WeightPage({super.key});

  @override
  ConsumerState<WeightPage> createState() => _WeightPageState();
}

enum _Range {
  week(7),
  month(30),
  all(0);

  final int days;
  const _Range(this.days);

  String get label {
    switch (this) {
      case _Range.week:
        return AppLocales.current.weightRange7;
      case _Range.month:
        return AppLocales.current.weightRange30;
      case _Range.all:
        return AppLocales.current.weightRangeAll;
    }
  }
}

class _WeightPageState extends ConsumerState<WeightPage> {
  _Range _range = _Range.month;

  @override
  Widget build(BuildContext context) {
    final gc = context.glowColors;
    final gt = context.glowText;
    final async = ref.watch(weightNotifierProvider);

    return Scaffold(
      // 跟随主题：深色下是暖调深色，不是纯白
      backgroundColor: gc.canvas,
      body: SafeArea(
        bottom: false,
        child: async.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation(GlowColors.coral),
            ),
          ),
          error: (_, __) =>
              Center(child: Text(context.l10n.commonLoadFailed)),
          data: (records) => _buildBody(records),
        ),
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  List<WeightRecord> _filtered(List<WeightRecord> records) {
    // records 从仓库出来是最新在前
    if (_range == _Range.all) return records.reversed.toList();
    final cutoff = DateTime.now().subtract(Duration(days: _range.days - 1));
    return records
        .where((r) => AppDateUtils.stringToDate(r.date).isAfter(cutoff) ||
            AppDateUtils.dateToString(cutoff) == r.date)
        .toList()
        .reversed
        .toList();
  }

  Widget _buildBody(List<WeightRecord> all) {
    final list = _filtered(all);
    final latest = all.isNotEmpty ? all.first : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      physics: const BouncingScrollPhysics(),
      children: [
        _buildNav(),
        const SizedBox(height: 16),
        _buildHero(latest, list),
        const SizedBox(height: 12),
        _buildChartCard(list),
        const SizedBox(height: 12),
        // 少于 3 条时平均/最高/最低基本是同一个数，纯属凑数
        if (list.length >= 3) _buildStats(list),
        const SizedBox(height: 20),
        _buildHistory(all),
      ],
    );
  }

  Widget _buildNav() {
    final gc = context.glowColors;
    final gt = context.glowText;
    // 只放标题。返回按钮移到底部操作条 ——
    // 左上角单手够不到，和「操作都在拇指区」的原则冲突。
    return Padding(
      padding: EdgeInsets.only(bottom: 2),
      child: Text(
        context.l10n.weightTitle,
        style: TextStyle(
          fontFamily: GlowFonts.display,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: gc.ink,
        ),
      ),
    );
  }

  Widget _buildHero(WeightRecord? latest, List<WeightRecord> list) {
    final gc = context.glowColors;
    final gt = context.glowText;
    final change = list.length >= 2
        ? list.last.weight - list.first.weight
        : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: gc.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.weightCurrent, style: gt.label),
          const SizedBox(height: 4),
          // 数值 + kg 整体 LTR：阿语下 bidi 会把「60.1 kg」重排成
          // 「kg 60.1」，读数顺序与 LTR 用户不一致。
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                latest == null
                    ? '--'
                    : AppNumberFormat.decimal1(latest.weight),
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 46,
                  fontWeight: FontWeight.w600,
                  color: gc.ink,
                  height: 1.02,
                  letterSpacing: -1.2,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 6, bottom: 7),
                child: Text('kg', style: gt.secondary),
              ),
            ],
            ),
          ),
          if (change != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: change <= 0
                    ? gc.successSoft
                    : gc.mealSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                // 「30天 -0.7 kg」容易被读成「30 天里一共掉了 0.7」，
                // 实际是「本区间首末两条之差」。写清楚比较对象：
                // 括号里点明是「较区间首条」。
                context.l10n.weightCompareHint(_range.label,
                    '${change <= 0 ? '' : '+'}${AppNumberFormat.decimal1(change)}'),
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: change <= 0
                      ? GlowColors.successDeep
                      : GlowColors.coralDeep,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChartCard(List<WeightRecord> list) {
    final gc = context.glowColors;
    final gt = context.glowText;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: gc.surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                  _range.days == 0
                      ? context.l10n.weightChartAll
                      : context.l10n.weightChartRecent(_range.days),
                  style: gt.sectionTitle),
              const Spacer(),
              _buildRangeChips(),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 140,
            child: list.length < 2
                ? Center(
                    child:
                        Text(context.l10n.weightNoTrendHint, style: gt.caption),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 纵轴刻度：只有线没有刻度，用户读不出具体数值。
                      SizedBox(
                        width: 32,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              AppNumberFormat.decimal1(list
                                  .map((r) => r.weight)
                                  .reduce((a, b) => a > b ? a : b)),
                              style: gt.label,
                            ),
                            Text(
                              AppNumberFormat.decimal1(list
                                  .map((r) => r.weight)
                                  .reduce((a, b) => a < b ? a : b)),
                              style: gt.label,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _WeightChartPainter(
                            weights: list.map((r) => r.weight).toList(),
                            gridColor: gc.sunken,
                            dotFill: gc.surface,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          if (list.length >= 2) ...[
            const SizedBox(height: 8),
            // 左右留出与折线绘图区相同的边距：
            // 折线的首末点内缩了 6px，而标签用 spaceBetween 贴到卡片边缘，
            // 右端的「Nov 23」会被卡片裁成「Nov 2」。这里统一内缩 6px，
            // 让首末标签的视觉中心落在端点上，也保证不被裁切。
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_shortDate(list.first.date), style: gt.label),
                Text(_shortDate(list[list.length ~/ 2].date),
                    style: gt.label),
                // 右端必须写**真实日期**：折线的终点是最新一条记录，
                // 不一定是今天。会员上一次称重是 4 天前时，
                // 标「Today」会让人以为今天有一条读数。
                // 只有确实是最新日期才用「今天」这个更亲切的词。
                Text(
                    list.last.date == AppDateUtils.today
                        ? context.l10n.commonToday
                        : _shortDate(list.last.date),
                    style: const TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: GlowColors.coral,
                    )),
              ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRangeChips() {
    final gc = context.glowColors;
    final gt = context.glowText;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: gc.sunken,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in _Range.values)
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _range = r);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _range == r ? gc.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.label,
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 11,
                    fontWeight:
                        _range == r ? FontWeight.w600 : FontWeight.w500,
                    color: _range == r
                        ? gc.ink
                        : gc.inkOnWarm,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStats(List<WeightRecord> list) {
    final gc = context.glowColors;
    final gt = context.glowText;
    final weights = list.map((r) => r.weight).toList();
    final avg = weights.reduce((a, b) => a + b) / weights.length;
    final maxW = weights.reduce((a, b) => a > b ? a : b);
    final minW = weights.reduce((a, b) => a < b ? a : b);

    Widget tile(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
            decoration: BoxDecoration(
              color: gc.surface,
              borderRadius: BorderRadius.circular(GlowRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: gc.ink,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(label, style: gt.label),
              ],
            ),
          ),
        );

    return Row(
      children: [
        tile(AppNumberFormat.decimal1(avg), context.l10n.weightAvgKg),
        const SizedBox(width: 8),
        tile(AppNumberFormat.decimal1(maxW), context.l10n.weightMaxKg),
        const SizedBox(width: 8),
        tile(AppNumberFormat.decimal1(minW), context.l10n.weightMinKg),
      ],
    );
  }

  Widget _buildHistory(List<WeightRecord> all) {
    final gc = context.glowColors;
    final gt = context.glowText;
    if (all.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 30),
          child: Text(context.l10n.weightEmpty, style: gt.caption),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(context.l10n.weightRecentRecords, style: gt.sectionTitle),
            const Spacer(),
            Text(
                context.l10n
                    .weightRecentCount(all.length < 8 ? all.length : 8),
                style: gt.label),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < all.length && i < 8; i++) ...[
          _buildRow(all[i], isLatest: i == 0),
          if (i < all.length - 1 && i < 7) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildRow(WeightRecord r, {required bool isLatest}) {
    final gc = context.glowColors;
    final gt = context.glowText;
    final dt = AppDateUtils.stringToDate(r.date);
    final isToday = r.date == AppDateUtils.today;

    return GestureDetector(
      onTap: () => showGlowRecordSheet(
        context,
        initialType: GlowRecordType.weight,
        initialDate: dt,
      ),
      // 长按删除：饮食、运动页都有这个入口，体重是唯一「一天一条」
      // 且参与趋势和减重目标计算的数据，录错一条却只能改成别的数字、
      // 没法移除，会长期污染曲线和「还需减」。这里补齐一致的删除能力。
      onLongPress: () => _confirmDelete(r),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: gc.surface,
          borderRadius: BorderRadius.circular(GlowRadius.md),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday
                        ? context.l10n.weightTodayAt(_hhmm(r.createdAt))
                        : context.l10n.weightDateAt(
                            AppDateUtils.formatMonthDay(dt),
                            _hhmm(r.createdAt)),
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: gc.ink,
                    ),
                  ),
                  if (isLatest) ...[
                    const SizedBox(height: 2),
                    Text(
                      // 最新一条也要标来源：否则刚同步进来的那天
                      // 看起来和手记的一模一样，用户会以为是自己记的。
                      r.isSynced
                          ? context.l10n.weightFromHealthConnect
                          : context.l10n.weightLatest,
                      style: gt.label,
                    ),
                  ] else if (r.isSynced) ...[
                    // 同步进来的记录必须标来源，否则用户会困惑
                    // 「这条不是我记的，哪来的？」
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.weightFromHealthConnect,
                      style: gt.label,
                    ),
                  ],
                ],
              ),
            ),
            Text(
              AppNumberFormat.decimal1(r.weight),
              style: TextStyle(
                fontFamily: GlowFonts.display,
                fontSize: 17,
                fontWeight:
                    isLatest ? FontWeight.w600 : FontWeight.w500,
                color: isLatest ? gc.ink : gc.inkOnWarm,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final gc = context.glowColors;
    final gt = context.glowText;
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      color: gc.canvas,
      child: Row(
        children: [
          // 返回：拇指区
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: gc.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.arrow_back_rounded,
                  size: 22,
                  color: gc.inkOnWarm,
                  textDirection: Directionality.of(context)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: () => showGlowRecordSheet(
                context,
                initialType: GlowRecordType.weight,
              ),
              child: Container(
                height: 56,
                decoration: BoxDecoration(
                  color: GlowColors.coral,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: GlowDecorations.coralGlow(),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_rounded,
                        size: 20, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.weightRecordButton,
                      style: const TextStyle(
                        fontFamily: GlowFonts.display,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 删除单条体重记录（长按触发，二次确认）
  Future<void> _confirmDelete(WeightRecord r) async {
    final dt = AppDateUtils.stringToDate(r.date);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.weightDeleteTitle),
        content: Text(
          context.l10n.weightDeleteBody(
            AppDateUtils.formatMonthDay(dt),
            AppNumberFormat.decimal1(r.weight),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(weightNotifierProvider.notifier).deleteWeight(r.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.commonDeleted),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.commonDeleteFailed('$e')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _shortDate(String date) {
    return AppDateUtils.formatMonthDay(AppDateUtils.stringToDate(date));
  }

  String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// 体重折线：只画线、渐变和最后一个点。
///
/// 不用第三方图表库 —— 这一页只要一条趋势线，
/// 自绘比引入依赖更轻，也更好控制它和暖色设计语言的一致。
class _WeightChartPainter extends CustomPainter {
  final List<double> weights;
  /// 网格与末点底色随主题变化，Painter 拿不到 context，
  /// 由调用方传进来。
  final Color gridColor;
  final Color dotFill;

  _WeightChartPainter({
    required this.weights,
    required this.gridColor,
    required this.dotFill,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (weights.length < 2) return;

    const pad = 6.0;
    final minW = weights.reduce((a, b) => a < b ? a : b);
    final maxW = weights.reduce((a, b) => a > b ? a : b);
    // 上下留一点余量，避免线贴边
    final span = (maxW - minW).abs() < 0.8 ? 0.8 : (maxW - minW);
    final stepX = (size.width - pad * 2) / (weights.length - 1);

    Offset pointAt(int i) {
      final x = pad + stepX * i;
      final ratio = (weights[i] - minW) / span;
      final y = size.height - pad - ratio * (size.height - pad * 2);
      return Offset(x, y);
    }

    // 网格
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // 折线
    final path = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < weights.length; i++) {
      final p = pointAt(i);
      final prev = pointAt(i - 1);
      final midX = (prev.dx + p.dx) / 2;
      path.cubicTo(midX, prev.dy, midX, p.dy, p.dx, p.dy);
    }

    // 渐变面积
    final fill = Path.from(path)
      ..lineTo(size.width - pad, size.height)
      ..lineTo(pad, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            GlowColors.coral.withValues(alpha: 0.16),
            GlowColors.coral.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = GlowColors.coral
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // 末端高亮
    final last = pointAt(weights.length - 1);
    canvas.drawCircle(last, 5, Paint()..color = dotFill);
    canvas.drawCircle(last, 3.4, Paint()..color = GlowColors.coral);
  }

  @override
  bool shouldRepaint(covariant _WeightChartPainter old) =>
      old.weights != weights ||
      old.gridColor != gridColor ||
      old.dotFill != dotFill;
}
