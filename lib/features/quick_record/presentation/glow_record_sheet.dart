import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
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

/// 打开记录面板
///
/// 设计约定（来自产品核心）：所有记录都在**底部半屏**完成，
/// 手机上沿单手够不到；拍照是主路径，文字只是补录。
Future<void> showGlowRecordSheet(
  BuildContext context, {
  GlowRecordType initialType = GlowRecordType.meal,
  DateTime? initialDate,
}) {
  return showModalBottomSheet(
    context: context,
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

  const GlowRecordSheet({
    super.key,
    this.initialType = GlowRecordType.meal,
    this.initialDate,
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
  double _dragAccum = 0;

  // 文字补录
  final TextEditingController _noteController = TextEditingController();
  bool _textMode = false;

  // 面板自己的提示层。面板是盖在页面上的独立路由，页面 ScaffoldMessenger
  // 的提示条只会画在底下的页面上，被遮罩和面板挡住。
  final OverlayPortalController _toastPortal = OverlayPortalController();
  final GlobalKey<ScaffoldMessengerState> _toastMessengerKey =
      GlobalKey<ScaffoldMessengerState>(debugLabel: 'recordSheetToast');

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
    _mealType = MealUtils.getMealTypeByTime(DateTime.now());
    _toastPortal.show();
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

  /// 睡眠目标展示（HH:mm；00:xx 点明「次日凌晨」，与睡眠页同一套写法）
  String _sleepTargetLabel() {
    final hour = _sleepTargetHour.floor();
    final minute = ((_sleepTargetHour - hour) >= 0.5) ? 30 : 0;
    final time = '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
    if (hour != 0) return time;
    return '$time (${context.l10n.settingsAfterMidnight})';
  }

  /// 饮水目标展示（整升不带小数，如 1 L / 2 L）
  String _waterTargetLabel() {
    final liters = _waterTargetLiters;
    final compact = AppNumberFormat.compact(liters);
    return context.l10n.waterLiters(compact);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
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
      // 不写死 locale：传 null 时系统日期选择器使用 MaterialApp 的当前语言。
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = picked;
      // 餐别跟着日期重算：补录昨天早餐时不该沿用餐别
      _mealType = MealUtils.getMealTypeByTime(DateTime.now());
    });
    // 换日期后重新载入当天体重
    await _loadWeight();
  }

  /// 关掉面板，统一入口（带 canPop 保护）
  void _pop() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  // ---------------------------------------------------------------- 主路径

  /// 拍照即记录：拍完立刻保存，不再要求确认。
  Future<void> _captureAndSave() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    try {
      final XFile? shot = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      // 用户拒绝相机权限时 pickImage 会返回 null（不抛异常）。
      // 原实现直接 return，界面毫无反应 —— 用户以为没点中而反复点按。
      if (shot == null) {
        if (mounted) _toast(context.l10n.commonPhotoNotObtained);
        return;
      }
      if (!mounted) return;
      setState(() => _busy = true);
      await _saveMealPhoto(File(shot.path), fromCamera: true);
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.recordCameraFailed('$e'));
      }
    }
  }

  /// 从相册选一张，同样直接保存
  Future<void> _pickAndSave() async {
    if (_busy) return;
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() => _busy = true);
      await _saveMealPhoto(File(picked.path), fromCamera: false);
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  Future<void> _saveMealPhoto(File file, {required bool fromCamera}) async {
    final note = _noteController.text.trim();
    final notifier = ref.read(mealNotifierProvider.notifier);
    final dateStr = AppDateUtils.dateToString(_date);
    if (fromCamera) {
      await notifier.addMealFromCamera(
        file,
        mealType: _mealType,
        date: dateStr,
        note: note.isEmpty ? null : note,
      );
    } else {
      await notifier.addMealFromGallery(
        file,
        mealType: _mealType,
        date: dateStr,
        note: note.isEmpty ? null : note,
      );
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
          final value = double.tryParse(note.replaceAll(RegExp(r'[^0-9.]'), ''));
          if (value == null || value < 20 || value > 300) {
            _toast(context.l10n.recordWeightInvalid);
            if (mounted) setState(() => _busy = false);
            return;
          }
          await ref.read(weightNotifierProvider.notifier).saveWeight(dateStr, value);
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
    setState(() => _busy = true);
    try {
      await ref
          .read(weightNotifierProvider.notifier)
          .saveWeight(AppDateUtils.dateToString(_date), _weight);
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  /// 面板内的提示：画在面板之上，外观和页面上的提示条一致。
  /// 面板关闭时提示层随面板一起销毁，提示不会迟到地出现在页面上。
  void _toast(String message) {
    _toastMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: context.glowColors.ink,
      ),
    );
  }

  /// 提示层：铺满屏幕但完全透明，触摸全部穿透到下面的面板和遮罩。
  /// 只在面板打开期间存在。
  Widget _buildToastLayer(BuildContext context) {
    return IgnorePointer(
      child: ScaffoldMessenger(
        key: _toastMessengerKey,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: const SizedBox.expand(),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- 构建

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _toastPortal,
      overlayChildBuilder: _buildToastLayer,
      child: Padding(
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
              Padding(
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
            ],
          ),
        ),
      );
      }),
      ),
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
              GestureDetector(
                onTap: _pickDate,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _type == GlowRecordType.meal
                            ? context.l10n.recordMealDate(
                                AppDateUtils.formatFullDate(_date),
                                _mealType.label,
                              )
                            : AppDateUtils.formatFullDate(_date),
                        style: TextStyle(
                          fontFamily: GlowFonts.body,
                          fontSize: 12,
                          color: context.glowColors.inkTertiary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.expand_more_rounded,
                          size: 15, color: context.glowColors.inkTertiary),
                    ],
                  ),
                ),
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
          question: context.l10n.recordSleepQuestion,
          goodTitle: context.l10n.recordSleepGood,
          goodSub: context.l10n.recordSleepGoodSub(_sleepTargetLabel()),
          badTitle: context.l10n.recordSleepBad,
          badSub: context.l10n.recordSleepBadSub,
          onGood: () => _saveSleep(true),
          onBad: () => _saveSleep(false),
        );
      case GlowRecordType.water:
        return _buildChoiceEntry(
          question: context.l10n.recordWaterQuestion,
          goodTitle: context.l10n.recordWaterGood,
          goodSub: context.l10n.recordWaterGoodSub(_waterTargetLabel()),
          badTitle: context.l10n.recordWaterBad,
          badSub: context.l10n.recordWaterBadSub,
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

  Widget _buildMealTypeChips() {
    return Row(
      children: [
        for (final type in MealType.values)
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _mealType = type);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: EdgeInsets.only(
                  right: type == MealType.values.last ? 0 : 7,
                ),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: _mealType == type
                      ? GlowColors.coral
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
    final canDec = _weight > 20.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 18),
          decoration: BoxDecoration(
            color: context.glowColors.sunkener,
            borderRadius: BorderRadius.circular(GlowRadius.lg),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _WeightValueEditor(
                weight: _weight,
                loaded: _weightLoaded,
                onChanged: (v) => setState(() {
                  _weight = v;
                  // 首次调值即视为用户确认了这个数字：
                  // 之前是 '--'，用户按一下箭头才「激活」。
                  _weightLoaded = true;
                }),
              ),
            ],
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
        _SecondaryButton(
          icon: Icons.photo_library_outlined,
          label: context.l10n.recordPickFromGallery,
          onTap: _pickExercise,
        ),
      ],
    );
  }

  Future<void> _pickExercise() async {
    if (_busy) return;
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() => _busy = true);
      await ref.read(exerciseNotifierProvider.notifier).addExerciseFromGallery(
            File(picked.path),
            date: AppDateUtils.dateToString(_date),
          );
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  Future<void> _captureExercise() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    try {
      final XFile? shot = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      // 用户拒绝相机权限时 pickImage 会返回 null（不抛异常）。
      // 原实现直接 return，界面毫无反应 —— 用户以为没点中而反复点按。
      if (shot == null) {
        if (mounted) _toast(context.l10n.commonPhotoNotObtained);
        return;
      }
      if (!mounted) return;
      setState(() => _busy = true);
      await ref
          .read(exerciseNotifierProvider.notifier)
          .addExerciseFromCamera(
            File(shot.path),
            date: AppDateUtils.dateToString(_date),
          );
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.recordCameraFailed('$e'));
      }
    }
  }

  /// 睡眠 / 饮水：两个大按钮，点一下就保存
  Widget _buildChoiceEntry({
    required String question,
    required String goodTitle,
    required String goodSub,
    required String badTitle,
    required String badSub,
    required VoidCallback onGood,
    required VoidCallback onBad,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          question,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: context.glowColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: _busy ? null : onGood,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 24, horizontal: 22),
            decoration: BoxDecoration(
              gradient: GlowDecorations.warmGradient,
              borderRadius: BorderRadius.circular(GlowRadius.lg),
            ),
            child: Row(
              children: [
                Icon(Icons.dark_mode_outlined, size: 30, color: GlowColors.sleep),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goodTitle,
                        // 这张卡的底色是固定的暖色渐变（深浅色下都是奶油色），
                        // 所以文字用固定的深棕即可；写死 0xFF3F342C 在
                        // 深色模式下也没问题，但用 token 更一致。
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: GlowColors.inkOnWarm,
                        ),
                      ),
                      Text(
                        goodSub,
                        style: TextStyle(
                          fontSize: 11,
                          color: context.glowColors.inkOnWarm,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: _busy ? null : onBad,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 18, horizontal: 22),
            decoration: BoxDecoration(
              color: context.glowColors.sunken,
              borderRadius: BorderRadius.circular(GlowRadius.lg),
            ),
            child: Row(
              children: [
                Icon(Icons.dark_mode_outlined,
                    size: 24, color: context.glowColors.inkTertiary),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        badTitle,
                        // 这张卡的底色跟随主题（深色下是 sunken #2A2A2A），
                        // 原来的固定深棕在深色模式里对比度只有 1.2:1，
                        // 文字几乎看不见 —— 而它正是「睡得不好」这个主按钮。
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: context.glowColors.ink,
                        ),
                      ),
                      Text(
                        badSub,
                        style: TextStyle(
                          fontSize: 11,
                          color: context.glowColors.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            context.l10n.recordTapOnce,
            style: TextStyle(fontSize: 12, color: context.glowColors.inkTertiary),
          ),
        ),
      ],
    );
  }

  Future<void> _saveSleep(bool isEarly) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(sleepNotifierProvider.notifier)
          .saveSleep(AppDateUtils.dateToString(_date), isEarly);
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  Future<void> _saveWater(bool isEnough) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(waterNotifierProvider.notifier)
          .saveWater(AppDateUtils.dateToString(_date), isEnough);
      if (!mounted) return;
      _pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.commonSaveFailed('$e'));
      }
    }
  }

  /// 底部「记录到」一排，始终在拇指区
  Widget _buildTypeRow() {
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
            for (final type in GlowRecordType.values)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _type = type;
                      _textMode = false;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 170),
                    margin: EdgeInsets.only(
                      right: type == GlowRecordType.values.last ? 0 : 7,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: _type == type ? GlowColors.coral : context.glowColors.sunkener,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _iconFor(type),
                          size: 19,
                          color: _type == type
                              ? Colors.white
                              : _tintFor(type),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          type.label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: _type == type
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: _type == type
                                ? Colors.white
                                : context.glowColors.inkOnWarm,
                          ),
                        ),
                      ],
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
    return Semantics(
      button: true,
      label: context.l10n.recordClose,
      child: GestureDetector(
        onTap: onTap,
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
    return GestureDetector(
      onTap: busy ? null : onTap,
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          color: selected ? GlowColors.coralSoft : context.glowColors.sunken,
          borderRadius: BorderRadius.circular(GlowRadius.md),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18,
                color: selected ? GlowColors.coral : context.glowColors.inkOnWarm),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? GlowColors.coral : context.glowColors.inkOnWarm,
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
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: GlowColors.coral,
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
    );
  }
}

