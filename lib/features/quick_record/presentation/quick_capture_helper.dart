import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/data/models/exercise_record.dart';
import 'package:glow_app/data/models/meal_record.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/fasting/logic/fasting_calculator.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/quick_record/presentation/fast_camera_page.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';
import 'package:glow_app/l10n/app_localizations.dart';

/// 极速拍照主路径：打开内置取景器 → 快门即返回 → 乐观上屏 + 自动结束断食 + 缩略图浮条
Future<void> launchFastCaptureAndSave(
  BuildContext context,
  WidgetRef ref, {
  FastCameraMode initialMode = FastCameraMode.meal,
  MealType? initialMealType,
  DateTime? initialDate,
  bool lockMode = false,
}) async {
  final mealNotifier = ref.read(mealNotifierProvider.notifier);
  final exerciseNotifier = ref.read(exerciseNotifierProvider.notifier);
  final fastingNotifier = ref.read(fastingNotifierProvider.notifier);
  final prevFasting = ref.read(fastingNotifierProvider);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;

  final outcome = await openFastCamera(
    context,
    initialMode: initialMode,
    initialMealType: initialMealType,
    initialDate: initialDate,
    lockMode: lockMode,
  );
  if (outcome == null) return;

  switch (outcome) {
    case FastCameraOpenSheetOutcome(:final mode, :final mealType, :final date):
      if (!context.mounted) return;
      await showGlowRecordSheet(
        context,
        initialType: mode == FastCameraMode.meal
            ? GlowRecordType.meal
            : GlowRecordType.exercise,
        initialDate: date,
        initialMealType: mealType,
      );
      return;

    case FastCameraExerciseCheckInOutcome():
    case FastCapturePhotoOutcome():
      await commitFastCameraOutcome(
        outcome,
        messenger: messenger,
        l10n: l10n,
        mealNotifier: mealNotifier,
        exerciseNotifier: exerciseNotifier,
        fastingNotifier: fastingNotifier,
        prevFasting: prevFasting,
      );
      return;
  }
}

