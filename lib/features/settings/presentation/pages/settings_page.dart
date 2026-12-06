import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:glow_app/features/garden/providers/garden_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/export_service.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/services/background_task_service.dart';
import 'package:glow_app/core/services/health_sync_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/theme/app_theme.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/core/providers/data_refresh.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/data/models/weight_record.dart';

/// 设置页面 - 带流畅动画
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage>
    with TickerProviderStateMixin {
  late StreamSubscription<BackgroundTask> _taskSubscription;
  late AnimationController _entranceController;
  ProviderSubscription<AsyncValue<List<WeightRecord>>>? _weightSub;
  String _username = PreferencesService.defaultUsername;
  double _sleepTargetHour = PreferencesService.defaultSleepTargetHour;
  double _waterTargetLiters = PreferencesService.defaultWaterTargetLiters;
  WeightGoal? _weightGoal;

  /// 健康平台同步状态（设置页展示用）
  bool _healthSyncEnabled = false;
  DateTime? _healthSyncLastAt;
  bool _healthSyncBusy = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _entranceController.forward();
    _loadSettings();
    
    // 监听后台任务完成
    _taskSubscription = BackgroundTaskService.instance.taskStream.listen(_onTaskUpdate);

    // 体重记录变化时重新读一次同步状态。
    //
    // 为什么需要这个：回前台时的自动同步发生在 main.dart，
    // 设置页完全不知情，页面上的「上次同步 / 已导入」会一直停在旧值，
    // 直到用户离开再进来。这里靠 Notifier 的状态变化当信号。
    _weightSub = ref.listenManual(
      weightNotifierProvider,
      (previous, next) {
        if (!mounted) return;
        if (next is AsyncData && previous is AsyncData) {
          _loadSettings();
        }
      },
    );
  }
  
  void _onTaskUpdate(BackgroundTask task) {
    if (!mounted) return;
    
    // 任务完成时显示通知
    if (task.status == TaskStatus.completed) {
      _showTaskCompletedNotification(task);
    } else if (task.status == TaskStatus.failed) {
      _showTaskFailedNotification(task);
    }
  }
  
  void _showTaskCompletedNotification(BackgroundTask task) {
    final colorScheme = Theme.of(context).colorScheme;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (task.result != null)
                    Text(
                      task.result!,
                      style: const TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.green.shade600,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
        margin: const EdgeInsets.all(16),
      ),
    );
  }
  
  void _showTaskFailedNotification(BackgroundTask task) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.error_outline, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.taskFailed(task.title),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (task.error != null)
                    Text(
                      task.error!,
                      style: const TextStyle(fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade600,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 5),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Future<void> _loadSettings() async {
    await PreferencesService.instance.init();
    setState(() {
      _username = PreferencesService.instance.getUsername();
      _sleepTargetHour = PreferencesService.instance.getSleepTargetHour();
      _waterTargetLiters = PreferencesService.instance.getWaterTargetLiters();
      _weightGoal = PreferencesService.instance.getWeightGoal();
      _healthSyncEnabled =
          PreferencesService.instance.getHealthSyncEnabled();
      _healthSyncLastAt = PreferencesService.instance.getHealthSyncLastAt();
    });
  }

  @override
  void dispose() {
    _taskSubscription.cancel();
    _weightSub?.close();
    _entranceController.dispose();
    super.dispose();
  }

  // ==================== 健康平台同步 ====================

  String _healthSyncSubtitle() {
    if (!HealthSyncService.isSupportedPlatform) {
      return context.l10n.settingsHealthSyncUnavailable;
    }
    final state = _healthSyncEnabled
        ? context.l10n.settingsHealthSyncOn
        : context.l10n.settingsHealthSyncOff;
    final last = _healthSyncLastAt;
    if (!_healthSyncEnabled) return state;
    if (last == null) {
      return '$state · ${context.l10n.settingsHealthSyncNever}';
    }
    final time = AppDateUtils.formatMonthDay(last);
    return '$state · ${context.l10n.settingsHealthSyncLastAt(time)}';
  }

  Future<void> _onHealthSyncTap() async {
    if (!HealthSyncService.isSupportedPlatform) return;

    // 已开启：给「立即同步 / 关闭同步」两个选择。
    // 只有「立即同步」而没有关闭入口是产品缺陷 —— 用户授权后
    // 无法撤销，只能去系统设置里翻。
    if (_healthSyncEnabled) {
      final action = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.l10n.settingsHealthSync),
          content: Text(context.l10n.settingsHealthSyncReadOnlyNote),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('off'),
              child: Text(context.l10n.settingsHealthSyncTurnOff),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(null),
              child: Text(context.l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop('sync'),
              child: Text(context.l10n.settingsHealthSyncNow),
            ),
          ],
        ),
      );
      if (!mounted || action == null) return;
      if (action == 'off') {
        await _turnOffHealthSync();
      } else {
        await _runHealthSync();
      }
      return;
    }

    // 首次开启：先讲清楚「读什么、不覆盖什么」，再弹系统授权
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.settingsHealthSyncDialogTitle),
        content: SingleChildScrollView(
          child: Text(context.l10n.settingsHealthSyncDialogBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.settingsHealthSyncDialogConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _healthSyncBusy = true);
    final result =
        await ref.read(weightNotifierProvider.notifier).enableAndSyncFromHealth();
    if (!mounted) return;
    setState(() => _healthSyncBusy = false);
    await _loadSettings();
    if (!mounted) return;
    _reportHealthSyncResult(result);
  }

  Future<void> _runHealthSync() async {
    setState(() => _healthSyncBusy = true);
    final result =
        await ref.read(weightNotifierProvider.notifier).syncFromHealth();
    if (!mounted) return;
    setState(() => _healthSyncBusy = false);
    await _loadSettings();
    if (!mounted) return;
    _reportHealthSyncResult(result);
  }

  /// 关闭同步。
  ///
  /// 只关开关，不动已经同步进来的记录 —— 那些已经成为用户数据的一部分，
  /// 静默删除比「以后再同步时少更新几天」伤害大得多。
  /// 想清掉可以用体重页的长按删除。
  Future<void> _turnOffHealthSync() async {
    await PreferencesService.instance.setHealthSyncEnabled(false);
    if (!mounted) return;
    await _loadSettings();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.settingsHealthSyncTurnedOff),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _reportHealthSyncResult(HealthSyncResult? result) {
    final messenger = ScaffoldMessenger.of(context);
    String message;
    if (result == null) {
      // null 有两种来源：已有同步在跑、或者同步抛了异常。
      // 都不能说「已是最新」—— 那是在断言数据是新的，而我们并不知道。
      // 「稍后再试」对两种情况都成立。
      message = context.l10n.settingsHealthSyncTryAgain;
    } else {
      switch (result.availability) {
        case HealthSyncAvailability.unsupportedPlatform:
        case HealthSyncAvailability.healthConnectNotInstalled:
          message = context.l10n.settingsHealthSyncUnavailable;
          break;
        case HealthSyncAvailability.healthConnectNeedsUpdate:
          message = context.l10n.settingsHealthSyncNeedsUpdate;
          break;
        case HealthSyncAvailability.notAuthorized:
          message = context.l10n.settingsHealthSyncDenied;
          break;
        case HealthSyncAvailability.ready:
          message = result.importedAnything
              ? context.l10n.settingsHealthSyncDone(result.importedCount)
              : context.l10n.settingsHealthSyncNothingNew;
          break;
      }
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final themeMode = ref.watch(themeModeProvider);
    // 语言手动选择的值（null = 跟随系统）
    final appLocale = ref.watch(appLocaleProvider);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: AnimationConfig.normal,
          builder: (context, value, child) {
            return Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(20 * (1 - value), 0),
                child: child,
              ),
            );
          },
          child: Text(context.l10n.settingsTitle),
        ),
      ),
      // 返回移到拇指区（产品准则：操作都在单手够得到的位置）
      bottomNavigationBar: const GlowThumbBar(),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        // 底部留出手势条 / 安全区的空间，避免最下方的
        // 应用标识被系统导航条压住
        // 底部要留出拇指区导航条的高度（56 圆钮 + 上下内边距），
        // 否则最后一项会被它盖住。
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          96 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // 个人信息
          _buildAnimatedSection(
            context: context,
            title: context.l10n.settingsProfile,
            delay: 0.0,
            child: _AnimatedSettingsCard(
              delay: const Duration(milliseconds: 50),
              child: _SettingsListTile(
                icon: Icons.person_outlined,
                accentColor: const Color(0xFF6366F1),
                title: context.l10n.settingsUsername,
                // 不能读缓存在 state 里的 _username：默认用户名是
                // 按语言取的（health 达人 / Healthy Friend / …），
                // 切语言后 state 不会自动重算，这一行会停在上一种语言。
                // build 时现取，跟随 AppLocales.current 即时更新。
                subtitle: PreferencesService.instance.getUsername(),
                onTap: () => _showUsernameDialog(context),
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // 习惯目标设置
          _buildAnimatedSection(
            context: context,
            title: context.l10n.settingsSectionGoals,
            delay: 0.05,
            child: _AnimatedSettingsCard(
              delay: const Duration(milliseconds: 100),
              child: Column(
                children: [
                  _SettingsListTile(
                    icon: Icons.bedtime_outlined,
                    accentColor: const Color(0xFF8B5CF6),
                    title: context.l10n.settingsSleepGoal,
                    subtitle: _formatSleepTarget(context, _sleepTargetHour),
                    onTap: () => _showSleepTargetDialog(context),
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.water_drop_outlined,
                    accentColor: const Color(0xFF0EA5E9),
                    title: context.l10n.settingsWaterGoal,
                    subtitle: context.l10n.settingsWaterGoalSubtitle(
                        _formatLiters(_waterTargetLiters)),
                    onTap: () => _showWaterTargetDialog(context),
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.flag_outlined,
                    accentColor: const Color(0xFF10B981),
                    title: context.l10n.settingsWeightGoal,
                    subtitle: _formatWeightGoal(),
                    onTap: () => _showWeightGoalDialog(context),
                  ),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // 数据管理
          _buildAnimatedSection(
            context: context,
            title: context.l10n.settingsSectionData,
            delay: 0.08,
            child: _AnimatedSettingsCard(
              delay: const Duration(milliseconds: 120),
              child: ListenableBuilder(
                listenable: BackgroundTaskService.instance,
                builder: (context, _) {
                  final runningTasks = BackgroundTaskService.instance.runningTasks;
                  final hasExportTask = runningTasks.any((t) => t.id.startsWith('export_'));
                  final hasImportTask = runningTasks.any((t) => t.id.startsWith('import_'));
                  
                  return Column(
                    children: [
                      // 导出数据
                      _SettingsListTile(
                        icon: Icons.file_upload_outlined,
                        accentColor: const Color(0xFFF59E0B),
                        title: context.l10n.settingsExport,
                        subtitle: hasExportTask 
                            ? context.l10n.settingsExportRunning
                            : context.l10n.settingsExportSubtitle,
                        trailing: hasExportTask
                            ? SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.primary,
                                ),
                              )
                            : null,
                        onTap: hasExportTask ? null : _showExportFormatDialog,
                      ),
                      const Divider(height: 1),
                      // 换手机：把这件事和「导入数据」放在一起。
                      //
                      // 系统自动备份是关的（隐私第一，见 AndroidManifest 里
                      // android:allowBackup="false" 与 iOS 的备份排除标记），
                      // 换机或丢机时数据不会跟着走。这句说明是把代价讲在
                      // 用户做选择之前，而不是等数据丢了才发现。
                      //
                      // 副标题只放一行短的：完整说明（为什么不开系统备份、
                      // 丢了会怎样）在建好的面板里，那里还有两个按钮。
                      // 这段长文如果直接铺在设置列表里，会把两边的邻居
                      // 都挤出屏幕。
                      _SettingsListTile(
                        icon: Icons.phone_iphone_rounded,
                        accentColor: const Color(0xFF0EA5E9),
                        title: context.l10n.settingsImportFromOldPhone,
                        subtitle:
                            context.l10n.settingsImportFromOldPhoneTileSub,
                        onTap: _showMoveToNewPhoneSheet,
                      ),
                      const Divider(height: 1),
                      // 导入数据
                      _SettingsListTile(
                        icon: Icons.file_download_outlined,
                        accentColor: const Color(0xFF06B6D4),
                        title: context.l10n.settingsImport,
                        subtitle: hasImportTask
                            ? context.l10n.settingsImportRunning
                            : context.l10n.settingsImportSubtitle,
                        trailing: hasImportTask
                            ? SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.primary,
                                ),
                              )
                            : null,
                        onTap: hasImportTask ? null : _importData,
                      ),
                      const Divider(height: 1),
                      // 从系统健康平台同步体重（仅 Android，只读）。
                      // iOS 没有 Health 体重同步（health_sync_service 把平台
                      // 写死为 Android），这里不显示一个点进去没有作用的死入口。
                      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                      _SettingsListTile(
                        icon: Icons.monitor_heart_outlined,
                        accentColor: const Color(0xFFEC4899),
                        title: context.l10n.settingsHealthSync,
                        subtitle: _healthSyncSubtitle(),
                        trailing: _healthSyncBusy
                            ? SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.primary,
                                ),
                              )
                            : null,
                        onTap: _healthSyncBusy ? null : _onHealthSyncTap,
                      ),
                      const Divider(height: 1),
                      // 查看记录统计
                      _SettingsListTile(
                        icon: Icons.storage_outlined,
                        accentColor: const Color(0xFF6366F1),
                        title: context.l10n.settingsRecordStats,
                        subtitle: context.l10n.settingsRecordStatsSub,
                        onTap: _showDataStatistics,
                      ),
                      const Divider(height: 1),
                      // 查看存储统计
                      _SettingsListTile(
                        icon: Icons.folder_outlined,
                        accentColor: const Color(0xFF8B5CF6),
                        title: context.l10n.settingsStorageStats,
                        subtitle: context.l10n.settingsStorageStatsSub,
                        onTap: _showStorageStatistics,
                      ),
                      const Divider(height: 1),
                      // 清除数据
                      _SettingsListTile(
                        icon: Icons.delete_forever_outlined,
                        title: context.l10n.settingsClearData,
                        subtitle: context.l10n.settingsClearDataSub,
                        isDestructive: true,
                        onTap: _showClearDataDialog,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // 外观设置
          _buildAnimatedSection(
            context: context,
            title: context.l10n.settingsSectionLook,
            delay: 0.1,
            child: _AnimatedSettingsCard(
              delay: const Duration(milliseconds: 150),
              child: Column(
                children: [
                  _SettingsListTile(
                    icon: Icons.dark_mode_outlined,
                    accentColor: const Color(0xFF6366F1),
                    title: context.l10n.settingsDarkMode,
                    subtitle: _getThemeModeText(themeMode),
                    onTap: () => _showThemeModeDialog(context),
                  ),
                  const Divider(height: 1),
                  // 语言入口放在「外观」下：两者都是与内容无关的界面偏好，
                  // 用户找「换语言」时通常也会先看外观/通用设置。
                  _SettingsListTile(
                    icon: Icons.translate_rounded,
                    accentColor: const Color(0xFF0EA5E9),
                    title: context.l10n.settingsLanguage,
                    subtitle: _getLanguageText(appLocale),
                    onTap: () => _showLanguageDialog(context),
                  ),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // 关于
          _buildAnimatedSection(
            context: context,
            title: context.l10n.settingsSectionAbout,
            delay: 0.2,
            child: _AnimatedSettingsCard(
              delay: const Duration(milliseconds: 250),
              child: Column(
                children: [
                  _SettingsListTile(
                    icon: Icons.info_outline,
                    title: context.l10n.settingsVersion,
                    trailing: Text(
                      '1.0.0',
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                    showChevron: false,
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.privacy_tip_outlined,
                    accentColor: const Color(0xFF10B981),
                    title: context.l10n.settingsPrivacy,
                    onTap: () => _showPrivacyDialog(context),
                  ),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 32),
          
          // 应用信息
          _buildAnimatedAppInfo(context, colorScheme, theme),
        ],
      ),
    );
  }

  Widget _buildAnimatedSection({
    required BuildContext context,
    required String title,
    required double delay,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: AnimationConfig.medium,
          curve: AnimationConfig.standardCurve,
          builder: (context, value, titleChild) {
            return Transform.translate(
              offset: Offset(20 * (1 - value), 0),
              child: Opacity(
                opacity: value,
                child: titleChild,
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
            child: Text(
              title,
              // M3 规范：分组标题属于「标签」层级，用中性色；
              // 紫色留给可交互元素与主按钮，避免强调色被用光
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }

  Widget _buildAnimatedAppInfo(
    BuildContext context,
    ColorScheme colorScheme,
    ThemeData theme,
  ) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: AnimationConfig.slow,
      curve: AnimationConfig.standardCurve,
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(0, 30 * (1 - value)),
          child: Opacity(
            opacity: value,
            child: child,
          ),
        );
      },
      child: Center(
        child: Column(
          children: [
            // 心形图标 - 带脉冲动画
            _PulsingHeart(colorScheme: colorScheme),
            const SizedBox(height: 16),
            Text(
              'Glow',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.l10n.appTagline,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.settingsPrivacyMotto,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getThemeModeText(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return context.l10n.settingsFollowSystem;
      case ThemeMode.light:
        return context.l10n.settingsLightMode;
      case ThemeMode.dark:
        return context.l10n.settingsDarkModeOption;
    }
  }

  /// 弹窗关闭后延迟释放控制器。
  ///
  /// `showDialog` 返回的 Future 在退场动画 **开始前** 就完成了，
  /// 此时立即 dispose 会让仍在重建中的 TextField / 滚轮访问已销毁的控制器，
  /// 触发 "A TextEditingController was used after being disposed" 断言。
  /// 等退场动画（约 250ms）结束后再释放即可。
  static void _disposeAfterDialog(ChangeNotifier controller) {
    Future.delayed(const Duration(milliseconds: 400), controller.dispose);
  }

  void _showUsernameDialog(BuildContext context) {
    final controller =
        TextEditingController(text: PreferencesService.instance.getUsername());
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.settingsUsernameDialog),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 20,
          decoration: InputDecoration(
            hintText: context.l10n.settingsUsernameHint,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            prefixIcon: const Icon(Icons.person_outlined),
          ),
          onSubmitted: (_) => _saveUsername(context, controller.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => _saveUsername(context, controller.text),
            child: Text(context.l10n.commonSave),
          ),
        ],
      ),
    ).then((_) => _disposeAfterDialog(controller));
  }

  Future<void> _saveUsername(BuildContext context, String username) async {
    // 文案与 Navigator 在 await 前取好：await 后 context 可能失效
    final savedText = context.l10n.settingsUsernameSaved;
    final navigator = Navigator.of(context);
    await PreferencesService.instance.setUsername(username);
    if (!mounted) return;
    setState(() {
      _username = PreferencesService.instance.getUsername();
    });
    navigator.pop();
    ScaffoldMessenger.of(this.context).showSnackBar(
      SnackBar(content: Text(savedText)),
    );
  }

  /// 语言行副标题：跟随系统时显示「跟随系统（简体中文）」，
  /// 手动选择时显示该语言自己的名字。
  String _getLanguageText(Locale? selected) {
    final l10n = context.l10n;
    final effective = selected ?? Localizations.localeOf(context);
    final native = localeNativeName(effective);
    if (selected == null) {
      return '${l10n.settingsLanguageSystem} · $native';
    }
    return native;
  }

  void _showLanguageDialog(BuildContext context) {
    final current = ref.read(appLocaleProvider);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.settingsLanguageDialog),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        // 17 种语言 + 「跟随系统」一共 18 行，手机屏幕放不下，
        // 用可滚动列表。
        //
        // 高度不能用「屏幕高度的 60%」这种写死比例：行高随系统
        // 字号变化，2× 字号时列表比可用空间高，最后一行
        // （Deutsch）会被从字形中间切断（docs/audit-2026-11-29 M-3）。
        // 改成「屏幕高度减去标题与按钮的估算占用」，并给一个下限，
        // 保证任何字号下最后一行都能滚进视野。
        content: SizedBox(
          width: double.maxFinite,
          height: min(
            MediaQuery.sizeOf(dialogContext).height * 0.62,
            MediaQuery.sizeOf(dialogContext).height -
                MediaQuery.viewInsetsOf(dialogContext).bottom -
                // 标题 + 内边距 + 对话框自身边距的估算
                200,
          ).clamp(180.0, double.infinity),
          child: ListView(
            shrinkWrap: true,
            primary: false,
            // 底部留出一行的高度：列表贴住对话框圆角时，
            // 最后一行会被圆角/裁剪层切掉半个字形
            //（docs/audit-2026-11-29 M-3 复验时仍能看到 'Français' 被切）。
            padding: const EdgeInsets.only(bottom: 56),
            children: [
              _LanguageOption(                label: dialogContext.l10n.settingsLanguageSystem,
                // 跟随系统时把「系统实际会用的语言」写出来，
                // 否则用户不知道选了它最后会是哪种语言。
                hint: localeNativeName(
                    Localizations.localeOf(context)),
                selected: current == null,
                onTap: () {
                  ref.read(appLocaleProvider.notifier).setLocale(null);
                  Navigator.pop(dialogContext);
                },
              ),
              const Divider(height: 1),
              for (final locale in appSupportedLocales)
                _LanguageOption(
                  label: localeNativeName(locale),
                  selected: current != null &&
                      current.languageCode == locale.languageCode &&
                      current.scriptCode == locale.scriptCode,
                  onTap: () {
                    ref.read(appLocaleProvider.notifier).setLocale(locale);
                    Navigator.pop(dialogContext);
                  },
                ),
              // 末尾留一行空白。
              //
              // 最后一项贴着对话框圆角时，会被裁剪层切掉半个字形
              // （'Français' 只露出上半截，docs/audit-2026-11-29 M-3）。
              // 用真实的子项而不是 ListView.padding：shrinkWrap 的
              // 列表里后者不起作用，实测仍被切。
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  void _showThemeModeDialog(BuildContext context) {
    final currentMode = ref.read(themeModeProvider);
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.settingsThemeDialog),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ThemeModeOption(
              title: context.l10n.settingsFollowSystem,
              value: ThemeMode.system,
              groupValue: currentMode,
              onChanged: (value) {
                ref.read(themeModeProvider.notifier).setThemeMode(value!);
                Navigator.pop(context);
              },
            ),
            _ThemeModeOption(
              title: context.l10n.settingsLightMode,
              value: ThemeMode.light,
              groupValue: currentMode,
              onChanged: (value) {
                ref.read(themeModeProvider.notifier).setThemeMode(value!);
                Navigator.pop(context);
              },
            ),
            _ThemeModeOption(
              title: context.l10n.settingsDarkModeOption,
              value: ThemeMode.dark,
              groupValue: currentMode,
              onChanged: (value) {
                ref.read(themeModeProvider.notifier).setThemeMode(value!);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 滚轮上下边缘的渐隐遮罩
  Widget _fadeEdge(BuildContext context, {required bool top}) {
    final surface = Theme.of(context).dialogTheme.backgroundColor ??
        Theme.of(context).colorScheme.surface;
    return IgnorePointer(
      child: Container(
        height: 26,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [surface, surface.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }

  void _showSleepTargetDialog(BuildContext context) {
    // 将 double 转换为索引（每个索引代表半小时）
    int selectedIndex = (_sleepTargetHour * 2).round();
    final wheelController = FixedExtentScrollController(
      initialItem: selectedIndex,
    );
    
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.l10n.settingsSleepDialog),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.l10n.settingsSleepDialogHint),
              const SizedBox(height: 16),
              // 时间选择器 - 半小时间隔
              //
              // 补上 iOS 滚轮的两个关键视觉元素：
              // 1. 选中项的高亮条（否则数字像是散落在空白里）
              // 2. 上下渐隐遮罩（让滚轮有「转动」的深度感）
              SizedBox(
                height: 156,
                child: Stack(
                  children: [
                    // 选中高亮条
                    Center(
                      child: Container(
                        height: 44,
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.09),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    // 滚轮
                    ListWheelScrollView.useDelegate(
                      itemExtent: 44,
                      diameterRatio: 1.6,
                      perspective: 0.003,
                      physics: const FixedExtentScrollPhysics(),
                      controller: wheelController,
                      onSelectedItemChanged: (index) {
                        setDialogState(() => selectedIndex = index);
                      },
                      childDelegate: ListWheelChildBuilderDelegate(
                        childCount: 48, // 24小时 * 2 = 48个半小时
                        builder: (context, index) {
                          final isSelected = index == selectedIndex;
                          final hour = index ~/ 2;
                          final minute = (index % 2) * 30;
                          final timeStr =
                              '$hour:${minute.toString().padLeft(2, '0')}';
                          return Center(
                            child: Text(
                              timeStr,
                              style: TextStyle(
                                fontSize: isSelected ? 21 : 17,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.6),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    // 上下渐隐
                    IgnorePointer(
                      child: Column(
                        children: [
                          _fadeEdge(context, top: true),
                          const Spacer(),
                          _fadeEdge(context, top: false),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.settingsSleepTarget(
                    _formatSleepTargetFromIndex(context, selectedIndex)),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () async {
                final targetHour = selectedIndex / 2.0;
                // 文案在 await 前取好：await 后 context 可能失效
                final savedText = context.l10n.settingsSleepSaved(
                    _formatSleepTarget(context, targetHour));
                final navigator = Navigator.of(context);
                await PreferencesService.instance
                    .setSleepTargetHour(targetHour);
                if (!mounted) return;
                setState(() => _sleepTargetHour = targetHour);
                navigator.pop();
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(content: Text(savedText)),
                );
              },
              child: Text(context.l10n.commonSave),
            ),
          ],
        ),
      ),
    ).then((_) => _disposeAfterDialog(wheelController));
  }
  
  /// 格式化睡眠目标显示（跟随语言，如「23:30前睡觉 / Asleep before 23:30」）
  String _formatSleepTarget(BuildContext context, double hour) {
    final h = hour.floor();
    final hasHalfHour = (hour - h) >= 0.5;
    final time = hasHalfHour
        ? '${h.toString().padLeft(2, '0')}:30'
        : '${h.toString().padLeft(2, '0')}:00';
    final l10n = context.l10n;
    final base = l10n.settingsBeforeTime(time);
    // 00:xx 是「次日凌晨」，需要点明，否则会被读成当晚 0 点前
    if (h == 0) return '$base (${l10n.settingsAfterMidnight})';
    return base;
  }

  /// 根据索引格式化睡眠目标显示（索引 = 半小时）
  String _formatSleepTargetFromIndex(BuildContext context, int index) {
    final hour = index ~/ 2;
    final minute = (index % 2) * 30;
    final time =
        '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
    return context.l10n.settingsBeforeTime(time);
  }

  /// 饮水目标显示：整数不带小数（1L / 1.5L），小数符号跟随语言
  String _formatLiters(double value) {
    return context.l10n.waterLiters(AppNumberFormat.compact(value));
  }

  void _showWaterTargetDialog(BuildContext context) {
    final controller = TextEditingController(text: _waterTargetLiters.toString());
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.settingsWaterDialog),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.settingsWaterDialogHint),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                hintText: context.l10n.settingsWaterHint,
                suffixText: 'L',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: const Icon(Icons.water_drop_outlined),
              ),
            ),
            const SizedBox(height: 12),
            // 快捷选项
            Wrap(
              spacing: 8,
              children: [0.5, 1.0, 1.5, 2.0].map((value) {
                return ActionChip(
                  label: Text(ltrNumber('${value}L')),
                  onPressed: () {
                    controller.text = value.toString();
                  },
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () async {
              // 接受语言的小数逗号（德语/法语/西语键盘打出来的是 "1,5"），
              // 否则 double.tryParse 返回 null，保存按钮看起来毫无反应。
              final raw = controller.text.trim().replaceAll(',', '.');
              final value = double.tryParse(raw);
              if (value == null || value <= 0) {
                // 与减重目标对话框保持一致：无效输入要明确提示，
                // 而不是让对话框静默停在那里（用户会反复点保存）。
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(context.l10n.settingsWaterGoalInvalid),
                  ),
                );
                return;
              }
              // 文案在 await 前取好：await 后 context 可能失效
              final savedText =
                  context.l10n.settingsWaterSaved(_formatLiters(value));
              final navigator = Navigator.of(context);
              await PreferencesService.instance.setWaterTargetLiters(value);
              if (!mounted) return;
              setState(() => _waterTargetLiters = value);
              navigator.pop();
              ScaffoldMessenger.of(this.context).showSnackBar(
                SnackBar(content: Text(savedText)),
              );
            },
            child: Text(context.l10n.commonSave),
          ),
        ],
      ),
    ).then((_) => _disposeAfterDialog(controller));
  }

  /// 格式化减重目标显示
  String _formatWeightGoal() {
    final goal = _weightGoal;
    if (goal == null) return context.l10n.settingsWeightGoalNotSet;
    // 显示用：小数符号跟随语言
    final target = AppNumberFormat.decimal1(goal.target);
    if (goal.deadline != null) {
      // 必须走本地化格式：手拼 yyyy-MM-dd 会原样漏到界面上
      // （德语「bis 2027-02-21」，阿语下还会方向反转）。
      final dateStr = AppDateUtils.formatDisplayDate(goal.deadline!);
      return context.l10n
          .settingsWeightGoalDeadline(target, dateStr);
    }
    return context.l10n.settingsWeightGoalTarget(target);
  }

  void _showWeightGoalDialog(BuildContext context) {
    final controller = TextEditingController(
      text: _weightGoal != null ? _weightGoal!.target.toStringAsFixed(1) : '',
    );
    DateTime? deadline = _weightGoal?.deadline;

    String formatDate(DateTime d) => AppDateUtils.formatDisplayDate(d);

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final colorScheme = Theme.of(context).colorScheme;
          return AlertDialog(
            title: Text(context.l10n.settingsWeightGoal),
            // 键盘弹出时对话框可能比可用高度还高：
            // 内容改为可滚动，否则底部按钮会被顶出屏幕。
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(context.l10n.settingsWeightGoalDialogHint),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: context.l10n.settingsWeightGoalLabel,
                    hintText: context.l10n.settingsWeightGoalExample,
                    suffixText: 'kg',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: const Icon(Icons.flag_outlined),
                  ),
                ),
                // 间距要够：TextField 的光标/选择手柄会向下垂出输入框，
                // 12 时手柄正好压住下一项 'Target date' 的浮动标签
                //（docs/audit-2026-11-29 M-4）。20 让两者彻底分开。
                const SizedBox(height: 20),
                // 目标日期选择
                InkWell(
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: deadline ?? now.add(const Duration(days: 90)),
                      firstDate: now,
                      lastDate: now.add(const Duration(days: 365 * 3)),
                    );
                    if (picked != null) {
                      setDialogState(() => deadline = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: context.l10n.settingsWeightGoalDate,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      prefixIcon: const Icon(Icons.event_outlined),
                    ),
                    child: Text(
                      deadline != null ? formatDate(deadline!) : context.l10n.settingsWeightGoalPickDate,
                      style: TextStyle(
                        color: deadline != null
                            ? colorScheme.onSurface
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              if (_weightGoal != null)
                TextButton(
                  onPressed: () async {
                    // 文案在 await 前取好：await 后 context 可能失效
                    final clearedText =
                        context.l10n.settingsWeightGoalCleared;
                    final navigator = Navigator.of(context);
                    await PreferencesService.instance
                        .setWeightGoal(null, null);
                    if (!mounted) return;
                    setState(() => _weightGoal = null);
                    ref.invalidate(weightGoalProvider);
                    navigator.pop();
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(content: Text(clearedText)),
                    );
                  },
                  child: Text(context.l10n.settingsWeightGoalClear,
                      style: const TextStyle(color: Colors.red)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.commonCancel),
              ),
              FilledButton(
                onPressed: () async {
                  final value = double.tryParse(controller.text.trim());
                  if (value == null || value <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content:
                              Text(context.l10n.settingsWeightGoalInvalid)),
                    );
                    return;
                  }
                  // 文案在 await 前取好：await 后 context 可能失效
                  final savedText = context.l10n.settingsWeightGoalSaved(
                      AppNumberFormat.decimal1(value));
                  final navigator = Navigator.of(context);
                  await PreferencesService.instance
                      .setWeightGoal(value, deadline);
                  if (!mounted) return;
                  setState(() => _weightGoal =
                      PreferencesService.instance.getWeightGoal());
                  ref.invalidate(weightGoalProvider);
                  navigator.pop();
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(content: Text(savedText)),
                  );
                },
                child: Text(context.l10n.commonSave),
              ),
            ],
          );
        },
      ),
    ).then((_) => _disposeAfterDialog(controller));
  }

  void _showExportFormatDialog() {
    final colorScheme = Theme.of(context).colorScheme;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.file_upload_rounded,
          color: colorScheme.primary,
          size: 48,
        ),
        title: Text(context.l10n.settingsExportDialog),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: ExportFormat.values.map((format) {
            return _ExportFormatOption(
              format: format,
              onTap: () {
                Navigator.pop(context);
                _exportData(format);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  /// 「从旧手机导入」面板：一条路径，两个按钮。
  ///
  /// 不弹确认框：这里已经用完整段落解释了会发生什么
  ///（导入会和现有记录合并，导入失败可以直接再选一次），
  /// 选文件本身就是「导入数据」的确认动作。
  void _showMoveToNewPhoneSheet() {
    HapticFeedback.lightImpact();
    final c = context.glowColors;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(GlowRadius.sheet)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.settingsImportFromOldPhone,
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.settingsImportFromOldPhoneSub,
                  style: TextStyle(
                    fontFamily: GlowFonts.body,
                    fontSize: 14,
                    height: 1.5,
                    color: c.inkSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                // 主按钮：已有 ZIP，直接选文件导入
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _importData(skipConfirm: true);
                    },
                    icon: const Icon(Icons.file_download_rounded),
                    label: Text(context.l10n.settingsImportFromOldPhoneRestore),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // 次按钮：还没有备份，先去导出
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _showExportFormatDialog();
                    },
                    icon: const Icon(Icons.file_upload_rounded),
                    label: Text(context.l10n.settingsExport),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _exportData(ExportFormat format) async {
    HapticFeedback.mediumImpact();
    
    // 显示提示：任务已在后台运行
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.l10n.settingsExportRunningFormat(format.label),
                ),
              ),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    
    try {
      // 任务会在后台执行，完成后通过 _onTaskUpdate 通知
      await ExportService.instance.exportAndShare(format: format);
    } catch (e) {
      // 错误已通过 BackgroundTaskService 处理
    }
  }

  /// [skipConfirm] 只给「从旧手机导入」用：那个入口点开的面板里
  /// 已经用完整段落解释过会发生什么，再弹一次确认就是重复提问。
  Future<void> _importData({bool skipConfirm = false}) async {
    // 文案在 await 前取好：await 后 context 可能失效
    final runningText = context.l10n.settingsImportRunningBody;
    if (!skipConfirm) {
      // 先显示确认对话框
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(
            Icons.merge_rounded,
            color: Theme.of(context).colorScheme.primary,
            size: 48,
          ),
          title: Text(context.l10n.settingsImportConfirmTitle),
          content: Text(context.l10n.settingsImportConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.settingsImportConfirm),
            ),
          ],
        ),
      );

      if (confirm != true) return;
    }
    
    HapticFeedback.mediumImpact();
    
    // 显示提示：任务已在后台运行
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(runningText)),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    
    try {
      final result = await ExportService.instance.importFromFile();

      if (mounted && result.success) {
        // 刷新不在这里做：导入是后台任务，用户可能在它完成前离开本页，
        // 那样 mounted 已经为 false，刷新会被跳过。
        // 统一由 main.dart 监听 BackgroundTaskService 的 import_ 任务完成事件。
        await _showImportResultDialog(result);
      }
      // 失败情况已通过 BackgroundTaskService 通知
    } catch (e) {
      // 错误已通过 BackgroundTaskService 处理
    }
  }

  Future<void> _showImportResultDialog(ImportResult result) async {
    final details = result.details;
    final colorScheme = Theme.of(context).colorScheme;
    
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.check_circle_rounded,
          color: colorScheme.primary,
          size: 48,
        ),
        title: Text(context.l10n.settingsImportSuccess),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.message,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            if (details != null) ...[
              const SizedBox(height: 16),
              _buildStatRow(context.l10n.settingsCountWeight, details.weightCount, Colors.blue),
              _buildStatRow(context.l10n.settingsCountSleep, details.sleepCount, Colors.purple),
              _buildStatRow(context.l10n.settingsCountWater, details.waterCount, Colors.cyan),
              _buildStatRow(context.l10n.settingsCountMeal, details.mealCount, Colors.orange),
              _buildStatRow(context.l10n.settingsCountExercise, details.exerciseCount, Colors.green),
              _buildStatRow(context.l10n.settingsCountImages, details.imageCount, Colors.pink),
            ],
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonDone),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow(String label, int count, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(label),
          const Spacer(),
          Text(
            '$count',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Future<void> _showDataStatistics() async {
    HapticFeedback.lightImpact();
    
    // 获取数据统计
    final counts = await DatabaseService.instance.getRecordCounts();
    
    if (!mounted) return;
    
    final colorScheme = Theme.of(context).colorScheme;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.storage_rounded,
          color: colorScheme.primary,
          size: 48,
        ),
        title: Text(context.l10n.overviewStatsTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatRow(context.l10n.settingsCountWeight, counts['weight_records'] ?? 0, Colors.blue),
            _buildStatRow(context.l10n.settingsCountSleep, counts['sleep_records'] ?? 0, Colors.purple),
            _buildStatRow(context.l10n.settingsCountWater, counts['water_records'] ?? 0, Colors.cyan),
            _buildStatRow(context.l10n.settingsCountMeal, counts['meal_records'] ?? 0, Colors.orange),
            _buildStatRow(context.l10n.settingsCountExercise, counts['exercise_records'] ?? 0, Colors.green),
            const Divider(height: 24),
            Row(
              children: [
                Text(
                  context.l10n.settingsTotal,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  context.l10n.settingsTotalRecords(
                      counts.values.fold(0, (a, b) => a + b)),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonClose),
          ),
        ],
      ),
    );
  }

  Future<void> _showStorageStatistics() async {
    HapticFeedback.lightImpact();
    
    // 获取存储统计
    final dbSize = await DatabaseService.instance.getDatabaseSize();
    final imagesSize = await FileService.instance.getImagesDirectorySize();
    final imagesCount = await FileService.instance.getImagesCount();
    final totalSize = dbSize + imagesSize;
    
    if (!mounted) return;
    
    final colorScheme = Theme.of(context).colorScheme;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.folder_rounded,
          color: colorScheme.primary,
          size: 48,
        ),
        title: Text(context.l10n.settingsStorageStats),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStorageRow(context.l10n.settingsStorageDatabase, dbSize,
                Colors.blue, Icons.storage_outlined),
            _buildStorageRow(context.l10n.settingsStorageImages, imagesSize,
                Colors.orange, Icons.photo_library_outlined,
                count: imagesCount),
            const Divider(height: 24),
            Row(
              children: [
                Text(
                  context.l10n.settingsStorageTotal,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  _formatFileSize(totalSize),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.commonClose),
          ),
        ],
      ),
    );
  }
  
  Widget _buildStorageRow(String label, int sizeInBytes, Color color, IconData icon, {int? count}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Text(label),
          if (count != null) ...[
            Text(
              context.l10n.settingsImageCount(count),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const Spacer(),
          Text(
            _formatFileSize(sizeInBytes),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
  
  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }
  
  /// 显示清除数据确认对话框（二次确认）
  Future<void> _showClearDataDialog() async {
    HapticFeedback.mediumImpact();
    
    final colorScheme = Theme.of(context).colorScheme;
    
    // 第一次确认
    final firstConfirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.warning_amber_rounded,
          color: colorScheme.error,
          size: 48,
        ),
        title: Text(context.l10n.settingsClearTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.settingsClearIntro,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 12),
            Text(context.l10n.settingsClearItemWeight),
            Text(context.l10n.settingsClearItemSleep),
            Text(context.l10n.settingsClearItemWater),
            Text(context.l10n.settingsClearItemMeal),
            Text(context.l10n.settingsClearItemExercise),
            SizedBox(height: 16),
            Text(
              context.l10n.settingsClearWarning,
              style: TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              // 显式指定前景色，否则会沿用主题的主色（紫），
              // 在红底上对比度极低，几乎看不清
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.settingsContinue),
          ),
        ],
      ),
    );
    
    if (firstConfirm != true || !mounted) return;
    
    // 第二次确认 - 要求输入确认文字
    final secondConfirm = await _showSecondConfirmDialog();
    
    if (secondConfirm != true || !mounted) return;
    
    // 执行清除操作
    await _clearAllData();
  }
  
  /// 第二次确认对话框 - 要求输入"删除"
  Future<bool?> _showSecondConfirmDialog() async {
    final controller = TextEditingController();
    final colorScheme = Theme.of(context).colorScheme;
    
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final isValid = controller.text == context.l10n.settingsTypeDeleteWord;
          
          return AlertDialog(
            icon: Icon(
              Icons.delete_forever_rounded,
              color: colorScheme.error,
              size: 48,
            ),
            title: Text(context.l10n.settingsFinalConfirm),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.l10n.settingsTypeDeletePrompt,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: context.l10n.settingsTypeDeleteHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isValid ? colorScheme.error : colorScheme.outline,
                        width: 2,
                      ),
                    ),
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.l10n.commonCancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: isValid ? colorScheme.error : colorScheme.surfaceContainerHighest,
                  foregroundColor: isValid ? colorScheme.onError : colorScheme.onSurfaceVariant,
                ),
                onPressed: isValid ? () => Navigator.pop(context, true) : null,
                child: Text(context.l10n.settingsConfirmDelete),
              ),
            ],
          );
        },
      ),
    );
    _disposeAfterDialog(controller);
    return result;
  }

  /// 执行清除所有数据操作
  Future<void> _clearAllData() async {
    final colorScheme = Theme.of(context).colorScheme;
    
    // 显示加载对话框
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: colorScheme.primary),
            const SizedBox(width: 24),
            Text(context.l10n.settingsClearing),
          ],
        ),
      ),
    );
    
    try {
      // 清除数据库数据
      await DatabaseService.instance.clearAllData();

      // 清除图片文件
      await FileService.instance.clearAllImages();

      // 记录都没了，植物不该还挂在窗台上 ——
      // 留着会让用户觉得数据没清干净。
      await ref.read(gardenNotifierProvider.notifier).clear();

      // 健康同步必须一起关掉，否则「清空」是假的：
      // user_preferences 不在被清的 5 张表里，health_sync_enabled
      // 仍然是 true；下一次冷启动/回前台就会从 Health Connect
      // 把最近 30 天的体重重新导回来，用户刚擦干净的页面
      // 又冒出「From Health Connect」的记录。
      await PreferencesService.instance.setHealthSyncEnabled(false);
      await PreferencesService.instance.clearHealthSyncIgnoredDates();

      // 与导入同理：直接清库绕过了 Notifier，
      // 不刷新的话各页面会继续显示已删除的数据。
      // 清库是前台同步完成的操作，这里直接刷新即可。
      await refreshAllModules(ref);

      if (!mounted) return;
      
      // 关闭加载对话框
      Navigator.pop(context);
      
      HapticFeedback.heavyImpact();
      
      // 显示成功提示
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 12),
              Text(context.l10n.settingsCleared),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.green.shade600,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      
      // 关闭加载对话框
      Navigator.pop(context);
      
      // 显示错误提示
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(child: Text(context.l10n.settingsClearFailed('$e'))),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade600,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _showPrivacyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.settingsPrivacyTitle),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.settingsPrivacyIntro,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 16),
              Text(context.l10n.settingsPrivacyPoint1),
              SizedBox(height: 8),
              Text(context.l10n.settingsPrivacyPoint2),
              SizedBox(height: 8),
              Text(context.l10n.settingsPrivacyPoint3),
              SizedBox(height: 8),
              Text(context.l10n.settingsPrivacyPoint4),
              SizedBox(height: 16),
              Text(
                context.l10n.settingsPrivacyOutro,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.settingsGotIt),
          ),
        ],
      ),
    );
  }
}