class _RoundStepButton extends StatelessWidget {
  final IconData icon;
  final bool filled;
  final VoidCallback? onTap;

  _RoundStepButton({
    required this.icon,
    required this.filled,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // 读屏用户拿不到图标含义，必须显式给标签
    final label = icon == Icons.add_rounded
        ? context.l10n.recordWeightIncreaseSemantic
        : context.l10n.recordWeightDecreaseSemantic;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: filled ? GlowColors.coral : context.glowColors.surface,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 22,
            color: filled ? Colors.white : context.glowColors.inkOnWarm,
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
  final double weight;
  final bool loaded;
  final ValueChanged<double> onChanged;

  const _WeightValueEditor({
    required this.weight,
    required this.loaded,
    required this.onChanged,
  });

  @override
  State<_WeightValueEditor> createState() => _WeightValueEditorState();
}

class _WeightValueEditorState extends State<_WeightValueEditor> {
  Timer? _timer;
  int _holdTicks = 0;
  /// 连续调整时的本地游标（见 _startHold 注释）
  late double _cursor;

  void _startHold(int direction) {
    HapticFeedback.selectionClick();
    _holdTicks = 0;
    _timer?.cancel();
    // 用本地游标累加，不能每次读 widget.weight ——
    // 父组件 rebuild 之前 widget.weight 还是旧值，
    // 连续触发时会反复算同一个数，看起来像「只动一步」。
    _cursor = widget.weight;
    _applyStep(direction, 0.1);
    _timer = Timer.periodic(const Duration(milliseconds: 80), (t) {
      _holdTicks++;
      // 按住越久步子越大：0.1 → 0.2 → 0.5 → 1.0
      final step = _holdTicks < 8
          ? 0.1
          : _holdTicks < 16
              ? 0.2
              : _holdTicks < 24
                  ? 0.5
                  : 1.0;
      _applyStep(direction, step);
    });
  }

  void _applyStep(int direction, double step) {
    final next =
        double.parse((_cursor + direction * step).toStringAsFixed(1));
    if (next >= 20 && next <= 300) {
      _cursor = next;
      widget.onChanged(next);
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
    // 2) 数字 + kg 也必须保持 LTR 阅读顺序。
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                // 小数符号跟随语言（德语 60,1 / 英语 60.1）；
                // 这里只用于显示，解析仍走 double。
                widget.loaded
                    ? AppNumberFormat.decimal1(widget.weight)
                    : '--',
                style: TextStyle(
                  fontFamily: GlowFonts.display,
                  fontSize: 46,
                  fontWeight: FontWeight.w600,
                  color: context.glowColors.ink,
                  height: 1.05,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'kg',
                style: TextStyle(
                  fontFamily: GlowFonts.body,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: GlowColors.success,
                ),
              ),
            ],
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
