import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/quick_record/presentation/fast_camera_page.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';
import 'package:glow_app/features/water/providers/water_provider.dart';

/// 记录类型
///
/// 顺序即底部「记录到」一排的显示顺序。
enum GlowRecordType {
  meal(Icons.restaurant_outlined, GlowColors.meal, GlowColors.mealSoft),
  weight(Icons.monitor_weight_outlined, GlowColors.weight,
      GlowColors.weightSoft),
  exercise(Icons.fitness_center_outlined, GlowColors.exercise,
      GlowColors.exerciseSoft),
  sleep(Icons.bedtime_outlined, GlowColors.sleep, GlowColors.sleepSoft),
  water(Icons.water_drop_outlined, GlowColors.water, GlowColors.waterSoft);

  final IconData icon;
  final Color color;
  final Color softColor;

  const GlowRecordType(this.icon, this.color, this.softColor);

  /// 当前语言下的模块名
  String get label {
    final l10n = AppLocales.current;
    switch (this) {
      case GlowRecordType.meal:
        return l10n.moduleMeal;
      case GlowRecordType.weight:
        return l10n.moduleWeight;
      case GlowRecordType.exercise:
        return l10n.moduleExercise;
      case GlowRecordType.sleep:
        return l10n.moduleSleep;
      case GlowRecordType.water:
        return l10n.moduleWater;
    }
  }
}

/// 底部类型 tab 的显示顺序，与首页 Today's log 的五行顺序一致
/// （体重 → 饮食 → 运动 → 睡眠 → 饮水）。enum 的声明顺序不改：
/// 其他地方依赖它做默认遍历。
const List<GlowRecordType> _kTypeTabOrder = [
  GlowRecordType.weight,
  GlowRecordType.meal,
  GlowRecordType.exercise,
  GlowRecordType.sleep,
  GlowRecordType.water,
];

/// 打开记录面板
///
/// 设计约定（来自产品核心）：所有记录都在**底部半屏**完成，
/// 手机上沿单手够不到；拍照是主路径，文字只是补录。
Future<void> showGlowRecordSheet(
  BuildContext context, {
  GlowRecordType initialType = GlowRecordType.meal,
  DateTime? initialDate,
  MealType? initialMealType,
  bool stayOpenForNext = false,
}) {
  return showModalBottomSheet(
    context: context,
    barrierLabel: context.l10n.sheetDismissLabel,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    // 背景必须压得住：首页的珊瑚色按钮和白色文字在 62% 遮罩下
    // 仍会透出来，和面板内容糊在一起。78% 才能让面板成为唯一焦点。
    barrierColor: const Color(0xC7000000),
    isDismissible: true,
    enableDrag: true,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    builder: (context) => GlowRecordSheet(
      initialType: initialType,
      initialDate: initialDate,
      initialMealType: initialMealType,
      stayOpenForNext: stayOpenForNext,
    ),
  );
}

/// 旧名字保留，避免一次性改到所有调用点。
Future<void> showQuickRecordSheet(
  BuildContext context, {
  dynamic initialType,
  DateTime? initialDate,
  bool autoFocusUnrecorded = false,
}) {
  final type = initialType?.toString().contains('meal') == true
      ? GlowRecordType.meal
      : _mapLegacyType(initialType);
  return showGlowRecordSheet(context, initialType: type, initialDate: initialDate);
}

GlowRecordType _mapLegacyType(dynamic legacy) {
  final name = legacy?.toString().split('.').last;
  switch (name) {
    case 'meal':
      return GlowRecordType.meal;
    case 'exercise':
      return GlowRecordType.exercise;
    case 'sleep':
      return GlowRecordType.sleep;
    case 'water':
      return GlowRecordType.water;
    default:
      return GlowRecordType.weight;
  }
}

/// 底部半屏记录面板
class GlowRecordSheet extends ConsumerStatefulWidget {
  final GlowRecordType initialType;
  final DateTime? initialDate;
  final MealType? initialMealType;

  /// 为 true 时，保存体重 / 睡眠 / 饮水后自动跳到当天下一项未记录模块，方便连记多项
  final bool stayOpenForNext;

  const GlowRecordSheet({
    super.key,
    this.initialType = GlowRecordType.meal,
    this.initialDate,
    this.initialMealType,
    this.stayOpenForNext = false,
  });

  @override
  ConsumerState<GlowRecordSheet> createState() => _GlowRecordSheetState();
}

class _GlowRecordSheetState extends ConsumerState<GlowRecordSheet> {
  final ImagePicker _picker = ImagePicker();

  late GlowRecordType _type;
  late DateTime _date;
  bool _busy = false;

  // 体重
  double _weight = 60.0;
  bool _weightLoaded = false;

  // 文字补录
  final TextEditingController _noteController = TextEditingController();
  bool _textMode = false;

  /// 用户是否主动点过底部的类型 tab 或餐别 chip。
  /// 连续补全模式下，主动选某项意味着「我只想记这一项」：保存后直接关闭面板，
  /// 不再擅自跳到下一项；只有顺着面板默认引导一路记下去时才自动跳转。
  bool _userPickedType = false;

  // 面板自己的提示条。
  //
  // 之前用 OverlayPortal + 内嵌 ScaffoldMessenger 把提示画在「屏幕底部」：
  // 面板是贴底的内容高 Column，屏幕底部正好是 5 个模块 tab，
  // 于是「已记录饮水」的黑条每次都会压住 tab 条（v13 截图）。
  // 现在改成面板内的内联胶囊，固定在面板顶部（grabber 下方、内容之上）：
  // 它在面板自己的布局流里，不可能盖住底部 tab，也不会多出一个路由层。
  String? _toastMessage;
  Timer? _toastTimer;
  /// 顶部提示条上的「撤销」回调；非空时提示条右侧多一个撤销按钮，停留更久。
  VoidCallback? _toastUndo;

