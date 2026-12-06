import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/widgets/cached_file_image.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';
import 'package:glow_app/features/data_overview/providers/data_overview_provider.dart';

/// 连续打卡天数 Provider（当天有任意一项记录即算打卡）
final checkInStreakProvider = Provider<int>((ref) {
  final async = ref.watch(allDailySummariesProvider);
  return async.maybeWhen(
    data: (list) {
      final recorded = <String>{
        for (final s in list)
          if (s.hasAnyRecord) s.date,
      };
      final now = DateTime.now();
      // 今天尚未记录时，从昨天起算，避免误判中断
      final todayStr =
          AppDateUtils.dateToString(DateTime(now.year, now.month, now.day));
      var offset = recorded.contains(todayStr) ? 0 : 1;
      var streak = 0;
      while (true) {
        final d = DateTime(now.year, now.month, now.day - offset - streak);
        if (recorded.contains(AppDateUtils.dateToString(d))) {
          streak++;
        } else {
          break;
        }
      }
      return streak;
    },
    orElse: () => 0,
  );
});

/// 快速记录类型
enum QuickRecordType {
  weight(Icons.monitor_weight_outlined, Colors.blue),
  meal(Icons.restaurant_outlined, Colors.orange),
  exercise(Icons.fitness_center_outlined, Colors.green),
  sleep(Icons.bedtime_outlined, Colors.purple),
  water(Icons.water_drop_outlined, Colors.cyan);

  final IconData icon;
  final Color color;

  const QuickRecordType(this.icon, this.color);

  String get label {
    final l10n = AppLocales.current;
    switch (this) {
      case QuickRecordType.weight:
        return l10n.moduleWeight;
      case QuickRecordType.meal:
        return l10n.moduleMeal;
      case QuickRecordType.exercise:
        return l10n.moduleExercise;
      case QuickRecordType.sleep:
        return l10n.moduleSleep;
      case QuickRecordType.water:
        return l10n.moduleWater;
    }
  }
}

/// 显示快速记录底部弹窗
Future<void> showQuickRecordSheet(
  BuildContext context, {
  QuickRecordType initialType = QuickRecordType.weight,
  DateTime? initialDate,
  bool autoFocusUnrecorded = false,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    // useSafeArea: true 会让弹窗止步于系统栏之上，
    // 使底部的内容从遮罩下方透出来；这里关掉它，
    // 由弹窗内部自己处理安全区，并用不透明遮罩完全盖住底层。
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xCC000000),
    isDismissible: true,
    enableDrag: true,
    // 让弹窗从屏幕最底部升起，遮罩覆盖整个屏幕
    constraints: const BoxConstraints(maxWidth: double.infinity),
    // 注意：这里不能再套 GestureDetector。
    // 原来外层有「点空白关闭」+ 内层「onTap: (){} 阻止冒泡」两层，
    // 内层的 opaque 手势会把整个弹窗区域的点击都吃掉，
    // 导致类型切换等子组件点击失效。
    // 关闭弹窗改由 barrier（点遮罩）、下拉手势与面板内部空白区承担。
    builder: (context) => QuickRecordSheet(
      initialType: initialType,
      initialDate: initialDate,
      autoFocusUnrecorded: autoFocusUnrecorded,
    ),
  );
}

/// 快速记录底部弹窗 - 一站式记录所有数据
class QuickRecordSheet extends ConsumerStatefulWidget {
  final QuickRecordType initialType;
  final DateTime? initialDate;

  /// 打开时是否自动定位到第一个尚未记录的类型（方便每天快速补全打卡）
  final bool autoFocusUnrecorded;

  const QuickRecordSheet({
    super.key,
    this.initialType = QuickRecordType.weight,
    this.initialDate,
    this.autoFocusUnrecorded = false,
  });

  @override
  ConsumerState<QuickRecordSheet> createState() => _QuickRecordSheetState();
}