/// 动画设置卡片
class _AnimatedSettingsCard extends StatelessWidget {
  final Widget child;
  final Duration delay;

  const _AnimatedSettingsCard({
    required this.child,
    this.delay = Duration.zero,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: AnimationConfig.medium,
      curve: AnimationConfig.standardCurve,
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(0, 20 * (1 - value)),
          child: Opacity(
            opacity: value,
            child: child,
          ),
        );
      },
      child: Card(child: child),
    );
  }
}

/// 设置列表项 - 带触摸反馈
class _SettingsListTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;

  /// 破坏性操作（如清除所有数据）：整行使用错误语义色，
  /// 与普通设置项区分，避免用户误触
  final bool isDestructive;

  /// 图标的强调色。
  /// 设置页原来所有图标都是同一个中性灰，
  /// 与首页「模块色 + 浅色圆底」的语言断裂；
  /// 这里让每个条目带上自己的语义色。
  final Color? accentColor;

  const _SettingsListTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.showChevron = true,
    this.isDestructive = false,
    this.accentColor,
  });

  @override
  State<_SettingsListTile> createState() => _SettingsListTileState();
}

class _SettingsListTileState extends State<_SettingsListTile>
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
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.98,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: AnimationConfig.springCurve,
    ));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        );
      },
      child: Builder(builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        final danger = widget.isDestructive ? scheme.error : null;
        final accent = danger ?? widget.accentColor ?? scheme.onSurfaceVariant;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return ListTile(
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withOpacity(isDark ? 0.22 : 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(widget.icon, size: 19, color: accent),
          ),
          title: Text(widget.title, style: TextStyle(color: danger)),
          subtitle: widget.subtitle != null
              ? Text(
                  widget.subtitle!,
                  style: danger != null
                      ? TextStyle(color: danger.withValues(alpha: 0.75))
                      : null,
                )
              : null,
          trailing: widget.trailing ??
              (widget.showChevron && widget.onTap != null
                  ? Icon(Icons.chevron_right_rounded, color: danger)
                  : null),
          onTap: widget.onTap != null
              ? () {
                  _controller.forward().then((_) {
                    _controller.reverse();
                    HapticFeedback.lightImpact();
                    widget.onTap?.call();
                  });
                }
              : null,
        );
      }),
    );
  }
}

