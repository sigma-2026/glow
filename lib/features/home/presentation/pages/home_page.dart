import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/core/services/date_change_service.dart';
import 'package:glow_app/features/home/presentation/widgets/backup_nudge_card.dart';
import 'package:glow_app/features/home/presentation/widgets/today_records_summary.dart';
import 'package:glow_app/features/home/presentation/widgets/weight_overview_card.dart';
import 'package:glow_app/features/home/presentation/widgets/data_stats_card.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';
import 'package:glow_app/data/models/exercise_record.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';

/// 首页 - 仪表盘（业界顶尖动画）
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with SingleTickerProviderStateMixin {
  late AnimationController _entranceController;

  /// 页面是否正在向下滚动。
  /// FAB 是悬浮的，滚动中必然压住经过的内容，
  /// 所以滚动时把它收小并降低存在感，停止滚动后恢复。
  bool _isScrolling = false;
  
  // 入场动画
  late Animation<double> _headerFade;
  late Animation<Offset> _headerSlide;
  late Animation<double> _dateHeaderFade;
  late Animation<double> _weightCardFade;
  late Animation<Offset> _weightCardSlide;
  late Animation<double> _summaryCardFade;
  late Animation<Offset> _summaryCardSlide;
  late Animation<double> _statsCardFade;
  late Animation<Offset> _statsCardSlide;
  
  // 按钮动画（预创建避免 build 时重复创建）
  late Animation<double> _btn1Fade;
  late Animation<double> _btn1Scale;
  late Animation<double> _btn2Fade;
  late Animation<double> _btn2Scale;
  late Animation<double> _btn3Fade;
  late Animation<double> _btn3Scale;
  late Animation<double> _btn4Fade;
  late Animation<double> _btn4Scale;
  
  // FAB 动画（预创建）
  late Animation<double> _fabFade;
  late Animation<double> _fabScale;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _entranceController.forward();
  }

  void _setupAnimations() {
    // 主入场控制器
    _entranceController = AnimationController(
      vsync: this,
      // 首屏入场总共 320ms。原来 1000ms + 长距离滑入，
      // 最后一张卡片要 1.6s 才稳定，用户体感就是「启动慢」。
      duration: const Duration(milliseconds: 320),
    );

    // 头部淡入 (0-300ms)
    _headerFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
      ),
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.1),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.55, curve: AnimationConfig.emphasizedCurve),
      ),
    );

    // 日期头 (100-400ms)
    _dateHeaderFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.06, 0.60, curve: Curves.easeOut),
      ),
    );

    // 今日记录卡（第一张）：最早入场
    _summaryCardFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.12, 0.70, curve: Curves.easeOut),
      ),
    );
    _summaryCardSlide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.12, 0.70, curve: AnimationConfig.emphasizedCurve),
      ),
    );

    // 体重卡片（第二张）
    _weightCardFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.20, 0.80, curve: Curves.easeOut),
      ),
    );
    _weightCardSlide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.20, 0.80, curve: AnimationConfig.emphasizedCurve),
      ),
    );

    // 数据统计卡片 (500-900ms)
    _statsCardFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.28, 0.88, curve: Curves.easeOut),
      ),
    );
    _statsCardSlide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.28, 0.88, curve: AnimationConfig.emphasizedCurve),
      ),
    );
    
    // 按钮动画（预创建）
    _btn1Fade = _createButtonFade(0.1);
    _btn1Scale = _createButtonScale(0.1);
    _btn2Fade = _createButtonFade(0.15);
    _btn2Scale = _createButtonScale(0.15);
    _btn3Fade = _createButtonFade(0.2);
    _btn3Scale = _createButtonScale(0.2);
    _btn4Fade = _createButtonFade(0.25);
    _btn4Scale = _createButtonScale(0.25);
    
    // FAB 动画（预创建）
    _fabFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.34, 1.0, curve: Curves.easeOut),
      ),
    );
    _fabScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.34, 1.0, curve: AnimationConfig.springCurve),
      ),
    );
  }
  
  Animation<double> _createButtonFade(double delay) {
    return Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: Interval(delay * 0.6, delay * 0.6 + 0.3, curve: Curves.easeOut),
      ),
    );
  }
  
  Animation<double> _createButtonScale(double delay) {
    return Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: Interval(delay * 0.6, delay * 0.6 + 0.3, curve: AnimationConfig.springCurve),
      ),
    );
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return Scaffold(
      body: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
          // 应用栏 - 带入场动画
          _buildAnimatedAppBar(colorScheme),
          
          // 主体内容
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // 日期显示
                _buildAnimatedDateHeader(context),
                const SizedBox(height: 16),

                // 今日记录摘要（植物 + 五行状态，文字，不露照片）
                //
                // 放在第一位：首页首先回答「今天记了吗」，而不是
                // 「离目标还差多少」。体重卡在第一屏最大的位置时，
                // 整个产品读起来像减重 App，和轻记录、不给压力的
                // 定位相冲突；植物也是这一屏唯一会长大的东西。
                //
                // 首页不展示照片：随手拍的照片多半不好看，
                // 铺在第一屏会破坏整体观感。照片只在用户
                // 主动进入饮食 / 运动页时才呈现。
                _buildAnimatedEntrance(
                  fade: _summaryCardFade,
                  slide: _summaryCardSlide,
                  child: const TodayRecordsSummary(),
                ),
                const SizedBox(height: 14),

                // 体重概览卡片：趋势与目标，退到第二位
                _buildAnimatedEntrance(
                  fade: _weightCardFade,
                  slide: _weightCardSlide,
                  child: const WeightOverviewCard(),
                ),
                const SizedBox(height: 14),
                
                // 本周小结
                _buildAnimatedStatsCard(),
                const SizedBox(height: 14),

                // 一次性备份提醒：攒够记录、且从没备份过时才出现。
                // 安静地排在最后，不弹窗、不催、不会再来第二次。
                const BackupNudgeCard(),

                // 底部留白：快速记录是固定底部条，
                // 最后一张卡必须留够高度才不会被它压住。
                const SizedBox(height: 96),
              ]),
            ),
          ),
          ],
        ),
      // 快速记录底部条
      // 用底部固定条代替悬浮 FAB。
      //
      // 悬浮按钮在任何滚动位置都会压住经过的卡片内容
      //（用户多次反馈「挡住内容」），
      // 改成固定的底部操作条后，内容区边界清晰，永不遮挡。
      bottomNavigationBar: _buildQuickRecordBar(theme),
    );
  }

  Widget _buildAnimatedAppBar(ColorScheme colorScheme) {
    return SliverAppBar(
      pinned: true,
      flexibleSpace: AnimatedBuilder(
        animation: _headerFade,
        builder: (context, child) {
          return Opacity(
            opacity: _headerFade.value,
            child: child,
          );
        },
        child: const FlexibleSpaceBar(),
      ),
      actions: [
        // 图表按钮
        _buildAnimatedActionButton(
          icon: Icons.insights_outlined,
          tooltip: context.l10n.homeTooltipCharts,
          onPressed: () => Navigator.pushNamed(context, AppRouter.charts),
          fadeAnim: _btn1Fade,
          scaleAnim: _btn1Scale,
        ),
        // 数据总览按钮
        _buildAnimatedActionButton(
          icon: Icons.list_alt_outlined,
          tooltip: context.l10n.homeTooltipOverview,
          onPressed: () => Navigator.pushNamed(context, AppRouter.dataOverview),
          fadeAnim: _btn2Fade,
          scaleAnim: _btn2Scale,
        ),
        // 分享按钮
        _buildAnimatedActionButton(
          icon: Icons.share_outlined,
          tooltip: context.l10n.homeTooltipShare,
          onPressed: () => Navigator.pushNamed(context, AppRouter.share),
          fadeAnim: _btn3Fade,
          scaleAnim: _btn3Scale,
        ),
        // 设置按钮
        _buildAnimatedActionButton(
          icon: Icons.settings_outlined,
          tooltip: context.l10n.homeTooltipSettings,
          onPressed: () => Navigator.pushNamed(context, AppRouter.settings),
          fadeAnim: _btn4Fade,
          scaleAnim: _btn4Scale,
        ),
      ],
    );
  }

  Widget _buildAnimatedActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    required Animation<double> fadeAnim,
    required Animation<double> scaleAnim,
  }) {
    // 使用 FadeTransition + ScaleTransition 替代 AnimatedBuilder
    return FadeTransition(
      opacity: fadeAnim,
      child: ScaleTransition(
        scale: scaleAnim,
        child: IconButton(
          icon: Icon(icon),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _buildAnimatedDateHeader(BuildContext context) {
    final theme = Theme.of(context);
    
    // 监听日期变化事件，确保日期显示实时更新
    ref.watch(dateChangeEventProvider);
    final now = DateTime.now();
    
    return AnimatedBuilder(
      animation: _dateHeaderFade,
      builder: (context, child) {
        return Opacity(
          opacity: _dateHeaderFade.value,
          child: Transform.translate(
            offset: Offset(30 * (1 - _dateHeaderFade.value), 0),
            child: child,
          ),
        );
      },
      // 暖调设计：问候 + 日期做成两级信息，
      // 日期是这一屏的标题，不再是一行灰色小字。
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _greetingFor(now),
            style: TextStyle(
              fontFamily: GlowFonts.body,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: context.glowColors.inkSecondary,
            ),
          ),
          const SizedBox(height: 3),
          // 日期 + 星期：用 Wrap 而不是 Row。
          //
          // Row 不换行也不收缩，系统字号放大到 2× 以上时
          // 'Nov 29, 2026 Sunday' 会直接溢出屏幕右侧被裁掉
          //（docs/audit-2026-11-29 B-2）。Wrap 让星期在放不下时
          // 落到下一行，任何字号下都完整可读。
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 8,
            runSpacing: 2,
            children: [
              Text(
                AppDateUtils.formatFullDate(now),
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: context.glowColors.ink,
                  height: 1.15,
                ),
              ),
              Padding(
                // 与日期基线对齐：Wrap 没有 baseline 对齐，
                // 用一点底部内边距把星期压到视觉基线上。
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  AppDateUtils.getWeekdayName(now),
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: context.glowColors.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 按时间段给一句问候，让首页一打开就有人味
  String _greetingFor(DateTime now) {
    final l10n = context.l10n;
    final h = now.hour;
    if (h < 5) return l10n.homeGreetingLateNight;
    if (h < 11) return l10n.homeGreetingMorning;
    if (h < 14) return l10n.homeGreetingNoon;
    if (h < 18) return l10n.homeGreetingAfternoon;
    return l10n.homeGreetingEvening;
  }

  /// 首页卡片的统一入场：按传入的时间段淡入 + 轻微上滑。
  /// 时间段按卡片在页面上的位置分配（第一张用最早的那段），
  /// 而不是绑死在某张卡上，调整卡片顺序时不必改动画。
  Widget _buildAnimatedEntrance({
    required Animation<double> fade,
    required Animation<Offset> slide,
    required Widget child,
  }) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: fade,
        builder: (context, child) {
          return Transform.translate(
            offset: Offset(0, slide.value.dy * MediaQuery.of(context).size.height),
            child: Opacity(
              opacity: fade.value,
              child: child,
            ),
          );
        },
        child: child,
      ),
    );
  }

  Widget _buildAnimatedStatsCard() {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _statsCardFade,
        builder: (context, child) {
          return Transform.translate(
            offset: Offset(0, _statsCardSlide.value.dy * MediaQuery.of(context).size.height),
            child: Opacity(
              opacity: _statsCardFade.value,
              child: child,
            ),
          );
        },
        child: const DataStatsCard(),
      ),
    );
  }

  Widget _buildQuickRecordBar(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant.withOpacity(0.5),
          ),
        ),
      ),
      // 最小高度而不是固定高度：大字号下文字换行后按钮要能长高，
      // 固定 62 会把第二行裁掉。
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 62),
        child: GestureDetector(
          // 主路径：拍照即记录。点开面板后默认就是饮食拍照，
          // 因为「拍照就能记录」是这个产品的核心。
          onTap: () => showGlowRecordSheet(context),
          child: Container(
            decoration: BoxDecoration(
              gradient: GlowDecorations.coralGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: GlowDecorations.coralGlow(),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.photo_camera_outlined,
                    size: 24, color: Colors.white),
                const SizedBox(width: 10),
                // 文字列必须能收缩：固定高度的按钮 + 不可收缩的
                // Column，在系统字号放大到 2× 时副标题下半截会被
                // 裁掉（docs/audit-2026-11-29 B-2）。
                // Flexible 让文字按可用宽度换行，按钮高度随之增长。
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.homeQuickRecordTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                      Text(
                        context.l10n.homeQuickRecordSubtitle,
                        // 3 行：2.5× 字号下英文该句需要 3 行才完整
                        //（'...logged in 2 seconds' 会断在 'in 2'）。
                        // 用空行换空间，而不是把句子截断。
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 11,
                          // 珊瑚底上 0.82 的白会发灰，
                          // 提到 0.92 才能看清又不抢主标题。
                          color: Colors.white.withValues(alpha: 0.92),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 今天第一个尚未记录的类型；全部记完时回到体重。
  /// 用首页已加载的 provider 同步判断，不产生额外查询。
  ///
  /// 注意：数据仍在加载（value 为 null）时不能当成「未记录」，
  /// 否则从冷启动点进来会误跳到已经记过的类型上。
  /// 加载中的类型一律跳过，只从「确定未记录」的类型里选。
  GlowRecordType _firstUnrecordedType() {
    final weight = ref.read(todayWeightProvider);
    final meals = ref.read(mealNotifierProvider);
    final exercises = ref.read(exerciseNotifierProvider);
    final sleep = ref.read(sleepNotifierProvider);
    final water = ref.read(waterNotifierProvider);

    /// 返回 true=已记录 / false=确定未记录 / null=数据未就绪
    bool? stateOf<T>(AsyncValue<T> v, bool Function(T value) isRecorded) {
      final value = v.valueOrNull;
      if (value == null) return v.hasError ? false : null;
      return isRecorded(value);
    }

    final states = <GlowRecordType, bool?>{
      // todayWeightProvider 的数据类型是 WeightRecord?，
      // null 值本身表示「今天没有记录」，因此需要按 hasValue 判断。
      GlowRecordType.weight: weight.hasValue
          ? weight.valueOrNull != null
          : null,
      GlowRecordType.meal: stateOf<List<MealRecord>>(
          meals, (v) => v.isNotEmpty),
      GlowRecordType.exercise: stateOf<List<ExerciseRecord>>(
          exercises, (v) => v.isNotEmpty),
      GlowRecordType.sleep: sleep.hasValue
          ? sleep.valueOrNull != null
          : null,
      GlowRecordType.water: water.hasValue
          ? water.valueOrNull != null
          : null,
    };
    for (final type in GlowRecordType.values) {
      if (states[type] == false) return type;
    }
    return GlowRecordType.weight;
  }
}