class _QuickRecordSheetState extends ConsumerState<QuickRecordSheet>
    with TickerProviderStateMixin {
  late QuickRecordType _currentType;
  late DateTime _selectedDate;
  late AnimationController _entranceController;
  late AnimationController _contentController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  
  // 内容切换动画
  late Animation<double> _contentFade;
  late Animation<Offset> _contentSlideForward; // 预创建向前滑动
  late Animation<Offset> _contentSlideBackward; // 预创建向后滑动
  late Animation<double> _contentScale;
  bool _isForward = true; // 当前滑动方向
  
  // 体重相关 - 滚轮选择器
  late FixedExtentScrollController _weightController;  int _weightInt = 60; // 整数部分（由单一滚轮推导）
  int _weightDec = 0;  // 小数部分（由单一滚轮推导）

  /// 体重以「十分之一公斤」为单位的整数值，
  /// 例如 70.4kg -> 704。单一滚轮直接操作这个值，
  /// 从根本上避免整数轮/小数轮各自滚动造成的错位。
  int get _weightTenths => _weightInt * 10 + _weightDec;
  set _weightTenths(int v) {
    _weightInt = v ~/ 10;
    _weightDec = v % 10;
  }
  bool _weightInitialized = false; // 标记是否已从真实记录初始化
  bool _weightDirty = false; // 用户是否手动调整过滚轮
  /// 程序化回填滚轮期间为 true。
  /// jumpToItem 同样会触发 onSelectedItemChanged，
  /// 没有这个标记的话，回填会被误判成「用户手动调整」。
  bool _syncingWeight = false;
  double? _lastWeight; // 最近一次体重（用于"沿用上次"快捷按钮）
  
  // 饮食相关
  MealType _selectedMealType = MealType.breakfast;
  final ImagePicker _picker = ImagePicker();

  /// 带超时的系统相册/相机调用。
  ///
  /// image_picker 在「用户拒绝相机权限」时并不稳定地返回 null 或抛异常：
  /// 实测在 Android 15 上 Future 会一直挂着，面板就永远停在那里、
  /// 用户既没有照片也没有任何提示。超时后按「未获取到照片」处理，
  /// 至少能把「为什么没反应」变成一句可读的提示。
  ///
  /// 另外要先尝试 retrieveLostData：Android 在内存紧张时会在相机
  /// 期间回收宿主 Activity，返回时结果会走「lost data」通道，
  /// 不走 pickImage 的 Future —— 那正是模拟器上一直拿到 null 的原因。
  Future<XFile?> _pickImageWithTimeout(ImageSource source) async {
    try {
      final lost = await _picker.retrieveLostData();
      final recovered = lost.file;
      if (recovered != null) {
        return recovered;
      }

      final picked = await _picker
          .pickImage(
            source: source,
            maxWidth: 1920,
            maxHeight: 1920,
            imageQuality: 85,
          )
          // 8 秒：足够慢速用户在相机里按一次快门 + 一次确认，
          // 又不会让「权限被拒/相机异常」的用户干等 20 秒。
          .timeout(const Duration(seconds: 8));
      return picked;
    } on TimeoutException {
      // 超时后仍要再查一次 lost data：结果可能刚好在超时后才落地
      try {
        final late = await _picker.retrieveLostData();
        if (late.file != null) {
          return late.file;
        }
      } catch (_) {}
      return null;
    }
  }
  
  // 状态
  bool _isLoading = false;

  /// 面板内的错误提示（SnackBar 会被面板遮住，改用行内提示）
  String? _errorMessage;

  // 习惯目标（用于动态文案）
  double _sleepTargetHour = PreferencesService.defaultSleepTargetHour;
  double _waterTargetLiters = PreferencesService.defaultWaterTargetLiters;
  
  // 滑动方向追踪
  int _previousTypeIndex = 0;

  /// 用户是否已手动切换过类型（避免自动聚焦覆盖用户操作）
  bool _userSwitchedType = false;

  @override
  void initState() {
    super.initState();
    _currentType = widget.initialType;
    _selectedDate = widget.initialDate ?? DateTime.now();
    _previousTypeIndex = QuickRecordType.values.indexOf(_currentType);
    _setupAnimations();
    _entranceController.forward();
    _contentController.forward();
    _initMealType();
    _initWeightFromLatest();
    _loadHabitTargets();
    _maybeAutoFocusUnrecorded();
  }

  /// 打开时自动定位到第一个尚未记录的类型（仅在调用方要求时）
  Future<void> _maybeAutoFocusUnrecorded() async {
    if (!widget.autoFocusUnrecorded) return;
    try {
      final dateStr = AppDateUtils.dateToString(_selectedDate);
      // 并行加载各类型当日数据
      final weight = await ref.read(weightByDateProvider(dateStr).future);
      final meals = await ref.read(mealsByDateProvider(dateStr).future);
      final exercises = await ref.read(exercisesByDateProvider(dateStr).future);
      final sleep = await ref.read(sleepByDateProvider(dateStr).future);
      final water = await ref.read(waterByDateProvider(dateStr).future);

      if (!mounted || _userSwitchedType) return;

      bool recorded(QuickRecordType t) {
        switch (t) {
          case QuickRecordType.weight:
            return weight != null;
          case QuickRecordType.meal:
            return meals.isNotEmpty;
          case QuickRecordType.exercise:
            return exercises.isNotEmpty;
          case QuickRecordType.sleep:
            return sleep != null;
          case QuickRecordType.water:
            return water != null;
        }
      }

      for (final t in QuickRecordType.values) {
        if (!recorded(t)) {
          // 等入场动画走完再切 Tab。
          // 原来数据一回来就切，用户会先看到体重页、
          // 弹窗还没升到位就被换掉，看起来像闪跳。
          // 入场动画结束后切换则是一次明确的「定位」。
          await Future<void>.delayed(AnimationConfig.normal);
          if (!mounted || _userSwitchedType) return;
          if (t != _currentType) _switchType(t);
          return;
        }
      }
    } catch (_) {
      // 忽略，保持默认类型
    }
  }
  
  Future<void> _loadHabitTargets() async {
    await PreferencesService.instance.init();
    if (mounted) {
      setState(() {
        _sleepTargetHour = PreferencesService.instance.getSleepTargetHour();
        _waterTargetLiters = PreferencesService.instance.getWaterTargetLiters();
      });
    }
  }
  
  /// 格式化睡眠目标时间（24 小时制，各语言通用）
  String _formatSleepTargetTime() {
    final hour = _sleepTargetHour.floor();
    final minute = ((_sleepTargetHour - hour) >= 0.5) ? 30 : 0;
    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }
  
  /// 格式化饮水目标（如 "1升 / 1 L"）
  String _formatWaterTarget() {
    return context.l10n
        .waterLiters(AppNumberFormat.compact(_waterTargetLiters));
  }
  
  void _initWeightFromLatest() {
    // 初始化滚轮控制器（添加边界检查）
    _weightController = FixedExtentScrollController(
      initialItem: _weightTenths - 300, // 30.0kg 起
    );

    // 首帧后按「所选日期」回填体重。
    // 不能用全局最新记录：补录历史日期时会拿今天的数去填，
    // 一保存就覆盖那天真实的数据。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncWeightToSelectedDate(force: true);
    });
  }

  void _initMealType() {
    // 使用统一的餐别判断逻辑
    _selectedMealType = MealUtils.getMealTypeByTime(_selectedDate);
  }

  void _setupAnimations() {
    _entranceController = AnimationController(
      vsync: this,
      duration: AnimationConfig.normal,
    );
    
    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: AnimationConfig.standardCurve,
      ),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: AnimationConfig.emphasizedCurve,
      ),
    );
    
    // 内容切换动画
    _contentFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _contentController,
        curve: Curves.easeOut,
      ),
    );
    
    // 预创建两个方向的 Tween，避免运行时创建
    _contentSlideForward = Tween<Offset>(
      begin: const Offset(0.08, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _contentController,
        curve: AnimationConfig.emphasizedCurve,
      ),
    );
    
    _contentSlideBackward = Tween<Offset>(
      begin: const Offset(-0.08, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _contentController,
        curve: AnimationConfig.emphasizedCurve,
      ),
    );
    
    _contentScale = Tween<double>(begin: 0.96, end: 1.0).animate(
      CurvedAnimation(
        parent: _contentController,
        curve: AnimationConfig.springCurve,
      ),
    );
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _contentController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  void _switchType(QuickRecordType type) {
    if (type == _currentType) return;
    
    _userSwitchedType = true;
    HapticFeedback.selectionClick();
    
    final newIndex = QuickRecordType.values.indexOf(type);
    final isForward = newIndex > _previousTypeIndex;
    
    // 使用预创建的方向动画，避免运行时创建 Tween
    _isForward = isForward;
    
    _contentController.reset();
    setState(() {
      _currentType = type;
      _previousTypeIndex = newIndex;
    });
    _contentController.forward();

    // 每次切回体重时都重新对齐滚轮。
    //
    // 之前只在弹窗打开时读一次「最新体重」，一旦用户先保存了 62.0、
    // 再次打开弹窗看到的是 60.0，而底部同时写着「这天已记录 62.0」，
    // 直接点「更新体重」就会把真实记录覆盖成 60.0。
    // 体重 Tab 上的读取必须在每一次进入时发生。
    if (type == QuickRecordType.weight) {
      _syncWeightToSelectedDate();
    }
  }
  
  /// 根据内容区左右滑动切换类型（手势更顺手）
  void _handleContentSwipe(DragEndDetails details) {
    final v = details.primaryVelocity ?? 0;
    if (v.abs() < 250) return; // 过滤轻微滑动
    final order = QuickRecordType.values;
    final idx = order.indexOf(_currentType);
    if (v < 0) {
      // 向左滑 -> 下一个
      if (idx < order.length - 1) _switchType(order[idx + 1]);
    } else {
      // 向右滑 -> 上一个
      if (idx > 0) _switchType(order[idx - 1]);
    }
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
      // 不指定 locale：跟随 MaterialApp 当前语言
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: _currentType.color,
            ),
          ),
          child: child!,
        );
      },
    );
    
    if (picked != null && picked != _selectedDate) {
      HapticFeedback.selectionClick();
      setState(() {
        _selectedDate = picked;
        _weightDirty = false;
      });
      // 通过日历选日期同样要回填那天的真实体重
      //（原来只有左右箭头会回填，日历选择直接把上一天的数值带过去）
      _syncWeightToSelectedDate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    // 计算所选日期已记录的类型（用于 tab 标记与完成统计）
    final recordedTypes = _recordedTypesForSelectedDate();

    return AnimatedBuilder(
      animation: _entranceController,
      builder: (context, child) {
        return FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: child,
          ),
        );
      },
      // 遮罩由 showModalBottomSheet 的 barrier 统一提供，
      // 这里只负责把弹窗贴到底部。
      // （之前额外叠了一层黑色容器，导致画面出现两种暗度，
      //   上半屏明显比下半屏更暗，看起来像渲染错误。）
      //
      // 不能用 Align 包住弹窗：Align 会把自己撑满整屏，
      // 命中测试时弹窗 subtree 覆盖整屏，系统 barrier 收不到点击。
      // 用 Column + Spacer 把弹窗贴底，上方空白交给 barrier。
      child: Column(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // 面板上方的空白：显式挂一个点击层来关闭弹窗。
          // 单靠 barrier 在模拟器上点不动（命中测试落到 sheet 的
          // 全屏 route 上），这里补上用户预期的「点空白关闭」。
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).maybePop(),
              child: const SizedBox.expand(),
            ),
          ),
          Container(
        // 左右留边、底部贴到安全区之上，
        // 避免弹窗底边与系统导航栏之间露出白缝
        margin: EdgeInsets.fromLTRB(
          12,
          0,
          12,
          MediaQuery.of(context).padding.bottom > 0 ? 0 : 8,
        ),
        // 限制最大高度，配合内部 Flexible，保证内容再多
        // 也不会把底部按钮挤出屏幕
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.dark
              ? colorScheme.surfaceContainerHighest
              : colorScheme.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: theme.brightness == Brightness.dark
                ? colorScheme.outline.withOpacity(0.6)
                : colorScheme.outlineVariant.withOpacity(0.5),
            width: theme.brightness == Brightness.dark ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(theme.brightness == Brightness.dark ? 0.5 : 0.25),
              blurRadius: 30,
              offset: const Offset(0, -10),
            ),
            if (theme.brightness == Brightness.dark)
              BoxShadow(
                color: colorScheme.primary.withOpacity(0.1),
                blurRadius: 20,
                spreadRadius: 2,
              ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 顶部拖拽条
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.onSurfaceVariant.withOpacity(0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),

            // 标题与日期合成一行：
            // 「快速记录」是固定标题，日期才是每次要确认的信息，
            // 分成两行只是把面板拉高。「全部完成」徽章也去掉 ——
            // 每个类型的角标已经表达了这个状态。
            _buildHeaderRow(theme),
            const SizedBox(height: 2),

            // 类型选择器
            _buildTypeSelector(theme, recordedTypes),

            // 一条细分隔线，把「选类型」和「填内容」分开。
            // 用 1px 线而不是加一块卡片，避免面板变重。
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Divider(
                height: 1,
                thickness: 1,
                color: colorScheme.outlineVariant.withOpacity(0.6),
              ),
            ),
            
            // 面板内提示条。
            // SnackBar 挂在面板下方的 Scaffold 上，会被面板本身遮住，
            // 相机权限被拒这类错误用户完全看不到 —— 改为面板内展示。
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline,
                          size: 18, color: colorScheme.onErrorContainer),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _errorMessage = null),
                        child: Icon(Icons.close,
                            size: 16, color: colorScheme.onErrorContainer),
                      ),
                    ],
                  ),
                ),
              ),

            // 内容区域 - 带动画（使用预创建的方向动画）
            // 支持左右滑动切换类型，操作更顺手
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragEnd: _handleContentSwipe,
              child: AnimatedBuilder(
                animation: _contentController,
                builder: (context, child) {
                  // 根据滑动方向选择预创建的动画
                  final slideAnimation = _isForward ? _contentSlideForward : _contentSlideBackward;
                  return FadeTransition(
                    opacity: _contentFade,
                    child: SlideTransition(
                      position: slideAnimation,
                      child: ScaleTransition(
                        scale: _contentScale,
                        child: child,
                      ),
                    ),
                  );
                },
                child: Flexible(child: _buildContent(theme)),
              ),
            ),

            // 底部安全区域（键盘弹出时让位，否则留出手势条空间）
            SizedBox(
              height: bottomPadding > 0
                  ? bottomPadding + 12
                  : MediaQuery.of(context).padding.bottom + 16,
            ),
            ],
          ),
        ),
        ],
      ),
    );
  }

  /// 计算所选日期已经记录过的类型集合（基于真实数据，实时反映增删）
  Set<QuickRecordType> _recordedTypesForSelectedDate() {
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    return <QuickRecordType>{
      if (ref.watch(weightByDateProvider(dateStr)).value != null)
        QuickRecordType.weight,
      if ((ref.watch(mealsByDateProvider(dateStr)).value ?? const []).isNotEmpty)
        QuickRecordType.meal,
      if ((ref.watch(exercisesByDateProvider(dateStr)).value ?? const []).isNotEmpty)
        QuickRecordType.exercise,
      if (ref.watch(sleepByDateProvider(dateStr)).value != null)
        QuickRecordType.sleep,
      if (ref.watch(waterByDateProvider(dateStr)).value != null)
        QuickRecordType.water,
    };
  }

  /// 返回下一个尚未记录的类型（用于保存后自动跳转，方便连续打卡）
  QuickRecordType? _nextUnrecordedType() {
    final order = QuickRecordType.values;
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    bool recorded(QuickRecordType t) {
      switch (t) {
        case QuickRecordType.weight:
          return ref.read(weightByDateProvider(dateStr)).value != null;
        case QuickRecordType.meal:
          return (ref.read(mealsByDateProvider(dateStr)).value ?? const []).isNotEmpty;
        case QuickRecordType.exercise:
          return (ref.read(exercisesByDateProvider(dateStr)).value ?? const []).isNotEmpty;
        case QuickRecordType.sleep:
          return ref.read(sleepByDateProvider(dateStr)).value != null;
        case QuickRecordType.water:
          return ref.read(waterByDateProvider(dateStr)).value != null;
      }
    }

    final startIdx = order.indexOf(_currentType);
    for (int step = 1; step <= order.length; step++) {
      final t = order[(startIdx + step) % order.length];
      if (t == _currentType) continue;
      if (!recorded(t)) return t;
    }
    return null;
  }

  Widget _buildHeaderRow(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final now = DateTime.now();
    final canGoForward =
        _selectedDate.isBefore(DateTime(now.year, now.month, now.day));

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Text(
            context.l10n.quickRecordTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          _DateArrowButton(
            icon: Icons.chevron_left_rounded,
            compact: true,
            onTap: () => _changeDate(-1),
          ),
          GestureDetector(
            onTap: _selectDate,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(
                _getShortDateLabel(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
          ),
          _DateArrowButton(
            icon: Icons.chevron_right_rounded,
            compact: true,
            onTap: canGoForward ? () => _changeDate(1) : null,
          ),
        ],
      ),
    );
  }

  /// 头部用的短日期：「今天」「昨天」「11月18日」
  String _getShortDateLabel() => AppRelativeDate.shortLabel(_selectedDate);

  String _getDateLabel() =>
      AppRelativeDate.shortLabelWithWeekday(_selectedDate);

  /// 「今天 / 昨天 / 前天 / 11月18日」这种短日期，用于问句与统计。
  String _getShortDayLabel() => AppRelativeDate.shortLabel(_selectedDate);

  /// 睡眠问句：补录历史日期时不能再说「昨晚」。
  String _sleepQuestion() {
    // 今天问「昨晚」，补录的问「那天前一晚」。
    // 各语言的问句结构不同（中文前缀、英文整句），
    // 用「日期 + 疑问句」两条文案拼，避免逐语言硬编码语序。
    return _isToday()
        ? context.l10n.sleepQuestion(_formatSleepTargetTime())
        : context.l10n.sleepQuestionOnDate(
            _getShortDayLabel(), _formatSleepTargetTime());
  }

  /// 饮水问句：补录历史日期时应说「那天」而不是「今天」。
  String _waterQuestion() {
    return _isToday()
        ? context.l10n.waterQuestion(_formatWaterTarget())
        : context.l10n.waterQuestionOnDate(
            _getShortDayLabel(), _formatWaterTarget());
  }

  bool _isToday() {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }
  
  void _changeDate(int days) {
    final newDate = _selectedDate.add(Duration(days: days));
    final now = DateTime.now();

    // 不能选择未来日期
    if (newDate.isAfter(now)) return;
    // 最多回溯一年
    if (newDate.isBefore(now.subtract(const Duration(days: 365)))) return;

    HapticFeedback.selectionClick();
    setState(() {
      _selectedDate = newDate;
      // 换到另一天后，用户在原来那天调过的数值不再适用，
      // 必须让回填重新接管，否则补录时会把前一天的数值带过去。
      _weightDirty = false;
    });

    // 切换日期后必须回填当天已有的体重。
    //
    // 之前这里只改日期不重读数据，滚轮会保留「今天最近一次」的值；
    // 用户补录 11-16 时看到的是今天的数，一点保存就把那天
    // 真实的 71.2kg 悄悄覆盖掉了 —— 这是数据事故，不是体验问题。
    _syncWeightToSelectedDate();
  }

  /// 把滚轮同步到「当前选中日期」的已有体重；
  /// 那天没有记录时，沿用该日期之前最近一次的体重作为起点。
  ///
  /// [force] 为 true 时忽略用户手动微调；否则一旦用户动过滚轮
  /// （_weightDirty），异步读取返回后不再覆盖他的输入，
  /// 避免「正在调数值，突然被跳回去」。
  Future<void> _syncWeightToSelectedDate({bool force = false}) async {
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    try {
      final existing = await ref.read(weightByDateProvider(dateStr).future);
      final target = existing?.weight ?? await _latestWeightBefore(dateStr);

      if (target == null || !mounted) return;
      // 读取期间用户已经手动调过，不再抢占
      if (!force && _weightDirty) return;
      // 用户已经手动切走类型，不必再改体重状态
      if (_currentType != QuickRecordType.weight && !force) return;

      final tenths = (target * 10).round().clamp(300, 2309);

      // 两种时机要分开处理：
      // 1) 滚轮已挂载（停留在体重 Tab 上改日期）→ 直接滚动过去；
      // 2) 滚轮未挂载（刚从其他 Tab 切过来，下一帧才会构建）
      //    → jumpToItem 会因 "not attached" 抛异常并被吞掉，
      //      必须换一个带正确 initialItem 的 controller，
      //      否则新滚轮会从构造时的 60.0 开始 —— 正是数据被覆盖的根因。
      if (_weightController.hasClients) {
        _syncingWeight = true;
        _weightController.jumpToItem(tenths - 300);
        _syncingWeight = false;
        setState(() {
          _weightTenths = tenths;
          _weightInitialized = true;
          _lastWeight = target;
          _weightDirty = false;
        });
      } else {
        final old = _weightController;
        final fresh = FixedExtentScrollController(initialItem: tenths - 300);
        setState(() {
          _weightController = fresh;
          _weightTenths = tenths;
          _weightInitialized = true;
          _lastWeight = target;
          _weightDirty = false;
        });
        // 旧 controller 没有挂载，可以直接释放
        old.dispose();
      }
    } catch (_) {
      // 读取失败时保持当前值即可
    }
  }

  /// 选中日期之前最近一次的体重（不含当天）。
  /// 补录历史日期时，「上次」指的是那天之前，而不是今天。
  Future<double?> _latestWeightBefore(String dateStr) async {
    final all = await ref.read(allWeightRecordsProvider.future);
    String? bestDate;
    double? bestWeight;
    for (final r in all) {
      if (r.date.compareTo(dateStr) >= 0) continue;
      if (bestDate == null || r.date.compareTo(bestDate) > 0) {
        bestDate = r.date;
        bestWeight = r.weight.toDouble();
      }
    }
    return bestWeight;
  }

  Widget _buildTypeSelector(ThemeData theme, Set<QuickRecordType> recordedTypes) {
    // 五个类型固定等分一行，保证「今天能记什么」全部一眼可见。
    // （原来是横向滚动，375 宽度下第 5 个「饮水」被裁掉，
    //  用户必须先滑动才知道有这个入口。）
    return Container(
      height: 62,
      // 顶部留出空间容纳已记录角标
      padding: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            for (int i = 0; i < QuickRecordType.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _TypeChip(
                  type: QuickRecordType.values[i],
                  isSelected: QuickRecordType.values[i] == _currentType,
                  isCompleted: recordedTypes.contains(QuickRecordType.values[i]),
                  onTap: () => _switchType(QuickRecordType.values[i]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 五个 Tab 共用同一套骨架：
  ///
  ///   上半区（固定高度）：当前信息 —— 体重滚轮 / 餐别 / 打卡次数 / 问句
  ///   下半区（贴底）：操作按钮 —— 永远是 52 高的一排
  ///
  /// 上半区固定高度保证切 Tab 时面板不跳动，内容靠上对齐、
  /// 按钮贴底，中间不会出现「上不着村下不着店」的大片空白。
  static const double _topZoneHeight = 128;
  static const double _actionHeight = 52;

  Widget _buildContent(ThemeData theme) {
    final top = switch (_currentType) {
      QuickRecordType.weight => _buildWeightTop(theme),
      QuickRecordType.meal => _buildMealTop(theme),
      QuickRecordType.exercise => _buildExerciseTop(theme),
      QuickRecordType.sleep => _buildSleepTop(theme),
      QuickRecordType.water => _buildWaterTop(theme),
    };
    final actions = switch (_currentType) {
      QuickRecordType.weight => _buildWeightActions(theme),
      QuickRecordType.meal => _buildMealActions(theme),
      QuickRecordType.exercise => _buildExerciseActions(theme),
      QuickRecordType.sleep => _buildSleepActions(),
      QuickRecordType.water => _buildWaterActions(),
    };

    return Padding(
      key: ValueKey(_currentType),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _topZoneHeight,
            child: top,
          ),
          const SizedBox(height: 10),
          SizedBox(height: _actionHeight, child: actions),
        ],
      ),
    );
  }

  // ===================== 体重记录 =====================
  Widget _buildWeightTop(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      height: _topZoneHeight,
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest
            : colorScheme.primaryContainer.withOpacity(0.25),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 选中高亮条
          Container(
            height: 56,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: colorScheme.primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.primary.withOpacity(0.25),
                width: 1.5,
              ),
            ),
          ),
          ListWheelScrollView.useDelegate(
            controller: _weightController,
            itemExtent: 56,
            perspective: 0.003,
            diameterRatio: 1.4,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (index) {
              HapticFeedback.selectionClick();
              setState(() {
                _weightTenths = index + 300;
                if (!_syncingWeight) _weightDirty = true;
              });
            },
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: 2010,
              builder: (context, index) {
                final tenths = index + 300;
                final isSelected = tenths == _weightTenths;
                // 滚轮同样要跟随语言的小数符号
                final text =
                    AppNumberFormat.decimal1(tenths / 10.0);
                return Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        text,
                        style: TextStyle(
                          fontSize: isSelected ? 38 : 24,
                          height: 1.0,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w400,
                          letterSpacing: -0.5,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant.withOpacity(0.4),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (isSelected) ...[
                        const SizedBox(width: 5),
                        Text(
                          'kg',
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.0,
                            fontWeight: FontWeight.w500,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeightActions(ThemeData theme) {
    final existingWeight =
        ref.watch(weightByDateProvider(AppDateUtils.dateToString(_selectedDate)))
            .valueOrNull
            ?.weight;
    final reference = _referenceWeightForSelectedDate();

    // 有记录时给出「已记录 X kg」的轻提示，按钮变成「更新」；
    // 无记录且与上次不同时，提供「沿用上次」。
    return Row(
      children: [
        if (existingWeight != null)
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Text(
                context.l10n
                    .recordExistingWeight(AppNumberFormat.decimal1(existingWeight)),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else if (reference != null &&
            (reference - _weightTenths / 10.0).abs() > 0.05)
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: TextButton(
                onPressed: _isLoading ? null : () => _setWeight(reference),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  alignment: AlignmentDirectional.centerStart,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  context.l10n
                      .recordUsePrevious(AppNumberFormat.decimal1(reference)),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          )
        else
          const Spacer(),
        SizedBox(
          width: 150,
          height: _actionHeight,
          child: _buildSaveButton(
            label: existingWeight != null
                ? context.l10n.recordUpdateWeight
                : context.l10n.recordSaveWeight,
            color: QuickRecordType.weight.color,
            onPressed: _saveWeight,
          ),
        ),
      ],
    );
  }

  /// 所选日期之前最近一次的体重（用于「沿用上次」）
  double? _referenceWeightForSelectedDate() {
    final target = AppDateUtils.dateToString(_selectedDate);
    final all = ref.watch(allWeightRecordsProvider).valueOrNull ?? const [];
    String? bestDate;
    double? bestWeight;
    for (final r in all) {
      final d = r.date;
      if (d.compareTo(target) >= 0) continue; // 只看这天之前的
      if (bestDate == null || d.compareTo(bestDate) > 0) {
        bestDate = d;
        bestWeight = r.weight.toDouble();
      }
    }
    return bestWeight;
  }

  void _setWeight(double weight) {
    final tenths = (weight * 10).round().clamp(300, 2309);
    HapticFeedback.selectionClick();
    setState(() {
      _weightTenths = tenths;
      _weightDirty = true;
    });
    // 「沿用上次」必须同时把滚轮转到那个值，
    // 否则数字变了、滚轮还停在原地，读数自相矛盾。
    if (_weightController.hasClients) {
      _syncingWeight = true;
      _weightController.jumpToItem(tenths - 300);
      _syncingWeight = false;
    } else {
      // 尚未挂载时换 controller，让下一次构建从正确位置开始
      final old = _weightController;
      _weightController = FixedExtentScrollController(initialItem: tenths - 300);
      if (!old.hasClients) old.dispose();
    }
  }

  /// 沿用上次体重
  Future<void> _saveWeight() async {
    final weight = _weightInt + _weightDec / 10.0;

    if (weight <= 0) {
      _showError(context.l10n.recordWeightInvalid);
      return;
    }

    // 连点保护：保存按钮在 setState 生效前仍可点击，
    // 两次保存会写两遍、pop 两次把首页也关掉。
    if (_isLoading) return;
    // 文案在 await 前取好：await 后 context 可能失效
    final l10n = context.l10n;
    setState(() => _isLoading = true);

    try {
      final dateStr = AppDateUtils.dateToString(_selectedDate);
      await ref.read(weightNotifierProvider.notifier).saveWeight(dateStr, weight);

      if (mounted) {
        setState(() => _isLoading = false);
      }

      _showSuccess(l10n.recordWeightSaved);
      // 保存即完成：立即关闭面板。
      // 之前面板不关、成功提示又被面板本身遮住，
      // 用户点完保存完全看不出有没有记上。
      if (mounted) _popSheet();
    } catch (e) {
      _showError(l10n.commonSaveFailed('$e'));
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// 只关闭本面板：若上面已经叠了别的路由（例如系统相机回来晚了），
  /// 不要误把用户所在的页面 pop 掉。
  void _popSheet() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.maybePop();
    }
  }

  // ===================== 饮食记录 =====================
  Widget _buildMealTop(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    final mealsAsync = ref.watch(mealsByDateProvider(dateStr));
    final photos = (mealsAsync.valueOrNull ?? const [])
        .where((m) => (m.imagePath as String).isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 餐别：一行五个文字选项
        Row(
          children: [
            for (int i = 0; i < MealType.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _MealTypeChip(
                  type: MealType.values[i],
                  isSelected: MealType.values[i] == _selectedMealType,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedMealType = MealType.values[i]);
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        // 已记录照片：横向缩略图，占据上半区剩余空间
        Expanded(
          child: photos.isEmpty
              ? Center(
                  child: Text(
                    context.l10n.recordThisMealNoPhoto,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                    ),
                  ),
                )
              : ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  itemBuilder: (context, index) {
                    final meal = photos[index];
                    return Padding(
                      padding: EdgeInsets.only(
                          right: index < photos.length - 1 ? 10 : 0, top: 4),
                      child: _buildDeletableThumbnail(
                        imagePath: meal.imagePath,
                        compact: true,
                        onDelete: () => _confirmDeletePhoto(
                          title: context.l10n.recordDeleteMealPhoto,
                          onConfirm: () => ref
                              .read(mealNotifierProvider.notifier)
                              .deleteMeal(meal.id),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildMealActions(ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: _buildImageButton(
            icon: Icons.camera_alt_rounded,
            label: context.l10n.mealCapture,
            color: theme.colorScheme.primary,
            onTap: () => _pickMealImage(ImageSource.camera),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildImageButton(
            icon: Icons.photo_library_rounded,
            label: context.l10n.exercisePickGallery,
            color: theme.colorScheme.secondary,
            onTap: () => _pickMealImage(ImageSource.gallery),
          ),
        ),
      ],
    );
  }

  /// 可删除的照片缩略图（右上角带删除按钮）
  Widget _buildDeletableThumbnail({
    required String imagePath,
    required VoidCallback onDelete,
    bool compact = false,
  }) {
    final size = compact ? 52.0 : 60.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CachedFileImage(
          relativePath: imagePath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          borderRadius: BorderRadius.circular(8),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: GestureDetector(
            onTap: _isLoading ? null : onDelete,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.65),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              padding: const EdgeInsets.all(2),
              child: const Icon(
                Icons.close_rounded,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 删除照片确认对话框
  Future<void> _confirmDeletePhoto({
    required String title,
    required Future<void> Function() onConfirm,
  }) async {
    // 文案在 await 前取好：await 后 context 可能失效
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.confirmDeleteTitle),
        content: Text(context.l10n.recordDeleteBody(title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.commonDelete,
                style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      await onConfirm();
      if (mounted) {
        setState(() => _isLoading = false);
        _showSuccess(l10n.commonDeleted);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showError(l10n.commonDeleteFailed('$e'));
    }
  }

  Future<void> _pickMealImage(ImageSource source) async {
    // 文案在 await 前取好：await 后 context 可能失效
    final l10n = context.l10n;
    try {
      final XFile? image = await _pickImageWithTimeout(source);

      if (image == null) {
        // 取消或相机权限被拒：给出明确退路，
        // 不要静默停在原地（模拟器上拒绝权限后原实现毫无反馈）。
        if (mounted) {
          _showError(l10n.commonPhotoNotObtained);
        }
        return;
      }

      setState(() => _isLoading = true);

      final dateStr = AppDateUtils.dateToString(_selectedDate);

      if (source == ImageSource.camera) {
        await ref.read(mealNotifierProvider.notifier).addMealFromCamera(
          File(image.path),
          mealType: _selectedMealType,
          date: dateStr,
        );
      } else {
        await ref.read(mealNotifierProvider.notifier).addMealFromGallery(
          File(image.path),
          mealType: _selectedMealType,
          date: dateStr,
        );
      }
      
      if (mounted) {
        setState(() => _isLoading = false);
      }
      
      _showSuccess(l10n.recordMealSaved);
      if (mounted) _popSheet();
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      // 相机/相册权限被拒时 image_picker 抛 PlatformException，
      // 原文是英文异常串，用户读不懂也找不到下一步。
      final code = e is PlatformException ? e.code : '';
      if (code.contains('camera_access_denied') ||
          code.contains('photo_access_denied') ||
          code.contains('access_denied')) {
        _showError(l10n.commonPhotoPermissionDenied);
      } else {
        _showError(l10n.commonSaveFailed('$e'));
      }
    }
  }

  // ===================== 运动记录 =====================
  Widget _buildExerciseTop(ThemeData theme) {
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    final exercisesAsync = ref.watch(exercisesByDateProvider(dateStr));
    final exercises = exercisesAsync.valueOrNull ?? const [];
    final photos = exercises.where((e) => e.imagePath.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.check_circle,
                color: exercises.isEmpty
                    ? theme.colorScheme.onSurfaceVariant.withOpacity(0.4)
                    : Colors.green,
                size: 18),
            const SizedBox(width: 6),
            Text(
              exercises.isEmpty
                  ? context.l10n.recordNothingYet
                  : context.l10n.recordExerciseCount(exercises.length),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: exercises.isEmpty
                    ? theme.colorScheme.onSurfaceVariant.withOpacity(0.7)
                    : Colors.green,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: photos.isEmpty
              ? const SizedBox.shrink()
              : ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  itemBuilder: (context, index) {
                    final exercise = photos[index];
                    return Padding(
                      padding: EdgeInsets.only(
                          right: index < photos.length - 1 ? 10 : 0, top: 4),
                      child: _buildDeletableThumbnail(
                        imagePath: exercise.imagePath,
                        compact: true,
                        onDelete: () => _confirmDeletePhoto(
                          title: context.l10n.recordDeleteExercisePhoto,
                          onConfirm: () => ref
                              .read(exerciseNotifierProvider.notifier)
                              .deleteExercise(exercise.id),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildExerciseActions(ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: _buildImageButton(
            icon: Icons.camera_alt_rounded,
            label: context.l10n.exerciseCapture,
            color: Colors.green,
            onTap: () => _pickExerciseImage(ImageSource.camera),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildImageButton(
            icon: Icons.photo_library_rounded,
            label: context.l10n.exercisePickGallery,
            color: Colors.green.shade700,
            onTap: () => _pickExerciseImage(ImageSource.gallery),
          ),
        ),
      ],
    );
  }

  Future<void> _pickExerciseImage(ImageSource source) async {
    // 文案在 await 前取好：await 后 context 可能失效
    final l10n = context.l10n;
    try {
      final XFile? image = await _pickImageWithTimeout(source);

      if (image == null) {
        // 用户在系统相机/相册里取消，或权限被拒。
        // 权限被拒时模拟器上原实现完全静默：面板保持不变，
        // 用户不知道是没点中还是 App 出了问题。
        // 这里补一条明确的退路提示（无照片的一键打卡仍可完成记录）。
        if (mounted) {
          _showError(l10n.commonPhotoNotObtained);
        }
        return;
      }

      setState(() => _isLoading = true);
      
      final dateStr = AppDateUtils.dateToString(_selectedDate);
      
      if (source == ImageSource.camera) {
        await ref.read(exerciseNotifierProvider.notifier).addExerciseFromCamera(
          File(image.path),
          date: dateStr,
        );
      } else {
        await ref.read(exerciseNotifierProvider.notifier).addExerciseFromGallery(
          File(image.path),
          date: dateStr,
        );
      }
      
      if (mounted) {
        setState(() => _isLoading = false);
      }
      
      _showSuccess(l10n.recordExerciseSaved);
      if (mounted) _popSheet();
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      final code = e is PlatformException ? e.code : '';
      if (code.contains('camera_access_denied') ||
          code.contains('photo_access_denied') ||
          code.contains('access_denied')) {
        _showError(l10n.commonPhotoPermissionDenied);
      } else {
        _showError(l10n.commonSaveFailed('$e'));
      }
    }
  }

  // ===================== 睡眠记录 =====================
  Widget _buildSleepTop(ThemeData theme) {
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    final sleepAsync = ref.watch(sleepByDateProvider(dateStr));
    final isChecked = sleepAsync.when(
      data: (record) => record?.isEarlySleep,
      loading: () => null,
      error: (_, __) => null,
    );

    return _buildQuestionTop(
      theme: theme,
      icon: isChecked == true ? Icons.check_circle_rounded : Icons.bedtime_rounded,
      iconColor: isChecked == true ? Colors.green : Colors.purple,
      question: _sleepQuestion(),
      isChecked: isChecked,
    );
  }

  Widget _buildSleepActions() {
    return _buildYesNoActions(
      isChecked: ref
          .watch(sleepByDateProvider(AppDateUtils.dateToString(_selectedDate)))
          .valueOrNull
          ?.isEarlySleep,
      onYes: () => _saveSleep(true),
      onNo: () => _saveSleep(false),
    );
  }

  Future<void> _saveSleep(bool isEarly) async {
    if (_isLoading) return;
    final l10n = context.l10n;
    setState(() => _isLoading = true);

    try {
      final dateStr = AppDateUtils.dateToString(_selectedDate);
      await ref.read(sleepNotifierProvider.notifier).saveSleep(
        dateStr,
        isEarly,
      );

      if (mounted) {
        setState(() => _isLoading = false);
      }

      _showSuccess(l10n.recordSleepSaved);
      // 睡眠/饮水是单一判断，记完即完成 —— 直接关闭弹窗，
      // 不再跳转到下一个类型，减少一次多余操作
      if (mounted) _popSheet();
    } catch (e) {
      _showError(l10n.commonSaveFailed('$e'));
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ===================== 饮水记录 =====================
  Widget _buildWaterTop(ThemeData theme) {
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    final waterAsync = ref.watch(waterByDateProvider(dateStr));
    final isChecked = waterAsync.when(
      data: (record) => record?.isEnoughWater,
      loading: () => null,
      error: (_, __) => null,
    );

    return _buildQuestionTop(
      theme: theme,
      icon: isChecked == true
          ? Icons.check_circle_rounded
          : Icons.water_drop_rounded,
      iconColor: isChecked == true ? Colors.green : Colors.cyan,
      question: _waterQuestion(),
      isChecked: isChecked,
    );
  }

  Widget _buildWaterActions() {
    return _buildYesNoActions(
      isChecked: ref
          .watch(waterByDateProvider(AppDateUtils.dateToString(_selectedDate)))
          .valueOrNull
          ?.isEnoughWater,
      onYes: () => _saveWater(true),
      onNo: () => _saveWater(false),
    );
  }

  /// 睡眠/饮水共用的上半区：一个大图标 + 一句问句，垂直居中。
  Widget _buildQuestionTop({
    required ThemeData theme,
    required IconData icon,
    required Color iconColor,
    required String question,
    required bool? isChecked,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedSwitcher(
            duration: AnimationConfig.normal,
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Icon(
              icon,
              key: ValueKey('$icon-$isChecked'),
              size: 44,
              color: iconColor,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            question,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  /// 睡眠/饮水共用的底部按钮：是 / 否。
  Widget _buildYesNoActions({
    required bool? isChecked,
    required VoidCallback onYes,
    required VoidCallback onNo,
  }) {
    return Row(
      children: [
        Expanded(
          child: _buildYesNoButton(
            label: context.l10n.commonYes,
            icon: Icons.check_rounded,
            isSelected: isChecked == true,
            hasSelection: isChecked != null,
            color: Colors.green,
            onTap: onYes,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildYesNoButton(
            label: context.l10n.commonNo,
            icon: Icons.close_rounded,
            isSelected: isChecked == false,
            hasSelection: isChecked != null,
            color: Colors.red,
            onTap: onNo,
          ),
        ),
      ],
    );
  }

  Future<void> _saveWater(bool isEnough) async {
    if (_isLoading) return;
    final l10n = context.l10n;
    setState(() => _isLoading = true);

    try {
      final dateStr = AppDateUtils.dateToString(_selectedDate);
      await ref.read(waterNotifierProvider.notifier).saveWater(
        dateStr,
        isEnough,
      );

      if (mounted) {
        setState(() => _isLoading = false);
      }

      _showSuccess(l10n.recordWaterSaved);
      if (mounted) _popSheet();
    } catch (e) {
      _showError(l10n.commonSaveFailed('$e'));
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ===================== 通用组件 =====================
  Widget _buildSaveButton({
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: _isLoading ? null : onPressed,
        style: FilledButton.styleFrom(
          // 主行动按钮固定使用主题主色。
          // 之前用模块色，导致体重 Tab 是蓝按钮、饮食 Tab 是橙按钮、
          // 运动 Tab 是绿按钮 —— 同一个「保存」动作颜色随 Tab 变，
          // 而且和页面里其他紫色强调元素冲突。
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }

  Widget _buildImageButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    // 相机/相册入口从竖向大卡（图标 32 + 上下 24 内边距）改为一行按钮。
    // 两个大卡本身就有 150+ 高，是饮食/运动 Tab 撑高面板的主要原因；
    // 压成一行后固定高度的面板不会为了它变得过高。
    return Material(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: _isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildYesNoButton({
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
    bool hasSelection = false,
  }) {
    final theme = Theme.of(context);
    // 已有选择但本按钮未选中时，弱化显示，突出已选项
    final dimmed = hasSelection && !isSelected;

    final Color bgColor = isSelected ? color : Colors.transparent;
    final Color borderColor = isSelected
        ? color
        : dimmed
            ? theme.colorScheme.outlineVariant.withOpacity(0.5)
            : theme.colorScheme.outline;
    final Color fgColor = isSelected
        ? Colors.white
        : dimmed
            ? theme.colorScheme.onSurfaceVariant.withOpacity(0.5)
            : theme.colorScheme.onSurface;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: _isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: AnimationConfig.fast,
          height: double.infinity,
          decoration: BoxDecoration(
            border: Border.all(
              color: borderColor,
              width: isSelected ? 2.5 : 1,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: color.withOpacity(0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 图标 + 文字横排并居中，固定在 64 高里，
              // 不再因为垂直 padding 不足而让文字贴底
              Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedSwitcher(
                      duration: AnimationConfig.fast,
                      transitionBuilder: (child, animation) {
                        return ScaleTransition(scale: animation, child: child);
                      },
                      child: Icon(
                        icon,
                        key: ValueKey('$icon-$isSelected'),
                        size: 24,
                        color: fgColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                        color: fgColor,
                      ),
                    ),
                  ],
                ),
              ),
              // 选中标记
              if (isSelected)
                Positioned(
                  top: -6,
                  right: -6,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.15),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.check_circle, size: 20, color: color),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSuccess(String message) {
    HapticFeedback.mediumImpact();
    // 成功后清掉上一次的行内错误，避免旧错误一直挂在面板上
    if (mounted) setState(() => _errorMessage = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 8),
            Text(message),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _showError(String message) {
    HapticFeedback.heavyImpact();
    if (mounted) {
      setState(() => _errorMessage = message);
    }
  }
}

// ===================== 辅助组件 =====================

/// 饮食页的餐别选项。
///
/// 刻意做成「纯文字」，没有方框和边框：
/// 上方是模块切换，这里若再用一排带框的方块，
/// 两行会被读成两套 tab。选中项用橙色文字 + 极浅底表达。
class _MealTypeChip extends StatelessWidget {
  final MealType type;
  final bool isSelected;
  final VoidCallback onTap;

  const _MealTypeChip({
    required this.type,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = Colors.orange;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      // 餐别名在德语等语言里明显更长（Mittagessen / Abendessen），
      // 单行 + 固定字号会横向溢出并压到相邻选项上。
      // 用 Expanded 撑满格子宽度，FittedBox 再把长词整体缩小，
      // 行高与视觉保持不变。
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.10) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              type.label,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.labelLarge?.copyWith(
                fontSize: 13,
                height: 1.0,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                color: isSelected ? color : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeChip extends StatefulWidget {
  final QuickRecordType type;
  final bool isSelected;
  final bool isCompleted;
  final VoidCallback onTap;

  const _TypeChip({
    required this.type,
    required this.isSelected,
    required this.isCompleted,
    required this.onTap,
  });

  @override
  State<_TypeChip> createState() => _TypeChipState();
}

class _TypeChipState extends State<_TypeChip>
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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: AnimationConfig.springCurve),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final completed = widget.isCompleted;
    final selected = widget.isSelected;

    // 颜色逻辑：选中 > 默认。
    // 「已记录」不再整块染绿 —— 旧做法在五项都记录完时会变成
    // 五个彩色描边框挤在一起。现在已记录只体现在右上角的小勾上，
    // 底色保持中性，视觉更克制。
    final Color borderColor;
    final Color bgColor;
    if (selected) {
      borderColor = widget.type.color;
      bgColor = widget.type.color.withOpacity(0.2);
    } else {
      borderColor = Colors.transparent;
      bgColor = isDark
          ? theme.colorScheme.surfaceContainerHighest
          : theme.colorScheme.primaryContainer.withOpacity(0.25);
    }
    // 已记录但未选中时，图标用模块色点出「已有数据」，
    // 文字仍保持中性，避免整行过于抢眼
    final iconColor = selected
        ? widget.type.color
        : completed
            ? widget.type.color.withOpacity(0.85)
            : theme.colorScheme.onSurfaceVariant;
    final textColor = selected
        ? widget.type.color
        : theme.colorScheme.onSurfaceVariant;

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return child!;
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          // 用 FittedBox 包住整个内容，保证在任何栏宽 / 任何状态下
          // 图标与文字都完整落在框内，不会被边框裁切
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 图标 + 「已记录」角标。
                // 仅靠图标着色区分「已记录」太弱，用户一眼看不出
                // 哪些类型今天已经录过；角标只占角上一点，不改变底色。
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(widget.type.icon, size: 19, color: iconColor),
                    if (completed)
                      Positioned(
                        right: -5,
                        top: -4,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark
                                  ? theme.colorScheme.surfaceContainerHighest
                                  : theme.colorScheme.primaryContainer
                                      .withOpacity(0.25),
                              width: 1.2,
                            ),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 7,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  widget.type.label,
                  maxLines: 1,
                  softWrap: false,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 11,
                    letterSpacing: 0,
                    height: 1.0,
                    color: textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 日期切换箭头按钮
class _DateArrowButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  /// 头部行内使用的小尺寸（32×32），
  /// 避免左右箭头把这一行撑到 44 高。
  final bool compact;

  const _DateArrowButton({
    required this.icon,
    this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isEnabled = onTap != null;
    
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: compact ? 32 : 44,
          height: compact ? 32 : 44,
          decoration: BoxDecoration(
            color: isEnabled
                ? colorScheme.primary.withOpacity(0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(compact ? 8 : 12),
          ),
          child: Icon(
            icon,
            size: compact ? 20 : 28,
            color: isEnabled 
                ? colorScheme.primary 
                : colorScheme.onSurfaceVariant.withOpacity(0.3),
          ),
        ),
      ),
    );
  }
}

