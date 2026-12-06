import 'dart:io';
import 'package:flutter/material.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/router/app_router.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/widgets/cached_file_image.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/features/exercise/providers/exercise_provider.dart';

/// 运动记录页面
class ExercisePage extends ConsumerStatefulWidget {
  const ExercisePage({super.key});

  @override
  ConsumerState<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends ConsumerState<ExercisePage> {
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final todayExercises = ref.watch(exerciseNotifierProvider);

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
              // 标题 + 日期
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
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
                        AppDateUtils.formatFullDate(DateTime.now()),
                        style: context.glowText.caption,
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms),
              ),
              // 顶部提示
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Card(
                        // 硬编码的 Colors.green 在深色下会变成一块发灰的绿，
                        // 且文字用 green.shade700 压在深底上几乎不可读。
                        // 改用模块色 + 主题前景色，深浅两套都成立。
                        color: context.glowColors.successSoft,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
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
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms),
              ),
              
              // 今日记录标题
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        context.l10n.exerciseTodayRecords,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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
                                context.l10n.exerciseEmpty,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                context.l10n.exerciseEmptyHint,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                                ),
                              ),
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
                          return _buildExerciseCard(context, exercise, index)
                              .animate()
                              .fadeIn(duration: 300.ms, delay: (200 + index * 50).ms)
                              .slideX(begin: 0.1, end: 0);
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
      // 底部操作条：返回 + 相册 + 拍照，与饮食页同一套布局。
      //
      // 原来这里是两个 FloatingActionButton 竖着堆叠：
      // 一个圆形「相册」压在长条「拍照」上方，两者宽度不同、
      // 右边缘对不齐，而且悬浮在列表之上会遮住最后一张记录卡片。
      // 统一成底部条后，三个控件同高（56）、同一基线、同一水平中心线。
      bottomNavigationBar: GlowThumbBar(
        secondaryAction: Semantics(
          button: true,
          label: context.l10n.exercisePickGallery,
          child: GestureDetector(
            onTap: _isLoading ? null : () => _pickImage(ImageSource.gallery),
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
        ),
        primaryAction: GlowPrimaryAction(
          icon: Icons.photo_camera_outlined,
          label: context.l10n.exerciseCapture,
          onTap: _isLoading ? null : () => _pickImage(ImageSource.camera),
        ),
      ),
    );
  }

  Widget _buildExerciseCard(BuildContext context, dynamic exercise, int index) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // 一键打卡产生无照片记录：展示为一条紧凑的打卡行，
    // 而不是 180 高的坏图/灰块。
    final hasPhoto = (exercise.imagePath as String).isNotEmpty;

    if (!hasPhoto) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: context.glowColors.successSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.fitness_center_rounded,
                color: GlowColors.exercise, size: 20),
          ),
          title: Text(context.l10n.exerciseCheckIn),
          subtitle: Text(
            AppDateUtils.formatTime(exercise.createdAt),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (value) => _handleMenuAction(value, exercise),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    const Icon(Icons.delete_outline, color: Colors.red),
                    const SizedBox(width: 8),
                    Text(context.l10n.commonDelete,
                        style: const TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _viewPhoto(context, exercise.imagePath, 'exercise_$index'),
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 图片
            Hero(
              tag: 'exercise_$index',
              child: CachedFileImage(
                relativePath: exercise.imagePath,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              ),
            ),
            // 信息
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.glowColors.successSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.fitness_center_rounded,
                          color: GlowColors.exercise,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.exerciseCheckIn,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        AppDateUtils.formatTime(exercise.createdAt),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (value) => _handleMenuAction(value, exercise),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                const Icon(Icons.delete_outline,
                                    color: Colors.red),
                                const SizedBox(width: 8),
                                Text(context.l10n.commonDelete,
                                    style:
                                        const TextStyle(color: Colors.red)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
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
      
      if (source == ImageSource.camera) {
        await ref.read(exerciseNotifierProvider.notifier).addExerciseFromCamera(
          File(image.path),
        );
      } else {
        await ref.read(exerciseNotifierProvider.notifier).addExerciseFromGallery(
          File(image.path),
        );
      }
      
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

  void _handleMenuAction(String action, dynamic exercise) async {
    if (action == 'delete') {
      _showDeleteConfirmDialog(exercise);
    }
  }

  void _showDeleteConfirmDialog(dynamic exercise) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.confirmDeleteTitle),
        content: Text(context.l10n.exerciseDeleteConfirm),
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
              await ref
                  .read(exerciseNotifierProvider.notifier)
                  .deleteExercise(exercise.id);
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