  /// 顶部提示条上的第二动作（如「再记一项：运动」）。
  String? _toastActionLabel;
  VoidCallback? _toastAction;

  /// 餐别：按当前时间自动判定，用户可一键改
  late MealType _mealType;

  // 睡眠/饮水目标：跟随设置，用于选项副标题。
  // 默认值与 PreferencesService 保持一致，设置未加载完时不会闪错。
  double _sleepTargetHour = PreferencesService.defaultSleepTargetHour;
  double _waterTargetLiters = PreferencesService.defaultWaterTargetLiters;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _date = widget.initialDate ?? DateTime.now();
    _mealType = widget.initialMealType ?? MealUtils.getMealTypeByTime(DateTime.now());
    _loadWeight();
    _loadHabitTargets();
  }

  /// 读一次睡眠/饮水目标。
  ///
  /// 睡眠页和饮水页都按用户设置的目标判断达标，
  /// 记录面板也必须用同一个目标，否则同一个动作在两处是两套标准
  /// （设置 23:00 后，页面问「23:00 前睡了吗」，面板却写「午夜前」）。
  Future<void> _loadHabitTargets() async {
    await PreferencesService.instance.init();
    if (!mounted) return;
    setState(() {
      _sleepTargetHour = PreferencesService.instance.getSleepTargetHour();
      _waterTargetLiters = PreferencesService.instance.getWaterTargetLiters();
    });
  }

  /// 睡眠目标时刻（HH:mm，强制 LTR）；00:00 由调用方换成「午夜前入睡」整句
  String _sleepTimeLabel() {
    final hour = _sleepTargetHour.floor();
    final minute = ((_sleepTargetHour - hour) >= 0.5) ? 30 : 0;
    return ltrNumber('${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}');
  }

  /// 饮水目标展示（整升不带小数，如 1 L / 2 L）
  String _waterTargetLabel() {
    final liters = _waterTargetLiters;
    final compact = AppNumberFormat.compact(liters);
    return context.l10n.waterLiters(compact);
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _noteController.dispose();
    super.dispose();
  }

  void _clearToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    if (mounted) {
      setState(() {
        _toastMessage = null;
        _toastUndo = null;
        _toastActionLabel = null;
        _toastAction = null;
      });
    }
  }

  /// 当前显示的体重是否来自「沿用最近一次」，而不是所选日期当天的记录。
  /// 用于在面板上给一句来源提示，避免用户以为这是那天的真实数值。
  bool _weightIsCarriedOver = false;

  /// 载入体重初始值
  ///
  /// 必须先读**所选日期**当天的记录，读不到才回退到最近一次。
  /// 之前这里只读 latestWeightProvider，导致点 11月20日的历史记录
  /// 补录时，面板显示的是今天的最新体重（60.1 而非那天的 60.5）——
  /// 一保存就把真实数据覆盖掉了。
  Future<void> _loadWeight() async {
    try {
      final dateStr = AppDateUtils.dateToString(_date);
      final forDate = await ref.read(weightByDateProvider(dateStr).future);
      if (!mounted) return;
      if (forDate != null) {
        setState(() {
          _weight = forDate.weight.toDouble();
          _weightLoaded = true;
          _weightIsCarriedOver = false;
        });
        return;
      }
      // 该日期还没记录过，用最近一次作为起始值（方便微调）。
      // 但必须告诉用户这个数字不是当天的记录。
      final latest = await ref.read(latestWeightProvider.future);
      if (!mounted) return;
      setState(() {
        if (latest == null) {
          // 一条体重都没有：**不要**编造 60.0。
          //
          // 原来的实现填充 60.0 并把 _weightLoaded 置 true，
          // 新用户看到的就是一个「像真的」的数字，点保存直接
          // 写进一条假记录，污染趋势和「较上次」。这里保持未加载，
          // 编辑器会显示已有的 '--' 占位；用户第一次点 +/- 时
          // 才从 60.0 起步并把 loaded 置 true（见 onChanged）。
          _weight = 60.0;
          _weightLoaded = false;
          _weightIsCarriedOver = false;
        } else {
          _weight = latest.weight.toDouble();
          _weightLoaded = true;
          _weightIsCarriedOver = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _weightLoaded = true);
    }
  }

  /// 选择要记录的日期（支持补录）
  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 2),
      // 不允许选未来：记录是"已经发生过的事"
      lastDate: now,
      helpText: context.l10n.recordPickDate,
      // 不写死 locale：传 null 时系统日期选择器使用 MaterialApp 的当前语言。
    );
    if (picked == null || !mounted) return;
    await _setDate(picked);
  }

  /// 切换记录日期，并重新载入当天体重。
  ///
  /// 只改日期，不动用户已经选好的餐别：之前这里会用「此刻」的默认餐别
  /// 覆盖掉用户手选的 chip，补录昨天早餐时反而把早餐改成了夜宵。
  Future<void> _setDate(DateTime date) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final normalized = DateTime(date.year, date.month, date.day);
    if (normalized.isAfter(today)) return;
    setState(() => _date = normalized);
    await _loadWeight();
  }

  Future<void> _stepDate(int deltaDays) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(_date.year, _date.month, _date.day + deltaDays);
    if (target.isAfter(today)) return;
    HapticFeedback.selectionClick();
    await _setDate(target);
  }

  /// 关掉面板，统一入口（带 canPop 保护）
  void _pop() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  // ---------------------------------------------------------------- 主路径

  /// 拍照即记录：打开内置极速相机，快门按下立刻关闭面板并后台落盘。
  Future<void> _captureAndSave() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    final mealNotifier = ref.read(mealNotifierProvider.notifier);
    final exerciseNotifier = ref.read(exerciseNotifierProvider.notifier);
    final fastingNotifier = ref.read(fastingNotifierProvider.notifier);
    final prevFasting = ref.read(fastingNotifierProvider);
    final messenger = ScaffoldMessenger.maybeOf(
      Navigator.of(context, rootNavigator: false).context,
    ) ??
        ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final note = _noteController.text.trim();

    final outcome = await openFastCamera(
      context,
      initialMode: FastCameraMode.meal,
      initialMealType: _mealType,
      initialDate: _date,
      lockMode: true,
    );
    if (!mounted || outcome == null) return;

    if (outcome is FastCameraOpenSheetOutcome) {
      setState(() => _textMode = true);
      return;
    }

    _pop();
    await commitFastCameraOutcome(
      outcome,
      messenger: messenger,
      l10n: l10n,
      mealNotifier: mealNotifier,
      exerciseNotifier: exerciseNotifier,
      fastingNotifier: fastingNotifier,
      prevFasting: prevFasting,
      note: note.isEmpty ? null : note,
    );
  }

  /// 从相册选一张，走统一提交流程（带撤销、换餐别与断食提示）
  Future<void> _pickAndSave() async {
    if (_busy) return;
    final mealNotifier = ref.read(mealNotifierProvider.notifier);
    final exerciseNotifier = ref.read(exerciseNotifierProvider.notifier);
    final fastingNotifier = ref.read(fastingNotifierProvider.notifier);
    final prevFasting = ref.read(fastingNotifierProvider);
    final messenger = ScaffoldMessenger.maybeOf(
          Navigator.of(context, rootNavigator: false).context,
        ) ??
        ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final note = _noteController.text.trim();

    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      _pop();
      await commitFastCameraOutcome(
        FastCapturePhotoOutcome(
          file: File(picked.path),
          mode: FastCameraMode.meal,
          mealType: _mealType,
          date: _date,
          fromCamera: false,
        ),
        messenger: messenger,
        l10n: l10n,
        mealNotifier: mealNotifier,
        exerciseNotifier: exerciseNotifier,
        fastingNotifier: fastingNotifier,
        prevFasting: prevFasting,
        note: note.isEmpty ? null : note,
      );
    } catch (e) {
      if (mounted) {
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  /// 文字补录（次路径）：只是把备注留档，不承担主要记录职责
  Future<void> _saveText() async {
    if (_busy) return;
    final note = _noteController.text.trim();
    if (note.isEmpty) {
      _toast(context.l10n.recordNoteEmpty);
      return;
    }
    setState(() => _busy = true);
    try {
      final dateStr = AppDateUtils.dateToString(_date);
      switch (_type) {
        case GlowRecordType.meal:
          await ref.read(mealNotifierProvider.notifier).addMealByText(
                mealType: _mealType,
                note: note,
                date: dateStr,
              );
        case GlowRecordType.weight:
          final unit = ref.read(weightUnitProvider);
          final normalized = note.replaceAll(',', '.');
          final value = double.tryParse(normalized.replaceAll(RegExp(r'[^0-9.]'), ''));
          if (value == null || value < unit.minDisplay || value > unit.maxDisplay) {
            _toast(context.l10n.recordWeightInvalid);
            if (mounted) setState(() => _busy = false);
            return;
          }
          await ref.read(weightNotifierProvider.notifier).saveWeight(dateStr, unit.toKg(value));
        case GlowRecordType.exercise:
        case GlowRecordType.sleep:
        case GlowRecordType.water:
          _toast(context.l10n.recordTapOnly);
          break;
      }
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  Future<void> _saveWeight() async {
    if (_busy) return;
    // 没有加载到任何体重时，屏幕上是 '--'。
    // 这时保存等于把编造的 60.0 写成真实记录 —— 拦住并提示用户先调值。
    if (!_weightLoaded) {
      _toast(context.l10n.recordWeightAdjustFirst);
      return;
    }
    final dateStr = AppDateUtils.dateToString(_date);
    final notifier = ref.read(weightNotifierProvider.notifier);
    final previous = ref.read(weightByDateProvider(dateStr)).valueOrNull;
    setState(() => _busy = true);
    try {
      await notifier.saveWeight(dateStr, _weight);
      if (!mounted) return;
      _finishNonPhotoSave(
        context.l10n.recordWeightSaved,
        onUndo: () => notifier.restoreDate(dateStr, previous),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  /// 面板内的提示：显示在面板顶部（tab 条上方），几秒后自动消失。
  /// 面板关闭时定时器随 State 一起销毁，提示不会迟到地出现在页面上。
  ///
  /// 传了 [onUndo] 时提示条右侧带「撤销」按钮，并停留 10 秒（与全局撤销浮条一致）。
  void _toast(
    String message, {
    VoidCallback? onUndo,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    _toastTimer?.cancel();
    setState(() {
      _toastMessage = message;
      _toastUndo = onUndo;
      _toastActionLabel = onAction == null ? null : actionLabel;
      _toastAction = onAction;
    });
    // 与原来 SnackBar 默认时长一致：短句 4 秒；失败/错误文案带详情，多留 2 秒。
    final isError = message.contains('failed') ||
        message.contains('失败') ||
        message.contains('失敗') ||
        message.contains('فشل');
    final seconds =
        (onUndo != null || onAction != null) ? 10 : (isError ? 6 : 4);
    _toastTimer = Timer(Duration(seconds: seconds), () {
      if (mounted) {
        setState(() {
          _toastMessage = null;
          _toastUndo = null;
          _toastActionLabel = null;
          _toastAction = null;
        });
      }
    });
  }

  /// 内联提示条：在面板顶部、内容之上，不再压住底部的模块 tab 条。
  Widget _buildToastBanner(BuildContext context) {
    final message = _toastMessage;
    final undo = _toastUndo;
    final action = _toastAction;
    final actionLabel = _toastActionLabel;
    final c = context.glowColors;
    final fg = c.surface;
    final accent = Theme.of(context).brightness == Brightness.dark
        ? GlowColors.coralSoft
        : const Color(0xFFD9484E);
    final hasAction = undo != null || action != null;
    final actionStyle = TextButton.styleFrom(
      foregroundColor: accent,
      minimumSize: const Size(48, 40),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: message == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(
                GlowSpace.page,
                0,
                GlowSpace.page,
                8,
              ),
              child: Semantics(
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.ink,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            message,
                            textAlign: hasAction ? TextAlign.start : TextAlign.center,
                            style: TextStyle(
                              color: fg,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ),
                      if (action != null && actionLabel != null)
                        TextButton(
                          onPressed: () {
                            final fn = _toastAction;
                            _clearToast();
                            fn?.call();
                          },
                          style: actionStyle,
                          child: Text(
                            actionLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      if (undo != null)
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            final fn = _toastUndo;
                            _clearToast();
                            fn?.call();
                          },
                          style: actionStyle,
                          child: Text(context.l10n.commonUndo),
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  // ---------------------------------------------------------------- 构建

  @override
  Widget build(BuildContext context) {
    return Padding(
      // 键盘弹出时把面板整体抬起，避免输入框被挡
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Builder(builder: (context) {
        final c = context.glowColors;
        return Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(GlowRadius.sheet)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildGrabber(),
              // 内联提示条固定在面板顶部：tab 条在底部，提示不会遮住它。
              _buildToastBanner(context),
              // 大字号（2.0x）下内容会比屏幕还高：必须可滚动，
              // 否则面板顶到状态栏、底部说明句和「Log to」被屏幕边缘裁掉。
              Flexible(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      GlowSpace.page, 0, GlowSpace.page, GlowSpace.page,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(),
                        const SizedBox(height: GlowSpace.gap),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: _buildBody(),
                        ),
                        // 键盘弹起时不再渲染「记录到」：
                        // 它在文字输入时既用不上，又会被键盘顶出屏幕，
                        // 反而把面板撑得更高。
                        if (MediaQuery.of(context).viewInsets.bottom == 0) ...[
                          const SizedBox(height: GlowSpace.gap),
                          _buildTypeRow(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      }),
    );
  }

  Widget _buildGrabber() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          width: 38,
          height: 4,
          decoration: BoxDecoration(
            color: context.glowColors.hairline,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _type == GlowRecordType.meal
                    ? context.l10n.recordTitleMeal
                    : context.l10n.recordTitleOther(_type.label),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: context.glowColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              // 日期可点：不提供入口的话，用户无法补录昨天/更早的记录。
              // 热区至少 48dp 高、覆盖整行宽度（原先是 12sp 文字 + 15px 图标，
              // 实测只有约 91×21dp，拇指很难点中）。
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _DateStepButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: context.l10n.recordPrevDay,
                    onTap: () => _stepDate(-1),
                  ),
                  Flexible(
                    child: Semantics(
                      button: true,
                      label: _type == GlowRecordType.meal
                          ? context.l10n.recordMealDate(
                              AppDateUtils.formatFullDate(_date),
                              _mealType.label,
                            )
                          : AppDateUtils.formatFullDate(_date),
                      onTap: _pickDate,
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: _pickDate,
                        behavior: HitTestBehavior.opaque,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _type == GlowRecordType.meal
                                      ? context.l10n.recordMealDate(
                                          AppDateUtils.formatFullDate(_date),
                                          _mealType.label,
                                        )
                                      : AppDateUtils.formatFullDate(_date),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: GlowFonts.body,
                                    fontSize: 12,
                                    color: context.glowColors.inkSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(Icons.expand_more_rounded,
                                  size: 15,
                                  color: context.glowColors.inkSecondary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  _DateStepButton(
                    icon: Icons.chevron_right_rounded,
                    tooltip: context.l10n.recordNextDay,
                    onTap: AppDateUtils.dateToString(_date) ==
                            AppDateUtils.today
                        ? null
                        : () => _stepDate(1),
                  ),
                ],
              ),
            ],
          ),
        ),
        _CircleIconButton(
          icon: Icons.close_rounded,
          onTap: _pop,
        ),
      ],
    );
  }

  Widget _buildBody() {
    switch (_type) {
      case GlowRecordType.meal:
        // 始终走 _buildMealCapture：文字补记在它内部展开，
        // 拍照主路径不会被顶掉。
        return _buildMealCapture();
      case GlowRecordType.weight:
        return _buildWeightEntry();
      case GlowRecordType.sleep:
        return _buildChoiceEntry(
          icon: Icons.bedtime_outlined,
          accentColor: GlowColors.sleep,
          question: context.l10n.recordSleepQuestion,
          goodTitle: context.l10n.recordSleepGood,
          goodSub: _sleepTargetHour == 0
              ? context.l10n.settingsBeforeMidnight
              : context.l10n.recordSleepGoodSub(_sleepTimeLabel()),
          badTitle: context.l10n.recordSleepBad,
          badSub: context.l10n.recordSleepBadSub,
          recordedValue: _recordedSleepValue(),
          onGood: () => _saveSleep(true),
          onBad: () => _saveSleep(false),
        );
      case GlowRecordType.water:
        return _buildChoiceEntry(
          icon: Icons.water_drop_outlined,
          accentColor: GlowColors.water,
          question: context.l10n.recordWaterQuestion,
          goodTitle: context.l10n.recordWaterGood,
          goodSub: context.l10n.recordWaterGoodSub(_waterTargetLabel()),
          badTitle: context.l10n.recordWaterBad,
          badSub: context.l10n.recordWaterBadSub,
          recordedValue: _recordedWaterValue(),
          onGood: () => _saveWater(true),
          onBad: () => _saveWater(false),
        );
      case GlowRecordType.exercise:
        return _buildExerciseCapture();
    }
  }

  /// 饮食主路径：一个巨大的拍照按钮
  Widget _buildMealCapture() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 主路径始终在：即使切到文字补记，拍照按钮也不消失。
        // 键盘弹起时把它压扁，否则整个面板会被顶到屏幕上半部，
        // 而记录应该始终留在拇指区。
        _BigCaptureButton(
          busy: _busy,
          compact:
              _textMode && MediaQuery.of(context).viewInsets.bottom > 0,
          label: context.l10n.recordCapture,
          sub: context.l10n.recordMealCaptureSub,
          onTap: _captureAndSave,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SecondaryButton(
                icon: Icons.photo_library_outlined,
                label: context.l10n.recordGallery,
                onTap: _busy ? null : _pickAndSave,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SecondaryButton(
                icon: Icons.edit_note_rounded,
                label: context.l10n.recordTextMode,
                selected: _textMode,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _textMode = !_textMode);
                },
              ),
            ),
          ],
        ),
        // 文字补记展开在按钮下方，不顶掉上面的拍照入口
        if (_textMode) ...[
          const SizedBox(height: 10),
          _buildTextEntry(),
        ],
        // 文字态且键盘弹起时，餐别这排也一起收起：
        // 空间要留给输入框，餐别可等键盘收起后再调。
        //
        // 不再按「当前餐别是零嘴/饮料」隐藏这一排：
        // 21:30–03:59 自动判定就是 Snack，那正是「深夜想吃晚饭」的人
        // 最需要改餐别的时候，藏起来等于不给改。
        if (!(_textMode && MediaQuery.of(context).viewInsets.bottom > 0))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _buildMealTypeChips(),
          ),
      ],
    );
  }

  void _selectType(GlowRecordType type) {
    HapticFeedback.selectionClick();
    setState(() {
      // 只有切到别的类型才算「主动选」；点当前 tab 是确认引导
      _userPickedType = type != _type || _userPickedType;
      _type = type;
      _textMode = false;
    });
  }

  void _selectMealType(MealType type) {
    HapticFeedback.selectionClick();
    setState(() {
      _mealType = type;
      // 用户亲手选了餐别 → 记完这一项就关面板，不自动跳下一项
      _userPickedType = true;
    });
  }

  Widget _buildMealTypeChips() {
    return Row(
      children: [
        for (final type in MealType.values)
          Expanded(
            child: Semantics(
              button: true,
              selected: _mealType == type,
              label: type.label,
              onTap: () => _selectMealType(type),
              excludeSemantics: true,
              child: GestureDetector(
              onTap: () => _selectMealType(type),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: EdgeInsetsDirectional.only(
                  end: type == MealType.values.last ? 0 : 7,
                ),
                // 视觉仍是 36dp 左右的胶囊，但热区撑到 48dp（a11y 触控最小尺寸）
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: _mealType == type
                      ? GlowColors.coralText
                      : context.glowColors.sunken,
                  borderRadius: BorderRadius.circular(11),
                ),
                // 餐别名在德语等语言里更长（Mittagessen / Abendessen），
                // 固定字号会横向溢出压到相邻选项；FittedBox 让长词缩小。
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      type.label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _mealType == type
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: _mealType == type
                            ? Colors.white
                            : context.glowColors.inkOnWarm,
                      ),
                    ),
                  ),
                ),
              ),
              ),
            ),
          ),
      ],
    );
  }

  /// 文字补录：小输入框 + 保存
  Widget _buildTextEntry() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _noteController,
          autofocus: true,
          // 单行：多行会把面板撑高，键盘再一顶就吃掉整个屏幕
          maxLines: 1,
          minLines: 1,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _saveText(),
          style: TextStyle(fontSize: 15, color: context.glowColors.ink),
          decoration: InputDecoration(
            hintText: _type == GlowRecordType.meal
                ? context.l10n.recordTextHintMeal
                : context.l10n.recordTextHintOther,
            hintStyle: TextStyle(color: context.glowColors.inkTertiary),
            filled: true,
            // 输入框底色跟随主题：深色模式下白底会非常刺眼
            fillColor: context.glowColors.sunken,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(GlowRadius.md),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
        const SizedBox(height: 8),
        // 保存按钮压扁：文字态的完整流程就是「打字 → 回车/点保存」，
        // 不需要主路径那样的大按钮。
        SizedBox(
          height: 46,
          child: _BigSaveButton(
            label: context.l10n.recordSave,
            busy: _busy,
            onTap: _saveText,
          ),
        ),
      ],
    );
  }

  Widget _buildWeightEntry() {
    final unit = ref.watch(weightUnitProvider);
    final coarse = unit.coarseStep;
    final fine = unit.fineStep;
    final coarseLabel = AppNumberFormat.compact(coarse);
    final fineLabel = AppNumberFormat.compact(fine);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
          decoration: BoxDecoration(
            color: context.glowColors.sunkener,
            borderRadius: BorderRadius.circular(GlowRadius.lg),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _WeightValueEditor(
                      weightKg: _weight,
                      unit: unit,
                      loaded: _weightLoaded,
                      onChanged: (vKg) => setState(() {
                        _weight = vKg;
                        // 首次调值即视为用户确认了这个数字：
                        // 之前是 '--'，用户按一下箭头才「激活」。
                        _weightLoaded = true;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _WeightQuickDeltaChip(
                      label: '−$coarseLabel',
                      onTap: () => _stepWeightDisplay(-coarse, unit),
                    ),
                    const SizedBox(width: 8),
                    _WeightQuickDeltaChip(
                      label: '−$fineLabel',
                      onTap: () => _stepWeightDisplay(-fine, unit),
                    ),
                    const SizedBox(width: 8),
                    _WeightQuickDeltaChip(
                      label: '+$fineLabel',
                      onTap: () => _stepWeightDisplay(fine, unit),
                    ),
                    const SizedBox(width: 8),
                    _WeightQuickDeltaChip(
                      label: '+$coarseLabel',
                      onTap: () => _stepWeightDisplay(coarse, unit),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 一条体重都没有时，屏幕上是 '--'：明确告诉用户「先调一下」，
        // 而不是让他对着占位符猜为什么保存没反应。
        if (!_weightLoaded) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 2, right: 2),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 14, color: context.glowColors.inkTertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.l10n.recordNoWeightYet,
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 12,
                      height: 1.4,
                      color: context.glowColors.inkTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_weightIsCarriedOver) ...[
          // 所选日期没有记录：当前数字是沿用最近一次的。
          // 不提示的话，用户点开历史日期会以为这就是那天记的，
          // 直接保存就会把今天的体重写进过去。
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 2, right: 2),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 14, color: context.glowColors.inkTertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.l10n.recordCarriedOverHint,
                    style: TextStyle(
                      fontFamily: GlowFonts.body,
                      fontSize: 12,
                      height: 1.4,
                      color: context.glowColors.inkTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        _BigSaveButton(
            label: context.l10n.recordSave, busy: _busy, onTap: _saveWeight),
      ],
    );
  }

  void _stepWeightDisplay(double deltaDisplay, WeightUnit unit) {
    final currentDisplay = unit.fromKg(_weight);
    final nextDisplay =
        double.parse((currentDisplay + deltaDisplay).toStringAsFixed(1));
    if (nextDisplay >= unit.minDisplay && nextDisplay <= unit.maxDisplay) {
      HapticFeedback.selectionClick();
      setState(() {
        _weight = unit.toKg(nextDisplay);
        _weightLoaded = true;
      });
    }
  }

  Widget _buildExerciseCapture() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BigCaptureButton(
          busy: _busy,
          label: context.l10n.recordCapture,
          sub: context.l10n.recordExerciseCaptureSub,
          onTap: _captureExercise,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            // 主次分明：无图打卡是常用主操作（flex 2），相册选图是次操作（flex 1）
            Expanded(
              child: _SecondaryButton(
                icon: Icons.photo_library_outlined,
                label: context.l10n.recordGallery,
                onTap: _busy ? null : _pickExercise,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: _SecondaryButton(
                icon: Icons.check_rounded,
                label: context.l10n.exerciseCheckIn,
                onTap: _busy ? null : _checkInExercise,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _checkInExercise() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    final dateStr = AppDateUtils.dateToString(_date);
    final notifier = ref.read(exerciseNotifierProvider.notifier);
    setState(() => _busy = true);
    try {
      final created = await notifier.addExerciseCheckIn(date: dateStr);
      if (!mounted) return;
      _finishNonPhotoSave(
        context.l10n.recordExerciseSaved,
        onUndo: () => notifier.deleteExercise(created.id),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  Future<void> _pickExercise() async {
    if (_busy) return;
    final mealNotifier = ref.read(mealNotifierProvider.notifier);
    final exerciseNotifier = ref.read(exerciseNotifierProvider.notifier);
    final fastingNotifier = ref.read(fastingNotifierProvider.notifier);
    final prevFasting = ref.read(fastingNotifierProvider);
    final messenger = ScaffoldMessenger.maybeOf(
          Navigator.of(context, rootNavigator: false).context,
        ) ??
        ScaffoldMessenger.of(context);
    final l10n = context.l10n;

    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      _pop();
      await commitFastCameraOutcome(
        FastCapturePhotoOutcome(
          file: File(picked.path),
          mode: FastCameraMode.exercise,
          mealType: _mealType,
          date: _date,
          fromCamera: false,
        ),
        messenger: messenger,
        l10n: l10n,
        mealNotifier: mealNotifier,
        exerciseNotifier: exerciseNotifier,
        fastingNotifier: fastingNotifier,
        prevFasting: prevFasting,
      );
    } catch (e) {
      if (mounted) {
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  Future<void> _captureExercise() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    final mealNotifier = ref.read(mealNotifierProvider.notifier);
    final exerciseNotifier = ref.read(exerciseNotifierProvider.notifier);
    final fastingNotifier = ref.read(fastingNotifierProvider.notifier);
    final prevFasting = ref.read(fastingNotifierProvider);
    final messenger = ScaffoldMessenger.maybeOf(
      Navigator.of(context, rootNavigator: false).context,
    ) ??
        ScaffoldMessenger.of(context);
    final l10n = context.l10n;

    final outcome = await openFastCamera(
      context,
      initialMode: FastCameraMode.exercise,
      initialDate: _date,
      lockMode: true,
    );
    if (!mounted || outcome == null) return;
    if (outcome is FastCameraOpenSheetOutcome) return;

    _pop();
    await commitFastCameraOutcome(
      outcome,
      messenger: messenger,
      l10n: l10n,
      mealNotifier: mealNotifier,
      exerciseNotifier: exerciseNotifier,
      fastingNotifier: fastingNotifier,
      prevFasting: prevFasting,
    );
  }

  /// 所选日期当天的睡眠记录（是否早睡）；null = 未记录
  bool? _recordedSleepValue() {
    final dateStr = AppDateUtils.dateToString(_date);
    if (dateStr == AppDateUtils.today) {
      final r = ref.watch(sleepNotifierProvider).valueOrNull;
      return r == null ? null : r.isEarlySleep;
    }
    return ref.watch(sleepByDateProvider(dateStr)).valueOrNull?.isEarlySleep;
  }

  /// 所选日期当天的饮水记录（是否达标）；null = 未记录
  bool? _recordedWaterValue() {
    final dateStr = AppDateUtils.dateToString(_date);
    if (dateStr == AppDateUtils.today) {
      final r = ref.watch(waterNotifierProvider).valueOrNull;
      return r == null ? null : r.isEnoughWater;
    }
    return ref.watch(waterByDateProvider(dateStr)).valueOrNull?.isEnoughWater;
  }

  /// 睡眠 / 饮水：两个大按钮，点一下就保存
  Widget _buildChoiceEntry({
    required IconData icon,
    required Color accentColor,
    required String question,
    required String goodTitle,
    required String goodSub,
    required String badTitle,
    required String badSub,
    bool? recordedValue,
    required VoidCallback onGood,
    required VoidCallback onBad,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.glowColors;
    final goodTitleColor = isDark ? c.ink : GlowColors.inkOnWarm;
    final goodSubColor = isDark ? c.inkSecondary : GlowColors.inkOnWarm;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          question,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 10),
        Semantics(
          button: true,
          enabled: !_busy,
          label: _joinTitleSub(context, goodTitle, goodSub),
          onTap: _busy ? null : onGood,
          excludeSemantics: true,
          child: GlowPressable(
          enabled: !_busy,
          onTap: onGood,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 22),
            decoration: BoxDecoration(
              gradient: isDark ? null : GlowDecorations.warmGradient,
              color: isDark ? accentColor.withValues(alpha: 0.18) : null,
              border: isDark
                  ? Border.all(color: accentColor.withValues(alpha: 0.38))
                  : null,
              borderRadius: BorderRadius.circular(GlowRadius.lg),
            ),
            child: Row(
              children: [
                Icon(icon, size: 30, color: accentColor),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goodTitle,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: goodTitleColor,
                        ),
                      ),
                      Text(
                        goodSub,
                        style: TextStyle(
                          fontSize: 11,
                          color: goodSubColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (recordedValue == true)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded,
                            size: 18, color: accentColor),
                        const SizedBox(width: 4),
                        Text(
                          context.l10n.commonDone,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: accentColor,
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
        const SizedBox(height: 10),
        Semantics(
          button: true,
          enabled: !_busy,
          label: _joinTitleSub(context, badTitle, badSub),
          onTap: _busy ? null : onBad,
          excludeSemantics: true,
          child: GlowPressable(
          enabled: !_busy,
          onTap: onBad,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 22),
            decoration: BoxDecoration(
              color: c.sunken,
              borderRadius: BorderRadius.circular(GlowRadius.lg),
            ),
            child: Row(
              children: [
                Icon(icon, size: 24,
                    color: recordedValue == false ? accentColor : c.inkTertiary),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        badTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        badSub,
                        style: TextStyle(
                          fontSize: 11,
                          color: c.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (recordedValue == false)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded,
                            size: 18, color: accentColor),
                        const SizedBox(width: 4),
                        Text(
                          context.l10n.commonDone,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: accentColor,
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
        const SizedBox(height: 10),
        Center(
          child: Text(
            context.l10n.recordTapOnce,
            style: TextStyle(fontSize: 12, color: c.inkTertiary),
          ),
        ),
      ],
    );
  }

  Future<void> _saveSleep(bool isEarly) async {
    if (_busy) return;
    final dateStr = AppDateUtils.dateToString(_date);
    final notifier = ref.read(sleepNotifierProvider.notifier);
    final previous = ref.read(sleepByDateProvider(dateStr)).valueOrNull;
    setState(() => _busy = true);
    try {
      await notifier.saveSleep(dateStr, isEarly);
      if (!mounted) return;
      _finishNonPhotoSave(
        context.l10n.recordSleepSaved,
        onUndo: () => notifier.restoreDate(dateStr, previous),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  Future<void> _saveWater(bool isEnough) async {
    if (_busy) return;
    final dateStr = AppDateUtils.dateToString(_date);
    final notifier = ref.read(waterNotifierProvider.notifier);
    final previous = ref.read(waterByDateProvider(dateStr)).valueOrNull;
    setState(() => _busy = true);
    try {
      await notifier.saveWater(dateStr, isEnough);
      if (!mounted) return;
      _finishNonPhotoSave(
        context.l10n.recordWaterSaved,
        onUndo: () => notifier.restoreDate(dateStr, previous),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  /// 保存后的去向。
  ///
  /// 连续记录模式（stayOpenForNext）**不再擅自跳到下一项**：保存后留在当前项，
  /// 顶部提示条给出「撤销」和「再记一项：X」两个按钮，由用户决定下一步。
  /// 之前自动跳到 Exercise 页，用户以为没保存成功、顺手点了 Workout check-in，
  /// 就凭空多记了一笔运动（newbie-04）。
  /// 非连续模式、或用户主动选了类型：关闭面板，并用全局撤销浮条兜底误触。
  void _finishNonPhotoSave(String savedMessage, {VoidCallback? onUndo}) {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    void popWithUndo() {
      _pop();
      if (onUndo != null && messenger != null && messenger.mounted) {
        showUndoSnackBarWithMessenger(
          messenger,
          l10n: l10n,
          message: savedMessage,
          onUndo: onUndo,
        );
      }
    }

    if (!widget.stayOpenForNext || _userPickedType) {
      popWithUndo();
      return;
    }
    final next = _nextUnrecordedTypeAfter(_type);
    if (next == null) {
      popWithUndo();
      return;
    }
    setState(() => _busy = false);
    _toast(
      savedMessage,
      onUndo: onUndo,
      actionLabel: l10n.recordLogNext(next.label),
      onAction: () {
        HapticFeedback.selectionClick();
        setState(() {
          _type = next;
          _textMode = false;
          _userPickedType = false;
          _busy = false;
        });
        _loadWeight();
      },
    );
  }

  Set<GlowRecordType> _recordedTypesForDate() {
    final dateStr = AppDateUtils.dateToString(_date);
    final isToday = dateStr == AppDateUtils.today;
    if (isToday) {
      return {
        if (ref.watch(todayWeightProvider).valueOrNull != null)
          GlowRecordType.weight,
        if ((ref.watch(mealNotifierProvider).valueOrNull ?? const []).isNotEmpty)
          GlowRecordType.meal,
        if ((ref.watch(exerciseNotifierProvider).valueOrNull ?? const [])
            .isNotEmpty)
          GlowRecordType.exercise,
        if (ref.watch(sleepNotifierProvider).valueOrNull != null)
          GlowRecordType.sleep,
        if (ref.watch(waterNotifierProvider).valueOrNull != null)
          GlowRecordType.water,
      };
    }
    return {
      if (ref.watch(weightByDateProvider(dateStr)).valueOrNull != null)
        GlowRecordType.weight,
      if ((ref.watch(mealsByDateProvider(dateStr)).valueOrNull ?? const [])
          .isNotEmpty)
        GlowRecordType.meal,
      if ((ref.watch(exercisesByDateProvider(dateStr)).valueOrNull ?? const [])
          .isNotEmpty)
        GlowRecordType.exercise,
      if (ref.watch(sleepByDateProvider(dateStr)).valueOrNull != null)
        GlowRecordType.sleep,
      if (ref.watch(waterByDateProvider(dateStr)).valueOrNull != null)
        GlowRecordType.water,
    };
  }

  GlowRecordType? _nextUnrecordedTypeAfter(GlowRecordType current) {
    final dateStr = AppDateUtils.dateToString(_date);
    final isToday = dateStr == AppDateUtils.today;
    bool isRecorded(GlowRecordType t) {
      if (isToday) {
        switch (t) {
          case GlowRecordType.weight:
            return ref.read(todayWeightProvider).valueOrNull != null;
          case GlowRecordType.meal:
            return (ref.read(mealNotifierProvider).valueOrNull ?? const [])
                .isNotEmpty;
          case GlowRecordType.exercise:
            return (ref.read(exerciseNotifierProvider).valueOrNull ?? const [])
                .isNotEmpty;
          case GlowRecordType.sleep:
            return ref.read(sleepNotifierProvider).valueOrNull != null;
          case GlowRecordType.water:
            return ref.read(waterNotifierProvider).valueOrNull != null;
        }
      }
      switch (t) {
        case GlowRecordType.weight:
          return ref.read(weightByDateProvider(dateStr)).valueOrNull != null;
        case GlowRecordType.meal:
          return (ref.read(mealsByDateProvider(dateStr)).valueOrNull ?? const [])
              .isNotEmpty;
        case GlowRecordType.exercise:
          return (ref.read(exercisesByDateProvider(dateStr)).valueOrNull ??
                  const [])
              .isNotEmpty;
        case GlowRecordType.sleep:
          return ref.read(sleepByDateProvider(dateStr)).valueOrNull != null;
        case GlowRecordType.water:
          return ref.read(waterByDateProvider(dateStr)).valueOrNull != null;
      }
    }

    for (var step = 1; step < _kTypeTabOrder.length; step++) {
      final candidate =
          _kTypeTabOrder[(_kTypeTabOrder.indexOf(current) + step) % _kTypeTabOrder.length];
      if (!isRecorded(candidate)) return candidate;
    }
    return null;
  }

  /// 底部「记录到」一排，始终在拇指区
  Widget _buildTypeRow() {
    final recorded = _recordedTypesForDate();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2, bottom: 7),
          child: Text(
            context.l10n.recordToLabel,
            style: TextStyle(fontSize: 11, color: context.glowColors.inkTertiary),
          ),
        ),
        Row(
          children: [
            for (final type in _kTypeTabOrder)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _type == type,
                  label: recorded.contains(type)
                      ? '${type.label}, ${context.l10n.commonDone}'
                      : type.label,
                  onTap: () => _selectType(type),
                  excludeSemantics: true,
                  child: GestureDetector(
                  onTap: () => _selectType(type),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 170),
                    constraints: const BoxConstraints(minHeight: 48),
                    margin: EdgeInsetsDirectional.only(
                      end: type == _kTypeTabOrder.last ? 0 : 7,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: _type == type ? GlowColors.coralText : context.glowColors.sunkener,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  _iconFor(type),
                                  size: 22,
                                  color: _type == type
                                      ? Colors.white
                                      : _tintFor(type),
                                ),
                                // 已记录角标：6px 小圆点看不见，换成 14px 对勾徽标
                                if (recorded.contains(type))
                                  PositionedDirectional(
                                    top: -6,
                                    end: -8,
                                    child: Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: _type == type
                                            ? Colors.white
                                            : GlowColors.success,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.check_rounded,
                                        size: 10,
                                        color: _type == type
                                            ? GlowColors.success
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            // 5 个等分列很窄：大字号下直接折行会把 "Exercise" 断成
                            // "Exerci / se"。单行 + 放不下时等比缩小，至少完整可读。
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  type.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: _type == type
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: _type == type
                                        ? Colors.white
                                        : context.glowColors.inkOnWarm,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  IconData _iconFor(GlowRecordType type) {
    switch (type) {
      case GlowRecordType.weight:
        return Icons.monitor_weight_outlined;
      case GlowRecordType.meal:
        return Icons.restaurant_outlined;
      case GlowRecordType.exercise:
        return Icons.fitness_center_outlined;
      case GlowRecordType.sleep:
        return Icons.bedtime_outlined;
      case GlowRecordType.water:
        return Icons.water_drop_outlined;
    }
  }

  Color _tintFor(GlowRecordType type) {
    switch (type) {
      case GlowRecordType.weight:
        return GlowColors.weight;
      case GlowRecordType.meal:
        return GlowColors.meal;
      case GlowRecordType.exercise:
        return GlowColors.exercise;
      case GlowRecordType.sleep:
        return GlowColors.sleep;
      case GlowRecordType.water:
        return GlowColors.water;
    }
  }
}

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
    return GlowPressable(
      enabled: onTap != null,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minHeight: 48),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? GlowColors.coralSoft : context.glowColors.sunken,
          borderRadius: BorderRadius.circular(GlowRadius.md),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18,
                color: selected ? GlowColors.coralText : context.glowColors.inkOnWarm),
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
                    color: selected ? GlowColors.coralText : context.glowColors.inkOnWarm,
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
          icon: Icons.keyboard_arrow_left_rounded,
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
                      style: const TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: GlowColors.success,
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
                      style: const TextStyle(
                        fontFamily: GlowFonts.body,
                        fontSize: 10,
                        color: GlowColors.inkTertiary,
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
          icon: Icons.keyboard_arrow_right_rounded,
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
    final label = icon == Icons.keyboard_arrow_right_rounded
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