/// 统一提交极速拍照 / 运动无图打卡结果：乐观上屏 + 自动结束断食提示 + 4 秒撤销 + 错误提示。
///
/// 由 [launchFastCaptureAndSave] 和 [GlowRecordSheet] 共同调用，保证两条拍照路径反馈一致。
Future<void> commitFastCameraOutcome(
  FastCameraOutcome outcome, {
  required ScaffoldMessengerState messenger,
  required AppLocalizations l10n,
  required MealNotifier mealNotifier,
  required ExerciseNotifier exerciseNotifier,
  required FastingNotifier fastingNotifier,
  required FastingConfig prevFasting,
  String? note,
}) async {
  switch (outcome) {
    case FastCameraOpenSheetOutcome():
      return;

    case FastCameraExerciseCheckInOutcome(:final date):
      final dateStr = AppDateUtils.dateToString(date);
      final saveFuture = exerciseNotifier.addExerciseCheckIn(
        date: dateStr,
        note: note,
      );
      unawaited(saveFuture.then<void>((_) {}, onError: (Object e) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.commonSaveFailed('$e')),
            behavior: SnackBarBehavior.floating,
            backgroundColor: GlowColors.danger,
          ),
        );
      }));
      // 运动无图打卡只一键记下「有运动」，没有地方写备注。
      // 在撤销浮条旁补一个「加备注」入口，趁着刚记完的几秒把项目写上，
      // 不用再去运动页翻到那条记录再编辑。
      showUndoSnackBarWithMessenger(
        messenger,
        l10n: l10n,
        message: l10n.homeLoggedItem(l10n.moduleExercise),
        onUndo: () async {
          try {
            final record = await saveFuture;
            await exerciseNotifier.deleteExercise(record.id);
          } catch (_) {}
        },
        extraActionLabel: l10n.cameraAddNote,
        onExtraAction: () async {
          final dialogContext = glowNavigatorKey.currentContext;
          if (dialogContext == null || !dialogContext.mounted) return;
          final result = await showExerciseNoteDialog(dialogContext);
          if (result == null) return;
          try {
            final record = await saveFuture;
            await exerciseNotifier.updateExerciseNote(record.id, result);
          } catch (e) {
            messenger.hideCurrentSnackBar();
            messenger.showSnackBar(
              SnackBar(
                content: Text(l10n.commonSaveFailed('$e')),
                behavior: SnackBarBehavior.floating,
                backgroundColor: GlowColors.danger,
              ),
            );
          }
        },
      );
      return;

    case FastCapturePhotoOutcome(
        :final file,
        :final mode,
        :final mealType,
        :final date,
        :final fromCamera,
      ):
      final dateStr = AppDateUtils.dateToString(date);

      if (mode == FastCameraMode.meal) {
        final wasFastingToday = mealType != MealType.beverage &&
            dateStr == AppDateUtils.today &&
            prevFasting.enabled &&
            computeFastingSnapshot(prevFasting, DateTime.now()).phase ==
                FastingPhase.fasting;

        final Future<MealRecord> saveFuture = fromCamera
            ? mealNotifier.addMealFromCamera(
                file,
                mealType: mealType,
                date: dateStr,
                note: note,
              )
            : mealNotifier.addMealFromGallery(
                file,
                mealType: mealType,
                date: dateStr,
                note: note,
              );

        unawaited(saveFuture.then<void>((_) {}, onError: (Object e) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            SnackBar(
              content: Text(l10n.commonSaveFailed('$e')),
              behavior: SnackBarBehavior.floating,
              backgroundColor: GlowColors.danger,
            ),
          );
        }));

        _showMealCapturedSnackBar(
          messenger: messenger,
          l10n: l10n,
          file: file,
          mealType: mealType,
          endedFast: wasFastingToday,
          onChangeMealType: (newType) async {
            try {
              final record = await saveFuture;
              await mealNotifier.updateMealType(record.id, newType);
            } catch (_) {}
          },
          onUndo: () async {
            try {
              final record = await saveFuture;
              await mealNotifier.deleteMeal(record.id);
              if (wasFastingToday) {
                await fastingNotifier.restoreConfig(prevFasting);
              }
            } catch (_) {}
          },
        );
      } else {
        final Future<ExerciseRecord> saveFuture = fromCamera
            ? exerciseNotifier.addExerciseFromCamera(
                file,
                date: dateStr,
                note: note,
              )
            : exerciseNotifier.addExerciseFromGallery(
                file,
                date: dateStr,
                note: note,
              );

        unawaited(saveFuture.then<void>((_) {}, onError: (Object e) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            SnackBar(
              content: Text(l10n.commonSaveFailed('$e')),
              behavior: SnackBarBehavior.floating,
              backgroundColor: GlowColors.danger,
            ),
          );
        }));

        showUndoSnackBarWithMessenger(
          messenger,
          l10n: l10n,
          message: l10n.homeLoggedItem(l10n.moduleExercise),
          thumbnailFile: file,
          onUndo: () async {
            try {
              final record = await saveFuture;
              await exerciseNotifier.deleteExercise(record.id);
            } catch (_) {}
          },
        );
      }
  }
}

/// 撤销浮条统一的停留时长。
///
/// 6 秒读得完一行字、但刚点完就发现记错了时来不及反应；
/// 撤销是误触/误删唯一的后悔药，给 10 秒（Material 上限即 10 秒）。
const Duration kUndoSnackBarDuration = Duration(seconds: 10);

/// 首页 1-tap 操作后的统一轻提示（带「撤销」，可选小缩略图）
void showUndoSnackBar(
  BuildContext context, {
  required String message,
  required FutureOr<void> Function() onUndo,
  File? thumbnailFile,
}) {
  showUndoSnackBarWithMessenger(
    ScaffoldMessenger.of(context),
    l10n: context.l10n,
    message: message,
    onUndo: onUndo,
    thumbnailFile: thumbnailFile,
  );
}

/// 运动备注输入弹窗（供拍照打卡、首页快捷打卡与运动页复用）
Future<String?> showExerciseNoteDialog(BuildContext context) async {
  final controller = TextEditingController();
  try {
    return await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.l10n.cameraAddNote),
      content: SingleChildScrollView(
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
            hintText: dialogContext.l10n.commonNoteHint,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(dialogContext.l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text),
          child: Text(dialogContext.l10n.commonSave),
        ),
      ],
    ),
  );
  } finally {
    _disposeControllerAfterDialog(controller);
  }
}

