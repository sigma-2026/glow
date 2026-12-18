import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/features/quick_record/presentation/fast_camera_page.dart';
import 'package:glow_app/features/quick_record/presentation/quick_capture_helper.dart';
import 'package:glow_app/data/models/meal_record.dart';

/// 饮食记录页面
class MealPage extends ConsumerStatefulWidget {
  final DateTime? initialDate;

  const MealPage({super.key, this.initialDate});

  @override
  ConsumerState<MealPage> createState() => _MealPageState();
}

class _MealPageState extends ConsumerState<MealPage> {
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = false;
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
    final todayMeals = isToday
        ? ref.watch(mealNotifierProvider)
        : ref.watch(mealsByDateProvider(dateStr));

    return Scaffold(
      // 不用 AppBar：它把返回按钮钉在左上角，
      // 而左上角单手够不到 —— 与「所有操作都在拇指区」的原则冲突。
      // 标题放回内容区顶部，返回移到底部操作条。
      backgroundColor: context.glowColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // 标题 + 日期。返回按钮不在这里 ——
              // 它移到了底部操作条，拇指够得到的位置。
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
                              context.l10n.mealTitle,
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
              
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),
              
              // 今日/当日记录标题
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          isToday
                              ? context.l10n.mealTodayRecords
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
                      Text(
                        context.l10n.commonUnitItems(
                            todayMeals.value?.length ?? 0),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms, delay: 200.ms),
              ),
              
              const SliverToBoxAdapter(
                child: SizedBox(height: 8),
              ),
              
              // 记录列表
              todayMeals.when(
                data: (meals) {
                  if (meals.isEmpty) {
                    return SliverToBoxAdapter(
                      child: Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            children: [
                              Icon(
                                Icons.restaurant_outlined,
                                size: 48,
                                color: colorScheme.onSurfaceVariant.withOpacity(0.5),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                isToday
                                    ? context.l10n.mealEmpty
                                    : context.l10n.mealEmptyOtherDay,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (isToday) ...[
                                const SizedBox(height: 8),
                                Text(
                                  context.l10n.mealEmptyHint,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ).animate().fadeIn(duration: 300.ms, delay: 300.ms),
                    );
                  }
                  
                  return SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final meal = meals[index];
                          return _buildMealCard(context, meal, allMeals: meals);
                        },
                        childCount: meals.length,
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
      // 底部操作条：返回 + 相册 + 拍一张，统一使用 GlowThumbBar。
      bottomNavigationBar: GlowThumbBar(
        secondaryAction: GlowPressable(
          enabled: !_isLoading,
          semanticLabel: context.l10n.recordGallery,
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
          label: context.l10n.mealCapture,
          enabled: !_isLoading,
          onTap: _isLoading
              ? null
              : () => launchFastCaptureAndSave(
                    context,
                    ref,
                    initialMode: FastCameraMode.meal,
                    initialDate: _selectedDate,
                    lockMode: true,
                  ),
        ),
      ),
    );
  }

  Widget _buildMealCard(
    BuildContext context,
    MealRecord meal, {
    required List<MealRecord> allMeals,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final effectiveTag = meal.effectiveTag;
    final hasPhoto = meal.imagePath.isNotEmpty;
    // 早/午/晚餐在用户没打分前，徽章显示「未评分」而不是中性的「○」——
    // 后者看起来像「已评：一般」，用户不知道自己还没评价过这一餐。
    final isUnrated = meal.healthTag == null &&
        meal.mealType != MealType.snack &&
        meal.mealType != MealType.beverage;
    // 补记：记录归属日 ≠ 拍照/创建日。显示「补记」而不是一个会误导人的钟点。
    final createdAtStr = AppDateUtils.dateToString(meal.createdAt);
    final isBackfilled = createdAtStr != meal.date;
    final timeLabel = isBackfilled
        ? context.l10n.mealBackfilledLabel
        : AppDateUtils.formatClock(context, meal.createdAt);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        // 文字快记没有照片，点击直接编辑备注；有照片则查看大图
        onTap: !hasPhoto
            ? () => _showEditNoteDialog(meal)
            : () => _viewPhoto(context, meal, allMeals),
        // 改餐别 / 编辑备注 / 删除收进长按与更多菜单
        onLongPress: () => _showRowMenu(context, meal),
        borderRadius: BorderRadius.circular(GlowRadius.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 图片（仅有照片的记录展示；
            // 文字快记只保留下方信息行，不再出现一张空图）
            if (hasPhoto)
              Stack(
                children: [
                  Hero(
                    tag: 'meal_${meal.id}',
                    child: CachedFileImage(
                      relativePath: meal.imagePath,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(GlowRadius.lg),
                      ),
                    ),
                  ),
                  // 健康标签指示器（右上角 / RTL 下为左上角）
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: isUnrated
                        ? _buildUnratedBadge()
                        : _buildHealthTagBadge(effectiveTag),
                  ),
                ],
              ),
            // 信息
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // 左侧：餐别信息
                      Expanded(
                        child: Row(
                          children: [
                            Icon(meal.mealIcon,
                                size: 18, color: colorScheme.onSurfaceVariant),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                meal.mealLabel,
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
                                timeLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontStyle: isBackfilled
                                      ? FontStyle.italic
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!hasPhoto) ...[
                        const SizedBox(width: 6),
                        if (isUnrated)
                          _buildUnratedBadge()
                        else
                          _buildHealthTagBadge(effectiveTag),
                      ],
                      Semantics(
                        button: true,
                        label: context.l10n.mealMenuMore,
                        child: GlowPressable(
                          onTap: () => _showRowMenu(context, meal),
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
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // 备注（无论是纯文字快记还是拍照时附带的备注都完整显示）
            if (meal.note?.trim().isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  meal.note!.trim(),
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


  /// 未评分徽章：描边胶囊 + 文字，和已评的实心符号徽章区分开。
  Widget _buildUnratedBadge() {
    final c = context.glowColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.sunken,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.hairline),
      ),
      child: Text(
        context.l10n.mealUnrated,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: c.inkSecondary,
        ),
      ),
    );
  }

  Widget _buildHealthTagBadge(HealthTag effectiveTag) {
    // 红 ✗ / 绿 ✓ 对读屏只是一串符号，必须补上「好 / 保持 / 坏」的语义标签
    return Semantics(
      label: effectiveTag.label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: effectiveTag.color.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          effectiveTag.symbol,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  /// 长按菜单：改餐别 / 删除
  void _showRowMenu(BuildContext context, MealRecord meal) {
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
            // 健康度：从列表常驻三按钮收进长按菜单。
            // 保留功能，但不让每条记录都挂着一排控件。
            if (meal.needsManualTag)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    Text(context.l10n.mealMenuHealth,
                        style: TextStyle(
                            fontSize: 13,
                            color: context.glowColors.inkSecondary)),
                    const Spacer(),
                    for (final tag in HealthTag.values)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 4),
                        child: Semantics(
                          button: true,
                          selected: meal.healthTag == tag,
                          label: tag.label,
                          excludeSemantics: true,
                          child: GlowPressable(
                            onTap: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final l10n = context.l10n;
                              final errBg = Theme.of(context).colorScheme.error;
                              Navigator.pop(sheetContext);
                              HapticFeedback.selectionClick();
                              try {
                                await ref
                                    .read(mealNotifierProvider.notifier)
                                    .updateHealthTag(
                                      meal.id,
                                      meal.healthTag == tag ? null : tag,
                                    );
                              } catch (e) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(l10n.commonSaveFailed('$e')),
                                    behavior: SnackBarBehavior.floating,
                                    backgroundColor: errBg,
                                  ),
                                );
                              }
                            },
                            child: SizedBox(
                              width: 56,
                              height: 56,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: meal.healthTag == tag
                                          ? tag.color
                                          : tag.color.withValues(alpha: 0.12),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: tag.color, width: 1),
                                    ),
                                    child: Center(
                                      child: Text(
                                        tag.symbol,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: meal.healthTag == tag
                                              ? Colors.white
                                              : tag.color,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    tag.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: meal.healthTag == tag
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: context.glowColors.inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(context.l10n.mealMenuChangeType),
              onTap: () {
                Navigator.pop(sheetContext);
                _handleMenuAction('change_type', meal);
              },
            ),
            ListTile(
              leading: const Icon(Icons.notes_rounded),
              title: Text(context.l10n.commonEditNote),
              onTap: () {
                Navigator.pop(sheetContext);
                _showEditNoteDialog(meal);
              },
            ),
            Divider(height: 1, color: context.glowColors.hairline),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                context.l10n.commonDelete,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _handleMenuAction('delete', meal);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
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

      final selectedMealType = MealUtils.getCurrentMealType();

      if (source == ImageSource.gallery) {
        final messenger = ScaffoldMessenger.of(context);
        final l10n = context.l10n;
        await commitFastCameraOutcome(
          FastCapturePhotoOutcome(
            file: File(image.path),
            mode: FastCameraMode.meal,
            mealType: selectedMealType,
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
      await ref.read(mealNotifierProvider.notifier).addMealFromCamera(
            File(image.path),
            mealType: selectedMealType,
            date: dateStr,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.mealSaved),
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
    MealRecord meal,
    List<MealRecord> allMeals,
  ) {
    final photoEntries = <(String path, String tag)>[];
    var initialIdx = 0;
    for (var i = 0; i < allMeals.length; i++) {
      final item = allMeals[i];
      if (item.imagePath.isEmpty) continue;
      if (item.id == meal.id) {
        initialIdx = photoEntries.length;
      }
      photoEntries.add((item.imagePath, 'meal_${item.id}'));
    }

    Navigator.pushNamed(
      context,
      AppRouter.photoViewer,
      arguments: {
        'imagePath': meal.imagePath,
        'heroTag': 'meal_${meal.id}',
        'imagePaths': [for (final e in photoEntries) e.$1],
        'heroTags': [for (final e in photoEntries) e.$2],
        'initialIndex': initialIdx,
      },
    );
  }

  Future<void> _showEditNoteDialog(MealRecord meal) async {
    final controller = TextEditingController(text: meal.note ?? '');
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
          .read(mealNotifierProvider.notifier)
          .updateMealNote(meal.id, result);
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

  void _handleMenuAction(String action, MealRecord meal) async {
    if (action == 'change_type') {
      _showMealTypeDialog(meal);
    } else if (action == 'delete') {
      _showDeleteConfirmDialog(meal);
    }
  }

  void _showMealTypeDialog(MealRecord meal) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.mealChooseType),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: MealType.values.map((type) {
              return ListTile(
                leading: Icon(type.icon, size: 24),
                title: Text(type.label),
                selected: type == meal.mealType,
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final l10n = context.l10n;
                  final errBg = Theme.of(context).colorScheme.error;
                  Navigator.pop(dialogContext);
                  HapticFeedback.selectionClick();
                  try {
                    await ref
                        .read(mealNotifierProvider.notifier)
                        .updateMealType(meal.id, type);
                  } catch (e) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(l10n.commonSaveFailed('$e')),
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: errBg,
                      ),
                    );
                  }
                },
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  void _showDeleteConfirmDialog(MealRecord meal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.confirmDeleteTitle),
        content: Text(context.l10n.mealDeleteConfirmUndo),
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
              final notifier = ref.read(mealNotifierProvider.notifier);
              Navigator.pop(context);
              final snapshot = await notifier.deleteMealUndoable(meal.id);
              if (snapshot == null || !mounted) return;
              showDeleteUndoSnackBar(
                messenger,
                l10n: l10n,
                message: l10n.commonDeleted,
                // 撤销窗口内照片文件还在（只删了数据库行），写回快照即可
                onUndo: () => notifier.restoreMealDeleted(snapshot),
                onFinalize: () => notifier.finalizeMealDeleted(snapshot),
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