/// 主题模式选项 - 带动画
class _ThemeModeOption extends StatelessWidget {
  final String title;
  final ThemeMode value;
  final ThemeMode groupValue;
  final ValueChanged<ThemeMode?> onChanged;

  const _ThemeModeOption({
    required this.title,
    required this.value,
    required this.groupValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = value == groupValue;
    
    return AnimatedContainer(
      duration: AnimationConfig.fast,
      decoration: BoxDecoration(
        color: isSelected
            ? Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: RadioListTile<ThemeMode>(
        title: Text(title),
        value: value,
        groupValue: groupValue,
        onChanged: onChanged,
      ),
    );
  }
}

/// 导出格式选项
class _ExportFormatOption extends StatelessWidget {
  final ExportFormat format;
  final VoidCallback onTap;

  const _ExportFormatOption({
    required this.format,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                format == ExportFormat.zip 
                    ? Icons.folder_zip_outlined 
                    : Icons.table_chart_outlined,
                color: colorScheme.primary,
                size: 32,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      format.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      format.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 语言选项行：勾选当前语言
class _LanguageOption extends StatelessWidget {
  final String label;
  final String? hint;
  final bool selected;
  final VoidCallback onTap;

  const _LanguageOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      title: Text(
        label,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: selected ? colorScheme.primary : null,
        ),
      ),
      subtitle: hint == null ? null : Text(hint!),
      trailing: selected
          ? Icon(Icons.check_rounded, color: colorScheme.primary, size: 20)
          : null,
      onTap: onTap,
    );
  }
}

/// 脉冲心形动画 - 带烟花彩蛋（高性能版）
class _PulsingHeart extends StatefulWidget {
  final ColorScheme colorScheme;

  const _PulsingHeart({required this.colorScheme});

  @override
  State<_PulsingHeart> createState() => _PulsingHeartState();
}

class _PulsingHeartState extends State<_PulsingHeart>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _scaleAnimation;
  
  // 烟花相关 - 使用 OverlayEntry 避免重建整个组件树
  final List<OverlayEntry> _overlayEntries = [];
  final Random _random = Random();
  int _tapCount = 0;
  DateTime? _lastTapTime;
  
  // 扩展的 emoji 列表 - 更多种类
  static const List<String> _emojis = [
    // 爱心系列
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💖', 
    '💗', '💓', '💕', '💞', '💝', '💘', '❣️', '💟', '♥️',
    // 星星闪光
    '✨', '⭐', '🌟', '💫', '⚡', '🔥', '💥', '💢', '💦', '💨',
    // 庆祝
    '🎉', '🎊', '🎈', '🎁', '🎀', '🎇', '🎆', '🪅', '🎏', '🎐',
    // 自然
    '🌈', '🦋', '🐝', '🐞', '🌸', '🌺', '🌻', '🌷', '🌹', '💐',
    '🍀', '🌿', '🍃', '🍂', '🍁', '🌾', '☘️', '🪻', '🪷', '🌼',
    // 水果
    '🍎', '🍊', '🍋', '🍇', '🍓', '🍒', '🍑', '🥭', '🍍', '🥝',
    '🫐', '🍈', '🍉', '🍌', '🥥', '🍏', '🍐', '🫒',
    // 甜点
    '🍰', '🎂', '🧁', '🍩', '🍪', '🍫', '🍬', '🍭', '🍮', '🍯',
    // 动物
    '🐱', '🐶', '🐰', '🐻', '🐼', '🦊', '🦁', '🐯', '🦄', '🐸',
    '🐥', '🐣', '🦔', '🐿️', '🦜', '🦩', '🦚', '🐳', '🐬', '🦈',
    // 表情
    '😊', '🥰', '😍', '🤩', '😘', '😻', '💀', '👻', '👽', '🤖',
    // 天气
    '☀️', '🌙', '⭐', '🌤️', '🌧️', '❄️', '🌊', '🔮', '🪐', '🌍',
    // 其他可爱物品
    '🎵', '🎶', '🎤', '🎸', '🎹', '🥁', '🎨', '🖼️', '🎭', '🎪',
    '💎', '💍', '👑', '🏆', '🥇', '🎖️', '🏅', '🎗️', '🧸', '🪆',
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 1.1,
    ).animate(CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    ));
    