void showUndoSnackBarWithMessenger(
  ScaffoldMessengerState messenger, {
  required AppLocalizations l10n,
  required String message,
  required FutureOr<void> Function() onUndo,
  File? thumbnailFile,
  String? extraActionLabel,
  FutureOr<void> Function()? onExtraAction,
}) {
  messenger.hideCurrentSnackBar();
  final extraLabel = extraActionLabel;
  final extraAction = onExtraAction;
  final hasExtra = extraLabel != null && extraAction != null;
  final isDark = Theme.of(messenger.context).brightness == Brightness.dark;
  messenger.showSnackBar(
    SnackBar(
      duration: kUndoSnackBarDuration,
      persist: false, // Flutter 3.50: action 非空时默认常驻，必须显式关闭自动消失
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? const Color(0xFF2B2825) : GlowColors.ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: isDark
            ? BorderSide(color: Colors.white.withValues(alpha: 0.14))
            : BorderSide.none,
      ),
      content: Row(
        children: [
          if (thumbnailFile != null) ...[
            _MiniThumb(file: thumbnailFile),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              message,
              maxLines: hasExtra ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (hasExtra)
            Semantics(
              button: true,
              child: TextButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  messenger.hideCurrentSnackBar();
                  extraAction();
                },
                style: TextButton.styleFrom(
                  foregroundColor: GlowColors.coralSoft,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                child: Text(
                  extraLabel,
                  maxLines: 1,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: GlowColors.coralSoft,
                  ),
                ),
              ),
            ),
        ],
      ),
      action: SnackBarAction(
        label: l10n.commonUndo,
        textColor: GlowColors.coralSoft,
        onPressed: () {
          HapticFeedback.selectionClick();
          onUndo();
        },
      ),
    ),
  );
}

/// 删除后可撤销浮条：点「撤销」调用 [onUndo]；未撤销（超时、划走、被新浮条顶掉）
/// 则在浮条关闭后调用 [onFinalize]（清理照片文件）。
///
/// 用 SnackBarAction（而不是自排按钮）以便接入 ScaffoldMessenger 的关闭回调：
/// 只有 action 的 onPressed 会以 [SnackBarClosedReason.action] 关闭浮条。
void showDeleteUndoSnackBar(
  ScaffoldMessengerState messenger, {
  required AppLocalizations l10n,
  required String message,
  required Future<void> Function() onUndo,
  required Future<void> Function() onFinalize,
}) {
  messenger.hideCurrentSnackBar();
  final isDark = Theme.of(messenger.context).brightness == Brightness.dark;
  final controller = messenger.showSnackBar(
    SnackBar(
      duration: kUndoSnackBarDuration,
      persist: false, // Flutter 3.50: action 非空时默认常驻，必须显式关闭自动消失
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? const Color(0xFF2B2825) : GlowColors.ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: isDark
            ? BorderSide(color: Colors.white.withValues(alpha: 0.14))
            : BorderSide.none,
      ),
      content: Text(
        message,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
      action: SnackBarAction(
        label: l10n.commonUndo,
        textColor: GlowColors.coralSoft,
        onPressed: () {
          HapticFeedback.selectionClick();
          unawaited(onUndo());
        },
      ),
    ),
  );
  controller.closed.then((reason) {
    if (reason != SnackBarClosedReason.action) {
      unawaited(onFinalize());
    }
  });
}

void _showMealCapturedSnackBar({
  required ScaffoldMessengerState messenger,
  required AppLocalizations l10n,
  required File file,
  required MealType mealType,
  required bool endedFast,
  required Future<void> Function(MealType) onChangeMealType,
  required Future<void> Function() onUndo,
}) {
  messenger.hideCurrentSnackBar();
  final message = endedFast
      ? l10n.homeLoggedMealEndedFast(mealType.label)
      : l10n.homeLoggedMeal(mealType.label);
  final isDark = Theme.of(messenger.context).brightness == Brightness.dark;
  messenger.showSnackBar(
    SnackBar(
      duration: kUndoSnackBarDuration,
      persist: false, // Flutter 3.50: action 非空时默认常驻，必须显式关闭自动消失
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? const Color(0xFF2B2825) : GlowColors.ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: isDark
            ? BorderSide(color: Colors.white.withValues(alpha: 0.14))
            : BorderSide.none,
      ),
      // 不用 SnackBar.action：它被固定在右下角，会把中间的文案挤成一列。
      // 自己排一行：缩略图 | 文案(可折行) | 改餐别 | 撤销。
      content: Builder(
        builder: (snackContext) {
          final isLargeText =
              MediaQuery.textScalerOf(snackContext).scale(14) > 20;
          void openPicker() {
            final navContext = messenger.context;
            messenger.hideCurrentSnackBar();
            if (!navContext.mounted) return;
            _showQuickMealTypePicker(
              navContext,
              currentType: mealType,
              onPick: onChangeMealType,
            );
          }

          final text = Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          );
          var undone = false;
          final changeButton = _SnackTextButton(
            label: l10n.cameraSwitchMealType,
            color: GlowColors.honey,
            onPressed: openPicker,
          );
          final undoButton = _SnackTextButton(
            label: l10n.commonUndo,
            color: GlowColors.coralSoft,
            onPressed: () {
              if (undone) return;
              undone = true;
              HapticFeedback.selectionClick();
              messenger.hideCurrentSnackBar();
              onUndo();
            },
          );

          if (isLargeText) {
            // 大字时一行放不下两个按钮 + 文案：文案独占一行，按钮换到第二行
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: 4),
                Row(
                  children: [
                    changeButton,
                    const SizedBox(width: 4),
                    const Spacer(),
                    undoButton,
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              _MiniThumb(file: file),
              const SizedBox(width: 10),
              Expanded(child: text),
              const SizedBox(width: 4),
              changeButton,
              undoButton,
            ],
          );
        },
      ),
    ),
  );
}

