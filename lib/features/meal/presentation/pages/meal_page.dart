import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/widgets/cached_file_image.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/health_tag_utils.dart';
import 'package:glow_app/features/meal/providers/meal_provider.dart';
import 'package:glow_app/data/models/meal_record.dart';

/// 饮食记录页面
class MealPage extends ConsumerStatefulWidget {
  const MealPage({super.key});

  @override
  ConsumerState<MealPage> createState() => _MealPageState();
}

class _MealPageState extends ConsumerState<MealPage> {
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final todayMeals = ref.watch(mealNotifierProvider);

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
                        AppDateUtils.formatFullDate(DateTime.now()),
                        style: context.glowText.caption,
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms),
              ),
              
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),
              
              // 今日记录
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        context.l10n.mealTodayRecords,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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
                                context.l10n.mealEmpty,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                context.l10n.mealEmptyHint,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                                ),
                              ),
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
                          return _buildMealCard(context, meal, index)
                              .animate()
                              .fadeIn(duration: 300.ms, delay: (300 + index * 50).ms)
                              .slideX(begin: 0.1, end: 0);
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
              
              // 底部留空
              const SliverToBoxAdapter(
                child: SizedBox(height: 100),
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
      // 底部操作条：返回 + 拍一张。
      // 两者都在拇指区；左上角不再有任何需要返回的控件。
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(
          16,
          10,
          16,
          10 + MediaQuery.paddingOf(context).bottom,
        ),
        color: context.glowColors.canvas,
        child: Row(
          children: [
            // 返回放在这里：拇指自然落点。
            // 相册入口仍可从这里长按进入，但返回是这一格的主职责。
            GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: context.glowColors.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.arrow_back_rounded,
                    size: 22,
                    color: context.glowColors.inkOnWarm,
                    textDirection: Directionality.of(context)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: _isLoading ? null : () => _pickImage(ImageSource.camera),
                // 相册退到长按：底部只留一个主操作，
                // 但「从相册补一张」的能力仍然在。
                onLongPress: _isLoading
                    ? null
                    : () => _pickImage(ImageSource.gallery),
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: GlowDecorations.coralGradient,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: GlowDecorations.coralGlow(),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.photo_camera_outlined,
                          size: 21, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.mealCapture,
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
      ),
    );
  }

  Widget _buildMealCard(BuildContext context, MealRecord meal, int index) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final effectiveTag = meal.effectiveTag;
    
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        // 文字快记没有照片，点击不打开图片查看器
        onTap: meal.imagePath.isEmpty
            ? null
            : () => _viewPhoto(context, meal.imagePath, 'meal_$index'),
        // 改餐别 / 删除收进长按，不在卡片上常驻一个三点菜单 ——
        // 常驻菜单让每条记录都显得像一条待办。
        onLongPress: () => _showRowMenu(context, meal),
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 图片（仅有照片的记录展示；
            // 文字快记只保留下方信息行，不再出现一张空图）
            if (meal.imagePath.isNotEmpty)
              Stack(
              children: [
                Hero(
                  tag: 'meal_$index',
                  child: CachedFileImage(
                    relativePath: meal.imagePath,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  ),
                ),
                // 健康标签指示器（右上角）
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: effectiveTag.color.withOpacity(0.9),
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
                      // 时间必须可压缩：原来的固定宽度 Row 里
                      // 餐别 + 时间 + 三个打标按钮 + 菜单挤不下，
                      // 运行时画出了「RIGHT OVERFLOWED BY 0.053 PIXELS」
                      // 那条红字，被用户当成界面元素看到了。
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
                                AppDateUtils.formatTime(meal.createdAt),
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
                    ],
                  ),
                ],
              ),
            ),
            // 文字快记的备注（无照片时，备注就是这条记录的全部内容）
            // 必须放在 Row 之外：放进横向 Row 会失去宽度约束，
            // 文字被挤成一列一个字（之前就是这样渲染的）。
            if (meal.imagePath.isEmpty && (meal.note?.isNotEmpty ?? false))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  meal.note!,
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


  /// 长按菜单：改餐别 / 删除
  void _showRowMenu(BuildContext context, MealRecord meal) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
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
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: GestureDetector(
                          onTap: () {
                            Navigator.pop(sheetContext);
                            ref
                                .read(mealNotifierProvider.notifier)
                                .updateHealthTag(meal.id,
                                    meal.healthTag == tag ? null : tag);
                          },
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: meal.healthTag == tag
                                  ? tag.color
                                  : tag.color.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                              border: Border.all(color: tag.color, width: 1),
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
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: Text(context.l10n.commonDelete,
                  style: const TextStyle(color: Colors.red)),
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
      
      if (image == null) return;
      
      setState(() => _isLoading = true);
      
      // 不能读 「当前餐别」Provider：它只在 App 启动时初始化一次，
      // 早上打开、中午拍午餐会被记成早餐。拍照时现算，
      // 与记录面板、体重页保持同一套逻辑。
      final selectedMealType = MealUtils.getCurrentMealType();
      
      // 统一处理：直接保存图片
      if (source == ImageSource.camera) {
        await ref.read(mealNotifierProvider.notifier).addMealFromCamera(
          File(image.path),
          mealType: selectedMealType,
        );
      } else {
        await ref.read(mealNotifierProvider.notifier).addMealFromGallery(
          File(image.path),
          mealType: selectedMealType,
        );
      }
      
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

  void _viewPhoto(BuildContext context, String imagePath, String heroTag) {
    Navigator.pushNamed(
      context,
      AppRouter.photoViewer,
      arguments: {
        'imagePath': imagePath,
        'heroTag': heroTag,
      },
    );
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
      builder: (context) => AlertDialog(
        title: Text(context.l10n.mealChooseType),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: MealType.values.map((type) {
            return ListTile(
              leading: Icon(type.icon, size: 24),
              title: Text(type.label),
              selected: type == meal.mealType,
              onTap: () async {
                Navigator.pop(context);
                await ref
                    .read(mealNotifierProvider.notifier)
                    .updateMealType(meal.id, type);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showDeleteConfirmDialog(MealRecord meal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.confirmDeleteTitle),
        content: Text(context.l10n.mealDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonCancel),
          ),
          TextButton(
            onPressed: () async {
              // 文案与 messenger 在 await 前取好：await 后 context 可能失效
              final deletedText = context.l10n.commonDeleted;
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(context);
              await ref.read(mealNotifierProvider.notifier).deleteMeal(meal.id);
              if (mounted) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(deletedText),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: Text(context.l10n.commonDelete,
                style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
