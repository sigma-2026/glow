import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/services/date_change_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/widgets/cached_file_image.dart';
import 'package:glow_app/core/widgets/glow_date_switcher.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/data/models/exercise_record.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/quick_record/presentation/fast_camera_page.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';

/// 运动记录页面
class ExercisePage extends ConsumerStatefulWidget {
  final DateTime? initialDate;

  const ExercisePage({super.key, this.initialDate});

  @override
  ConsumerState<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends ConsumerState<ExercisePage> {
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = false;
  bool _checkingIn = false;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDate ?? DateTime.now();
    _selectedDate = DateTime(d.year, d.month, d.day);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dateChangeEventProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateStr = AppDateUtils.dateToString(_selectedDate);
    final isToday = dateStr == AppDateUtils.today;
    final todayExercises = isToday
        ? ref.watch(exerciseNotifierProvider)
        : ref.watch(exercisesByDateProvider(dateStr));
    final hasRecords = todayExercises.valueOrNull?.isNotEmpty ?? false;

    return Scaffold(
      // 与饮食页一致：不用 AppBar。
      // 深色模式下 AppBar 的 surface 与 body 的默认背景几乎同色，
      // 标题和日期会糊进背景里（用户实测反馈「这个页面太丑」）。
      // 标题放进内容区，返回与主操作统一落在底部拇指区。
      backgroundColor: context.glowColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // 标题 + 日期切换
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.l10n.exerciseTitle,
                              style: TextStyle(
                                fontFamily: GlowFonts.display,
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                                color: context.glowColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              AppDateUtils.formatFullDate(_selectedDate),
                              style: context.glowText.caption,
                            ),
                          ],
                        ),
                      ),
                      GlowDateSwitcher(
                        selectedDate: _selectedDate,
                        onChanged: (d) => setState(() => _selectedDate = d),
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms),
              ),
              // 顶部提示（无记录时才展示）
              if (!hasRecords)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Card(
                      color: context.glowColors.successSoft,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.fitness_center_rounded,
                              color: GlowColors.exercise,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                context.l10n.exerciseBanner,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: context.glowColors.inkOnWarm,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ).animate().fadeIn(duration: 300.ms),
                ),

              SliverToBoxAdapter(
                child: SizedBox(height: hasRecords ? 16 : 8),
              ),

              // 今日记录标题
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isToday
                              ? context.l10n.exerciseTodayRecords
                              : context.l10n.recordsOnDate(
                                  AppRelativeDate.shortLabel(_selectedDate),
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Semantics(
                        button: true,
                        label: context.l10n.exerciseCheckIn,
                        child: GlowPressable(
                          enabled: !_isLoading && !_checkingIn,
                          onTap: () async {
                            if (_checkingIn || _isLoading) return;
                            setState(() => _checkingIn = true);
                            HapticFeedback.mediumImpact();
                            try {
                              final notifier = ref
                                  .read(exerciseNotifierProvider.notifier);
                              final messenger = ScaffoldMessenger.of(context);
                              final l10n = context.l10n;
                              final created = await notifier
                                  .addExerciseCheckIn(date: dateStr);
                              if (!context.mounted) return;
                              showUndoSnackBarWithMessenger(
                                messenger,
                                l10n: l10n,
                                message: l10n.homeLoggedItem(
                                  l10n.moduleExercise,
                                ),
                                onUndo: () =>
                                    notifier.deleteExercise(created.id),
                                extraActionLabel: l10n.cameraAddNote,
                                onExtraAction: () async {
                                  final dialogContext =
                                      glowNavigatorKey.currentContext;
                                  if (dialogContext == null ||
                                      !dialogContext.mounted) {
                                    return;
                                  }
                                  final result = await showExerciseNoteDialog(
                                    dialogContext,
                                  );
                                  if (result == null) return;
                                  try {
                                    await notifier.updateExerciseNote(
                                      created.id,
                                      result,
                                    );
                                  } catch (e) {
                                    messenger.hideCurrentSnackBar();
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content:
                                            Text(l10n.commonSaveFailed('$e')),
                                        behavior: SnackBarBehavior.floating,
                                        backgroundColor: GlowColors.danger,
                                      ),
                                    );
                                  }
                                },
                              );
                            } catch (e) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content:
                                      Text(context.l10n.commonSaveFailed('$e')),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor:
                                      Theme.of(context).colorScheme.error,
                                ),
                              );
                            } finally {
                              if (mounted) setState(() => _checkingIn = false);
                            }
                          },
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: context.glowColors.successSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: context.glowColors.successText,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  context.l10n.exerciseCheckIn,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: context.glowColors.successText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.commonUnitItems(
                            todayExercises.value?.length ?? 0),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms, delay: 100.ms),
              ),
              
              const SliverToBoxAdapter(
                child: SizedBox(height: 8),
              ),
              
              // 记录列表
              todayExercises.when(
                data: (exercises) {
                  if (exercises.isEmpty) {
                    return SliverToBoxAdapter(
                      child: Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            children: [
                              Icon(
                                Icons.fitness_center_outlined,
                                size: 48,
                                color: colorScheme.onSurfaceVariant.withOpacity(0.5),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                isToday
                                    ? context.l10n.exerciseEmpty
                                    : context.l10n.exerciseEmptyOtherDay,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (isToday) ...[
                                const SizedBox(height: 8),
                                Text(
                                  context.l10n.exerciseEmptyHint,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ).animate().fadeIn(duration: 300.ms, delay: 200.ms),
                    );
                  }
                  
                  return SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final exercise = exercises[index];
                          return _buildExerciseCard(context, exercise, exercises);
                        },
                        childCount: exercises.length,
                      ),
                    ),
                  );
                },
                loading: () => const SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, __) => SliverToBoxAdapter(
                  child: Center(child: Text(context.l10n.commonLoadFailed)),
                ),
              ),
              
              // 底部留空（GlowThumbBar 位于 bottomNavigationBar，不遮挡列表）
              const SliverToBoxAdapter(
                child: SizedBox(height: 24),
              ),
            ],
          ),
          
          // 加载遮罩
          if (_isLoading)
            Container(
              color: Colors.black26,
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
      ),
      // 底部操作条：返回 + 相册 + 拍照，与饮食页同一套布局。
      //
      // 原来这里是两个 FloatingActionButton 竖着堆叠：
      // 一个圆形「相册」压在长条「拍照」上方，两者宽度不同、
      // 右边缘对不齐，而且悬浮在列表之上会遮住最后一张记录卡片。
      // 统一成底部条后，三个控件同高（56）、同一基线、同一水平中心线。
      bottomNavigationBar: GlowThumbBar(
        secondaryAction: GlowPressable(
          enabled: !_isLoading,
          semanticLabel: context.l10n.exercisePickGallery,
          onTap: () => _pickImage(ImageSource.gallery),
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: context.glowColors.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.photo_library_outlined,
              size: 22,
              color: context.glowColors.inkOnWarm,
            ),
          ),
        ),
        primaryAction: GlowPrimaryAction(
          icon: Icons.photo_camera_outlined,
          label: context.l10n.exerciseCapture,
          enabled: !_isLoading,
          onTap: _isLoading
              ? null
              : () => launchFastCaptureAndSave(
                    context,
                    ref,
                    initialMode: FastCameraMode.exercise,
                    initialDate: _selectedDate,
                    lockMode: true,
                  ),
        ),
      ),
    );
  }

  Widget _buildExerciseCard(
    BuildContext context,
    ExerciseRecord exercise,
    List<ExerciseRecord> allExercises,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasPhoto = exercise.imagePath.isNotEmpty;
    final note = exercise.note?.trim() ?? '';

    if (!hasPhoto) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          onTap: () => _showEditNoteDialog(exercise),
          onLongPress: () => _showRowMenu(context, exercise),
          borderRadius: BorderRadius.circular(GlowRadius.lg),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: context.glowColors.successSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.fitness_center_rounded,
                          color: GlowColors.exercise, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 有备注时用备注第一行当标题：无图打卡很容易记下好几条，
                          // 标题全是「运动打卡」就分不出哪条是哪条。
                          Text(
                            note.isNotEmpty
                                ? note.split('\n').first
                                : context.l10n.exerciseCheckIn,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            note.isNotEmpty
                                ? '${context.l10n.exerciseCheckIn} · '
                                    '${AppDateUtils.formatClock(context, exercise.createdAt)}'
                                : AppDateUtils.formatClock(context, exercise.createdAt),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _moreButton(context, exercise),
                  ],
                ),
                if (note.contains('\n')) ...[
                  const SizedBox(height: 8),
                  Text(
                    note.split('\n').skip(1).join('\n').trim(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _viewPhoto(context, exercise, allExercises),
        onLongPress: () => _showRowMenu(context, exercise),
        borderRadius: BorderRadius.circular(GlowRadius.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 图片
            Hero(
              tag: 'exercise_${exercise.id}',
              child: CachedFileImage(
                relativePath: exercise.imagePath,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(GlowRadius.lg),
                ),
              ),
            ),
            // 信息
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: context.glowColors.successSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.fitness_center_rounded,
                      color: GlowColors.exercise,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            context.l10n.exerciseCheckIn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            AppDateUtils.formatClock(context, exercise.createdAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _moreButton(context, exercise),
                ],
              ),
            ),
            if (note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  note,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _moreButton(BuildContext context, ExerciseRecord exercise) {
    return Semantics(
      button: true,
      label: context.l10n.mealMenuMore,
      child: GlowPressable(
        onTap: () => _showRowMenu(context, exercise),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Icon(
              Icons.more_horiz_rounded,
              size: 20,
              color: context.glowColors.inkTertiary,
            ),
          ),
        ),
      ),
    );
  }

  void _showRowMenu(BuildContext context, ExerciseRecord exercise) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      barrierLabel: context.l10n.sheetDismissLabel,
      backgroundColor: context.glowColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.notes_rounded),
              title: Text(context.l10n.commonEditNote),
              onTap: () {
                Navigator.pop(sheetContext);
                _showEditNoteDialog(exercise);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: GlowColors.danger),
              title: Text(context.l10n.commonDelete,
                  style: const TextStyle(color: GlowColors.danger)),
              onTap: () {
                Navigator.pop(sheetContext);
                _handleMenuAction('delete', exercise);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditNoteDialog(ExerciseRecord exercise) async {
    final controller = TextEditingController(text: exercise.note ?? '');
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.l10n.commonEditNote),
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
      if (result == null || !mounted) return;
      HapticFeedback.selectionClick();
      await ref
          .read(exerciseNotifierProvider.notifier)
          .updateExerciseNote(exercise.id, result);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.commonSaveFailed('$e')),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      Future.delayed(const Duration(milliseconds: 400), controller.dispose);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (image == null || !mounted) return;

      if (source == ImageSource.gallery) {
        final messenger = ScaffoldMessenger.of(context);
        final l10n = context.l10n;
        await commitFastCameraOutcome(
          FastCapturePhotoOutcome(
            file: File(image.path),
            mode: FastCameraMode.exercise,
            mealType: MealType.lunch,
            date: _selectedDate,
            fromCamera: false,
          ),
          messenger: messenger,
          l10n: l10n,
          mealNotifier: ref.read(mealNotifierProvider.notifier),
          exerciseNotifier: ref.read(exerciseNotifierProvider.notifier),
          fastingNotifier: ref.read(fastingNotifierProvider.notifier),
          prevFasting: ref.read(fastingNotifierProvider),
        );
        return;
      }

      setState(() => _isLoading = true);

      final dateStr = AppDateUtils.dateToString(_selectedDate);
      await ref.read(exerciseNotifierProvider.notifier).addExerciseFromCamera(
            File(image.path),
            date: dateStr,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.exerciseSaved),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.commonSaveFailed('$e')),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _viewPhoto(
    BuildContext context,
    ExerciseRecord exercise,
    List<ExerciseRecord> allExercises,
  ) {
    final photoEntries = <(String path, String tag)>[];
    var initialIdx = 0;
    for (var i = 0; i < allExercises.length; i++) {
      final item = allExercises[i];
      if (item.imagePath.isEmpty) continue;
      if (item.id == exercise.id) {
        initialIdx = photoEntries.length;
      }
      photoEntries.add((item.imagePath, 'exercise_${item.id}'));
    }

    Navigator.pushNamed(
      context,
      AppRouter.photoViewer,
      arguments: {
        'imagePath': exercise.imagePath,
        'heroTag': 'exercise_${exercise.id}',
        'imagePaths': [for (final e in photoEntries) e.$1],
        'heroTags': [for (final e in photoEntries) e.$2],
        'initialIndex': initialIdx,
      },
    );
  }

  void _handleMenuAction(String action, ExerciseRecord exercise) async {
    if (action == 'delete') {
      _showDeleteConfirmDialog(exercise);
    }
  }

  void _showDeleteConfirmDialog(ExerciseRecord exercise) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.confirmDeleteTitle),
        content: Text(context.l10n.exerciseDeleteConfirmUndo),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonCancel),
          ),
          TextButton(
            onPressed: () async {
              // 文案、l10n 与 messenger 在 await 前取好：await 后 context 可能失效
              final l10n = context.l10n;
              final messenger = ScaffoldMessenger.of(context);
              final notifier =
                  ref.read(exerciseNotifierProvider.notifier);
              Navigator.pop(context);
              final snapshot = await notifier.deleteExerciseUndoable(
                exercise.id,
              );
              if (snapshot == null || !mounted) return;
              showDeleteUndoSnackBar(
                messenger,
                l10n: l10n,
                message: l10n.commonDeleted,
                // 撤销窗口内照片文件还在（只删了数据库行），写回快照即可
                onUndo: () => notifier.restoreExerciseDeleted(snapshot),
                onFinalize: () => notifier.finalizeExerciseDeleted(snapshot),
              );
            },
            child: Text(context.l10n.commonDelete,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ),
    );
  }
}