class _SnackTextButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onPressed;

  const _SnackTextButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(44, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

class _MiniThumb extends StatelessWidget {
  final File file;

  const _MiniThumb({required this.file});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        file,
        width: 32,
        height: 32,
        fit: BoxFit.cover,
        cacheWidth: 96,
        errorBuilder: (_, __, ___) => const Icon(
          Icons.check_circle_rounded,
          color: GlowColors.success,
          size: 20,
        ),
      ),
    );
  }
}

void _showQuickMealTypePicker(
  BuildContext context, {
  required MealType currentType,
  required Future<void> Function(MealType) onPick,
}) {
  if (!context.mounted) return;
  showModalBottomSheet<void>(
    context: context,
    barrierLabel: context.l10n.sheetDismissLabel,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      final c = sheetCtx.glowColors;
      return Container(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          16 + MediaQuery.paddingOf(sheetCtx).bottom,
        ),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(GlowRadius.sheet)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: c.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              sheetCtx.l10n.mealChooseType,
              style: TextStyle(
                fontFamily: GlowFonts.display,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final type in MealType.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: type == currentType,
                      label: type.label,
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(sheetCtx).pop();
                          onPick(type);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          margin: EdgeInsetsDirectional.only(
                            end: type == MealType.values.last ? 0 : 7,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: type == currentType
                                ? GlowColors.coralText
                                : c.sunken,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                type.label,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: type == currentType
                                      ? Colors.white
                                      : c.inkOnWarm,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

/// 体重数字键盘直接输入弹窗（免去新用户从默认值长按步进几十次）
/// 返回转换回 kg 的数值，取消返回 null。
Future<double?> showWeightNumericInputDialog(
  BuildContext context, {
  required double initialWeightKg,
  required WeightUnit unit,
}) async {
  final l10n = context.l10n;
  final c = context.glowColors;
  final controller = TextEditingController(
    text: AppNumberFormat.decimal1(unit.fromKg(initialWeightKg)),
  );
  controller.selection = TextSelection(
    baseOffset: 0,
    extentOffset: controller.text.length,
  );
  String? errorText;

  try {
    return await showDialog<double>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          void submit() {
            final normalized = controller.text.trim().replaceAll(',', '.');
            final parsed = double.tryParse(normalized);
            if (parsed == null ||
                parsed < unit.minDisplay ||
                parsed > unit.maxDisplay) {
              setDialogState(() {
                errorText = l10n.recordWeightInvalid;
              });
              return;
            }
            HapticFeedback.selectionClick();
            Navigator.of(dialogCtx).pop(unit.toKg(parsed));
          }

          return AlertDialog(
            backgroundColor: c.surface,
            title: Text(l10n.moduleWeight),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: l10n.weightInputLabel,
                suffixText: unit.localizedSymbol,
                errorText: errorText,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: submit,
                child: Text(l10n.commonDone),
              ),
            ],
          );
        },
      ),
    );
  } finally {
    _disposeControllerAfterDialog(controller);
  }
}

void _disposeControllerAfterDialog(TextEditingController controller) {
  Future<void>.delayed(const Duration(milliseconds: 400), controller.dispose);
}