    _pulseController.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    // 清理所有 overlay
    for (final entry in _overlayEntries) {
      entry.remove();
    }
    _overlayEntries.clear();
    super.dispose();
  }
  
  void _onTap() {
    final now = DateTime.now();
    
    // 检测快速点击（500ms 内）
    if (_lastTapTime != null && now.difference(_lastTapTime!).inMilliseconds < 500) {
      _tapCount++;
    } else {
      _tapCount = 1;
    }
    _lastTapTime = now;
    
    // 快速点击 3 次触发烟花
    if (_tapCount >= 3) {
      _triggerFireworks();
      _tapCount = 0;
    }
    
    HapticFeedback.lightImpact();
  }
  
  void _triggerFireworks() {
    HapticFeedback.heavyImpact();
    
    // 获取当前位置
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final position = box.localToGlobal(Offset(box.size.width / 2, box.size.height / 2));
    
    // 一次性生成所有粒子数据（减少 setState 调用）
    final particleCount = 12 + _random.nextInt(8);
    
    for (int i = 0; i < particleCount; i++) {
      // 错开启动时间但不使用 Future.delayed
      Future.microtask(() {
        if (!mounted) return;
        _createParticleOverlay(position, i * 15);
      });
    }
  }
  
  void _createParticleOverlay(Offset center, int delayMs) {
    final emoji = _emojis[_random.nextInt(_emojis.length)];
    final angle = _random.nextDouble() * 2 * pi;
    final distance = 60 + _random.nextDouble() * 80;
    final duration = 600 + _random.nextInt(300);
    final startScale = 0.6 + _random.nextDouble() * 0.4;
    
    late OverlayEntry entry;
    
    entry = OverlayEntry(
      builder: (context) => _ParticleWidget(
        emoji: emoji,
        center: center,
        angle: angle,
        distance: distance,
        duration: duration,
        delayMs: delayMs,
        startScale: startScale,
        onComplete: () {
          entry.remove();
          _overlayEntries.remove(entry);
        },
      ),
    );
    
    _overlayEntries.add(entry);
    Overlay.of(context).insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      height: 100,
      child: Center(
        child: GestureDetector(
          onTap: _onTap,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: widget.colorScheme.primaryContainer.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.favorite_rounded,
                size: 32,
                color: widget.colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 单个粒子 Widget - 独立动画控制器，性能更好
class _ParticleWidget extends StatefulWidget {
  final String emoji;
  final Offset center;
  final double angle;
  final double distance;
  final int duration;
  final int delayMs;
  final double startScale;
  final VoidCallback onComplete;

  const _ParticleWidget({
    required this.emoji,
    required this.center,
    required this.angle,
    required this.distance,
    required this.duration,
    required this.delayMs,
    required this.startScale,
    required this.onComplete,
  });

  @override
  State<_ParticleWidget> createState() => _ParticleWidgetState();
}

class _ParticleWidgetState extends State<_ParticleWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.duration),
    );
    
    // 延迟启动
    if (widget.delayMs > 0) {
      Future.delayed(Duration(milliseconds: widget.delayMs), _start);
    } else {
      _start();
    }
  }
  
  void _start() {
    if (!mounted) return;
    setState(() => _started = true);
    _controller.forward().then((_) {
      if (mounted) {
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return const SizedBox.shrink();
    
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        
        // 使用更简单的缓动函数
        final easeOut = 1 - (1 - t) * (1 - t);
        
        // 位置
        final dx = cos(widget.angle) * widget.distance * easeOut;
        final dy = sin(widget.angle) * widget.distance * easeOut - 30 * easeOut;
        
        // 缩放和透明度
        final scale = widget.startScale * (t < 0.3 ? 1 + t : 1.3 - t * 0.8);
        final opacity = (1 - t * t).clamp(0.0, 1.0);
        
        return Positioned(
          left: widget.center.dx + dx - 14,
          top: widget.center.dy + dy - 14,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: child,
            ),
          ),
        );
      },
      child: Text(
        widget.emoji,
        style: const TextStyle(fontSize: 24),
      ),
    );
  }
}
