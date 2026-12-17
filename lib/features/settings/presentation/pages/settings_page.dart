import 'dart:async';
import 'dart:math';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;
import 'package:glow_app/core/services/app_system_channel.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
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
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/features/fasting/presentation/fasting_sheet.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';
import 'package:glow_app/data/models/weight_record.dart';

/// 设置页面 - 带流畅动画
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  ProviderSubscription<AsyncValue<List<WeightRecord>>>? _weightSub;
  double _sleepTargetHour = PreferencesService.defaultSleepTargetHour;
  double _waterTargetLiters = PreferencesService.defaultWaterTargetLiters;
  WeightGoal? _weightGoal;

  /// 健康平台同步状态（设置页展示用）
  bool _healthSyncEnabled = false;
  DateTime? _healthSyncLastAt;
  bool _healthSyncBusy = false;
  bool _launchToCamera = false;
  DateTime? _lastBackupAt;

  @override
  void initState() {
    super.initState();
    _loadSettings();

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

  Future<void> _loadSettings() async {
    await PreferencesService.instance.init();
    if (!mounted) return;
    setState(() {
      _sleepTargetHour = PreferencesService.instance.getSleepTargetHour();
      _waterTargetLiters = PreferencesService.instance.getWaterTargetLiters();
      _weightGoal = PreferencesService.instance.getWeightGoal();
      _healthSyncEnabled =
          PreferencesService.instance.getHealthSyncEnabled();
      _healthSyncLastAt = PreferencesService.instance.getHealthSyncLastAt();
      _launchToCamera = PreferencesService.instance.getLaunchToCamera();
      _lastBackupAt = PreferencesService.instance.getLastBackupAt();
    });
  }

  /// 「上次备份」显示用：月日 + 跟随系统 12/24 小时制的钟点。
  String _formatBackupTime(BuildContext context, DateTime at) {
    final local = at.toLocal();
    return '${AppDateUtils.formatMonthDay(local)} ${AppDateUtils.formatClock(context, local)}';
  }

  @override
  void dispose() {
    _weightSub?.close();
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
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.settingsHealthSyncReadOnlyNote),
              const SizedBox(height: 12),
              Text(context.l10n.settingsHealthSyncTurnOffSub),
            ],
          ),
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
    // 只关本地开关、却把系统里的授权留着，等于「说关闭了其实还能读」。
    await ref.read(healthSyncServiceProvider).revokeReadAccess();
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
        case HealthSyncAvailability.error:
          message = context.l10n.settingsHealthSyncTryAgain;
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
    final fastingConfig = ref.watch(fastingNotifierProvider);
    final weightUnit = ref.watch(weightUnitProvider);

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
                accentColor: GlowColors.coral,
                title: context.l10n.settingsUsername,
                // 不能读缓存在 state 里的 _username：默认用户名是
                // 按语言取的（health 达人 / Healthy Friend / …），
                // 切语言后 state 不会自动重算，这一行会停在上一种语言。
                // build 时现取，跟随 AppLocales.current 即时更新。
                subtitle: PreferencesService.instance.hasCustomUsername()
                    ? PreferencesService.instance.getUsername()
                    : context.l10n.settingsUsernameUnset,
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
                    accentColor: GlowColors.sleep,
                    title: context.l10n.settingsSleepGoal,
                    subtitle: formatSleepTargetLabel(_sleepTargetHour),
                    onTap: () => _showSleepTargetDialog(context),
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.water_drop_outlined,
                    accentColor: GlowColors.water,
                    title: context.l10n.settingsWaterGoal,
                    subtitle: context.l10n.settingsWaterGoalSubtitle(
                        _formatLiters(_waterTargetLiters)),
                    onTap: () => _showWaterTargetDialog(context),
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.flag_outlined,
                    accentColor: GlowColors.weight,
                    title: context.l10n.settingsWeightGoal,
                    subtitle: _formatWeightGoal(weightUnit),
                    onTap: () => _showWeightGoalDialog(context),
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.timelapse_rounded,
                    accentColor: GlowColors.honey,
                    title: context.l10n.fastingTitle,
                    subtitle: fastingConfig.enabled
                        ? ltrNumber(
                            '${fastingConfig.startTimeText}–${fastingConfig.endTimeText} · ${fastingConfig.ratioLabel}',
                          )
                        : context.l10n.fastingOff,
                    trailing: Switch.adaptive(
                      value: fastingConfig.enabled,
                      activeTrackColor: GlowColors.coral,
                      onChanged: (value) {
                        HapticFeedback.selectionClick();
                        ref
                            .read(fastingNotifierProvider.notifier)
                            .setEnabled(value);
                      },
                    ),
                    onTap: () => showFastingSheet(context),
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
                        accentColor: GlowColors.honey,
                        title: context.l10n.settingsExport,
                        subtitle: hasExportTask
                            ? context.l10n.settingsExportRunning
                            : _lastBackupAt != null
                                ? '${context.l10n.settingsExportSubtitle}\n'
                                    '${context.l10n.settingsExportLastBackup(_formatBackupTime(context, _lastBackupAt!))}'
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
                        accentColor: GlowColors.weight,
                        title: context.l10n.settingsImportFromOldPhone,
                        subtitle:
                            context.l10n.settingsImportFromOldPhoneTileSub,
                        onTap: _showMoveToNewPhoneSheet,
                      ),
                      const Divider(height: 1),
                      // 导入数据
                      _SettingsListTile(
                        icon: Icons.file_download_outlined,
                        accentColor: GlowColors.water,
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
                      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
                        _SettingsListTile(
                          icon: Icons.monitor_heart_outlined,
                          accentColor: GlowColors.coral,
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
                      ],
                      // 查看记录统计
                      _SettingsListTile(
                        icon: Icons.storage_outlined,
                        accentColor: GlowColors.sleep,
                        title: context.l10n.settingsRecordStats,
                        subtitle: context.l10n.settingsRecordStatsSub,
                        onTap: _showDataStatistics,
                      ),
                      const Divider(height: 1),
                      // 查看存储统计
                      _SettingsListTile(
                        icon: Icons.folder_outlined,
                        accentColor: GlowColors.exercise,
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
                    accentColor: GlowColors.sleep,
                    title: context.l10n.settingsDarkMode,
                    subtitle: _getThemeModeText(themeMode),
                    onTap: () => _showThemeModeDialog(context),
                  ),
                  const Divider(height: 1),
                  // 语言入口放在「外观」下：两者都是与内容无关的界面偏好，
                  // 用户找「换语言」时通常也会先看外观/通用设置。
                  _SettingsListTile(
                    icon: Icons.translate_rounded,
                    accentColor: GlowColors.water,
                    title: context.l10n.settingsLanguage,
                    subtitle: _getLanguageText(appLocale),
                    onTap: () => _showLanguageDialog(context),
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.straighten_outlined,
                    accentColor: GlowColors.weight,
                    title: context.l10n.settingsWeightUnit,
                    subtitle: weightUnit.localizedSymbol,
                    onTap: () => _showWeightUnitDialog(context),
                  ),
                  if (!kIsWeb) ...[
                    const Divider(height: 1),
                    _SettingsListTile(
                      icon: Icons.photo_camera_outlined,
                      accentColor: GlowColors.coral,
                      title: context.l10n.settingsLaunchCamera,
                      subtitle: context.l10n.settingsLaunchCameraSub,
                      showChevron: false,
                      trailing: Switch.adaptive(
                        value: _launchToCamera,
                        activeTrackColor: GlowColors.coral,
                        onChanged: (value) async {
                          HapticFeedback.selectionClick();
                          setState(() => _launchToCamera = value);
                          await PreferencesService.instance
                              .setLaunchToCamera(value);
                        },
                      ),
                      onTap: () async {
                        final next = !_launchToCamera;
                        setState(() => _launchToCamera = next);
                        await PreferencesService.instance
                            .setLaunchToCamera(next);
                      },
                    ),
                  ],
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
                    // 与 pubspec.yaml 的 version 保持一致（1.0.0）。
                    // 版本号变了记得同步这里。
                    trailing: Text(
                      '1.0.0',
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                    showChevron: false,
                  ),
                  const Divider(height: 1),
                  _SettingsListTile(
                    icon: Icons.privacy_tip_outlined,
                    accentColor: GlowColors.exercise,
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
    final initial = PreferencesService.instance.getUsername();
    final controller = TextEditingController(text: initial)
      // 打开即全选：想改名的人大多是整段替换，而不是在默认名
      // 后面一个字一个字地删。
      ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.settingsUsernameDialog),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 20,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: context.l10n.settingsUsernameHint,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            prefixIcon: const Icon(Icons.person_outlined),
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                      onPressed: controller.clear,
                    ),
            ),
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
    final trimmed = username.trim();
    final displayName = trimmed.isEmpty
        ? AppLocales.current.defaultUsername
        : trimmed;
    final savedText =
        context.l10n.settingsUsernameSavedName(displayName);
    final navigator = Navigator.of(context);
    await PreferencesService.instance.setUsername(username);
    if (!mounted) return;
    setState(() {});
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
    final scrollController = ScrollController();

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
          child: Scrollbar(
            controller: scrollController,
            child: ListView(
            controller: scrollController,
            shrinkWrap: true,
            primary: false,
            // 底部留出一行的高度：列表贴住对话框圆角时，
            // 最后一行会被圆角/裁剪层切掉半个字形
            //（docs/audit-2026-11-29 M-3 复验时仍能看到 'Français' 被切）。
            padding: const EdgeInsets.only(bottom: 56),
            children: [
              _LanguageOption(
                label: dialogContext.l10n.settingsLanguageSystem,
                // 跟随系统时把「系统实际会用的语言」写出来，
                // 否则用户不知道选了它最后会是哪种语言。
                hint: localeNativeName(
                  WidgetsBinding.instance.platformDispatcher.locale,
                ),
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
      ),
    ).then((_) => _disposeAfterDialog(scrollController));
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
        Theme.of(context).colorScheme.surfaceContainerHigh;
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
          scrollable: true,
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
                              '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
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
                    formatSleepTargetLabel(selectedIndex / 2.0)),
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
                    formatSleepTargetLabel(targetHour));
                final navigator = Navigator.of(context);
                await PreferencesService.instance
                    .setSleepTargetHour(targetHour);
                ref.invalidate(habitTargetsProvider);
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

  /// 饮水目标显示：整数不带小数（1L / 1.5L），小数符号跟随语言
  String _formatLiters(double value) {
    return context.l10n.waterLiters(AppNumberFormat.compact(value));
  }

  void _showWeightUnitDialog(BuildContext context) {
    final currentUnit = ref.read(weightUnitProvider);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.settingsWeightUnit),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final unit in WeightUnit.values)
              RadioListTile<WeightUnit>(
                value: unit,
                groupValue: currentUnit,
                title: Text(unit.localizedSymbol),
                onChanged: (value) {
                  if (value != null) {
                    ref.read(weightUnitProvider.notifier).setUnit(value);
                  }
                  Navigator.pop(dialogContext);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showWaterTargetDialog(BuildContext context) {
    final controller = TextEditingController(text: _waterTargetLiters.toString());
    String? errorText;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.l10n.settingsWaterDialog),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.l10n.settingsWaterDialogHint),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  if (errorText != null) {
                    setDialogState(() => errorText = null);
                  }
                },
                decoration: InputDecoration(
                  hintText: context.l10n.settingsWaterHint,
                  errorText: errorText,
                  errorMaxLines: 2,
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
                runSpacing: 6,
                children: [0.5, 1.0, 1.5, 2.0].map((value) {
                  return ActionChip(
                    label: Text(_formatLiters(value)),
                    onPressed: () {
                      controller.text = value.toString();
                      if (errorText != null) {
                        setDialogState(() => errorText = null);
                      }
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
                if (value == null || value <= 0 || value > 20) {
                  setDialogState(() {
                    errorText = context.l10n.settingsWaterGoalInvalid;
                  });
                  return;
                }
                // 文案在 await 前取好：await 后 context 可能失效
                final savedText =
                    context.l10n.settingsWaterSaved(_formatLiters(value));
                final navigator = Navigator.of(context);
                await PreferencesService.instance.setWaterTargetLiters(value);
                ref.invalidate(habitTargetsProvider);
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
      ),
    ).then((_) => _disposeAfterDialog(controller));
  }

  /// 格式化减重目标显示
  String _formatWeightGoal(WeightUnit unit) {
    final goal = _weightGoal;
    if (goal == null) return context.l10n.settingsWeightGoalNotSet;
    // 显示用：小数符号跟随语言
    final target = unit.formatValue(goal.target);
    if (goal.deadline != null) {
      // 必须走本地化格式：手拼 yyyy-MM-dd 会原样漏到界面上
      // （德语「bis 2027-02-21」，阿语下还会方向反转）。
      final dateStr = AppDateUtils.formatDisplayDate(goal.deadline!);
      return context.l10n
          .settingsWeightGoalDeadlineUnit(target, unit.localizedSymbol, dateStr);
    }
    return context.l10n.settingsWeightGoalTargetUnit(target, unit.localizedSymbol);
  }

  void _showWeightGoalDialog(BuildContext context) {
    final unit = ref.read(weightUnitProvider);
    final controller = TextEditingController(
      text: _weightGoal != null
          ? unit.fromKg(_weightGoal!.target).toStringAsFixed(1)
          : '',
    );
    DateTime? deadline = _weightGoal?.deadline;
    String? errorText;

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
                  onChanged: (_) {
                    if (errorText != null) {
                      setDialogState(() => errorText = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: context.l10n.settingsWeightGoalLabel,
                    hintText: unit == WeightUnit.kg
                        ? context.l10n.settingsWeightGoalExample
                        : '132.0',
                    errorText: errorText,
                    errorMaxLines: 2,
                    suffixText: unit.localizedSymbol,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    prefixIcon: const Icon(Icons.flag_outlined),
                  ),
                ),
                // 间距要够：TextField 的光标/选择手柄会向下垂出输入框，
                // 12 时手柄正好压住下一项 'Target date' 的浮动标签
                //（docs/audit-2026-11-29 M-4）。20 让两者彻底分开。
                const SizedBox(height: 20),
                // 目标日期选择（支持单独清除已选日期）
                InkWell(
                  onTap: () async {
                    final now = DateTime.now();
                    final firstDate = DateTime(now.year, now.month, now.day);
                    final lastDate = firstDate.add(const Duration(days: 365 * 3));
                    final candidate =
                        deadline ?? firstDate.add(const Duration(days: 90));
                    final initial = candidate.isBefore(firstDate)
                        ? firstDate
                        : (candidate.isAfter(lastDate) ? lastDate : candidate);
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: initial,
                      firstDate: firstDate,
                      lastDate: lastDate,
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
                      suffixIcon: deadline != null
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              tooltip: context.l10n.settingsWeightGoalClear,
                              onPressed: () =>
                                  setDialogState(() => deadline = null),
                            )
                          : null,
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
                      style: TextStyle(color: colorScheme.error)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.commonCancel),
              ),
              FilledButton(
                onPressed: () async {
                  final raw = controller.text.trim().replaceAll(',', '.');
                  final value = double.tryParse(raw);
                  if (value == null ||
                      value < unit.minDisplay ||
                      value > unit.maxDisplay) {
                    setDialogState(() {
                      errorText = context.l10n.settingsWeightGoalInvalid;
                    });
                    return;
                  }
                  final valueKg = unit.toKg(value);
                  // 文案在 await 前取好：await 后 context 可能失效
                  final savedText = context.l10n.settingsWeightGoalSavedUnit(
                    AppNumberFormat.decimal1(value),
                    unit.localizedSymbol,
                  );
                  final navigator = Navigator.of(context);
                  await PreferencesService.instance
                      .setWeightGoal(valueKg, deadline);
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
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          Icons.file_upload_rounded,
          color: colorScheme.primary,
          size: 48,
        ),
        title: Text(dialogContext.l10n.settingsExportDialog),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final format in ExportFormat.values)
              _ExportFormatOption(
                format: format,
                onShare: () {
                  Navigator.pop(dialogContext);
                  _exportData(format);
                },
                onSaveToDevice: () {
                  Navigator.pop(dialogContext);
                  _exportAndSaveToDevice(format);
                },
              ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_open_rounded,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    dialogContext.l10n.settingsExportUnencryptedNote,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(dialogContext.l10n.commonCancel),
          ),
        ],
      ),
    );
  }

  /// 「从旧手机导入」面板：一条路径，两个按钮。
  void _showMoveToNewPhoneSheet() {
    HapticFeedback.lightImpact();
    final c = context.glowColors;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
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
                // 主按钮：已有 ZIP，直接选文件导入。
                // 仍然走确认框：换机是低频且不可撤销的操作，
                // 「导入会和现有记录合并、冲突以备份为准」值得在选文件前再看一眼。
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _importData();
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

  /// 导出结果提示：先收起系统「任务完成」提示，避免两条叠在一起。
  void _showResultSnackBar(
    String message, {
    Color? backgroundColor,
    IconData? icon,
    SnackBarAction? action,
    Duration duration = const Duration(seconds: 4),
  }) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final fg = backgroundColor != null
        ? (ThemeData.estimateBrightnessForColor(backgroundColor) ==
                Brightness.dark
            ? Colors.white
            : Colors.black87)
        : null;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: fg, size: 20),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(message)),
          ],
        ),
        action: action,
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: duration,
      ),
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
      final status =
          await ExportService.instance.exportAndShare(format: format);
      if (!mounted) return;
      if (status == ShareResultStatus.dismissed) {
        _showResultSnackBar(context.l10n.settingsExportCancelled);
      } else {
        // 成功或系统无法回报结果：刷新「上次备份」时间。
        await _loadSettings();
      }
    } catch (e) {
      // 错误已通过 BackgroundTaskService 通知
    }
  }

  /// 导出并把文件保存到用户选择的本机位置（不经过分享面板）。
  Future<void> _exportAndSaveToDevice(ExportFormat format) async {
    HapticFeedback.mediumImpact();
    try {
      final fileName =
          await ExportService.instance.exportAndSaveToDevice(format: format);
      if (!mounted) return;
      if (fileName == null) {
        _showResultSnackBar(context.l10n.settingsExportCancelled);
        return;
      }
      await _loadSettings();
      if (!mounted) return;
      _showResultSnackBar(
        context.l10n.settingsExportSavedTo(fileName),
        backgroundColor: GlowColors.successText,
        icon: Icons.check_circle,
      );
    } catch (e) {
      if (!mounted) return;
      _showResultSnackBar(
        context.l10n.settingsExportSaveFailed,
        backgroundColor: Theme.of(context).colorScheme.error,
        icon: Icons.error_outline,
        duration: const Duration(seconds: 5),
      );
    }
  }

  Future<void> _importData() async {
    // 文案在 await 前取好：await 后 context 可能失效
    final runningText = context.l10n.settingsImportRunningBody;
    // 先显示确认对话框：所有入口（导入数据 / 换机恢复）行为一致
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
    
    HapticFeedback.mediumImpact();

    try {
      final result = await ExportService.instance.importFromFile(
        onFilePicked: () {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const SizedBox(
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
        },
      );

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
              if (DateTime.tryParse(details.exportTime ?? '') != null) ...[
                const SizedBox(height: 6),
                Text(
                  context.l10n.settingsImportBackupFrom(
                    _formatBackupTime(
                        context, DateTime.parse(details.exportTime!)),
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _buildStatRow(context.l10n.settingsCountWeight, details.weightCount, GlowColors.weight),
              _buildStatRow(context.l10n.settingsCountSleep, details.sleepCount, GlowColors.sleep),
              _buildStatRow(context.l10n.settingsCountWater, details.waterCount, GlowColors.water),
              _buildStatRow(context.l10n.settingsCountMeal, details.mealCount, GlowColors.meal),
              _buildStatRow(context.l10n.settingsCountExercise, details.exerciseCount, GlowColors.exercise),
              _buildStatRow(context.l10n.settingsCountImages, details.imageCount, GlowColors.honey),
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
            _buildStatRow(context.l10n.settingsCountWeight, counts['weight_records'] ?? 0, GlowColors.weight),
            _buildStatRow(context.l10n.settingsCountSleep, counts['sleep_records'] ?? 0, GlowColors.sleep),
            _buildStatRow(context.l10n.settingsCountWater, counts['water_records'] ?? 0, GlowColors.water),
            _buildStatRow(context.l10n.settingsCountMeal, counts['meal_records'] ?? 0, GlowColors.meal),
            _buildStatRow(context.l10n.settingsCountExercise, counts['exercise_records'] ?? 0, GlowColors.exercise),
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
                GlowColors.water, Icons.storage_outlined),
            _buildStorageRow(context.l10n.settingsStorageImages, imagesSize,
                GlowColors.meal, Icons.photo_library_outlined,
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
  ///
  /// 返回的枚举决定用户是否勾选了「同时把设置恢复为默认」。
  Future<void> _showClearDataDialog() async {
    HapticFeedback.mediumImpact();

    final colorScheme = Theme.of(context).colorScheme;
    var alsoResetSettings = false;

    // 第一次确认
    final firstConfirm = await showDialog<_ClearDataChoice>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          icon: Icon(
            Icons.warning_amber_rounded,
            color: colorScheme.error,
            size: 48,
          ),
          title: Text(dialogContext.l10n.settingsClearTitle),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dialogContext.l10n.settingsClearIntro,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 12),
              for (final item in [
                dialogContext.l10n.settingsClearItemWeight,
                dialogContext.l10n.settingsClearItemSleep,
                dialogContext.l10n.settingsClearItemWater,
                dialogContext.l10n.settingsClearItemMeal,
                dialogContext.l10n.settingsClearItemExercise,
                '• ${dialogContext.l10n.plantSectionLabel}',
                '• ${dialogContext.l10n.fastingTitle}',
              ])
                Text(item),
              const SizedBox(height: 12),
              Text(
                dialogContext.l10n.settingsClearKeepsNote,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              // 想连设置一起清的人可以勾上；不勾就是「只清记录」，
              // 和以前的行为一致。
              CheckboxListTile(
                value: alsoResetSettings,
                onChanged: (v) =>
                    setDialogState(() => alsoResetSettings = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: Text(dialogContext.l10n.settingsClearAlsoResetSettings),
                subtitle: Text(
                  dialogContext.l10n.settingsClearAlsoResetSettingsSub,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Divider(height: 20),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.pop(dialogContext, _ClearDataChoice.exportFirst);
                  },
                  icon: const Icon(Icons.file_upload_outlined, size: 18),
                  label: Text(dialogContext.l10n.settingsClearExportFirst),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                dialogContext.l10n.settingsClearWarning,
                style: TextStyle(
                  color: colorScheme.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, _ClearDataChoice.cancel),
              child: Text(dialogContext.l10n.commonCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                // 显式指定前景色，否则会沿用主题的主色（紫），
                // 在红底上对比度极低，几乎看不清
                foregroundColor: colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(
                dialogContext,
                alsoResetSettings
                    ? _ClearDataChoice.confirmAndResetSettings
                    : _ClearDataChoice.confirm,
              ),
              child: Text(dialogContext.l10n.settingsContinue),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (firstConfirm == _ClearDataChoice.exportFirst) {
      // 先备份：导出走完再回来（用户可再次进入清除流程）
      _showExportFormatDialog();
      return;
    }
    if (firstConfirm == null || firstConfirm == _ClearDataChoice.cancel) return;

    final resetSettings =
        firstConfirm == _ClearDataChoice.confirmAndResetSettings;

    // 第二次确认 - 要求输入确认文字
    final secondConfirm = await _showSecondConfirmDialog();

    if (secondConfirm != true || !mounted) return;

    // 执行清除操作
    await _clearAllData(alsoResetSettings: resetSettings);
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
          final isValid = controller.text.trim().toLowerCase() ==
              context.l10n.settingsTypeDeleteWord.trim().toLowerCase();

          return AlertDialog(
            scrollable: true,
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
  Future<void> _clearAllData({bool alsoResetSettings = false}) async {
    final colorScheme = Theme.of(context).colorScheme;
    
    // 显示加载对话框（禁止返回键提前关闭）
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: colorScheme.primary),
              const SizedBox(width: 24),
              Expanded(child: Text(context.l10n.settingsClearing)),
            ],
          ),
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
      await ref.read(fastingNotifierProvider.notifier).clear();

      // 健康同步必须一起关掉，否则「清空」是假的：
      // user_preferences 不在被清的 5 张表里，health_sync_enabled
      // 仍然是 true；下一次冷启动/回前台就会从 Health Connect
      // 把最近 30 天的体重重新导回来，用户刚擦干净的页面
      // 又冒出「From Health Connect」的记录。
      final healthWasEnabled =
          PreferencesService.instance.getHealthSyncEnabled();
      await PreferencesService.instance.setHealthSyncEnabled(false);
      await PreferencesService.instance.clearHealthSyncIgnoredDates();
      if (healthWasEnabled) {
        // 同样撤销系统里的读取授权，而不是只关本地开关。
        await ref.read(healthSyncServiceProvider).revokeReadAccess();
      }

      if (alsoResetSettings) {
        // 用户名、目标、语言、主题、单位、花园、断食、备份提醒等
        // 全部回到默认。主题/语言/单位由随后的 refreshAllModules 重建。
        await PreferencesService.instance.resetSettingsToDefaults();
      }
      await _loadSettings();

      // 与导入同理：直接清库绕过了 Notifier，
      // 不刷新的话各页面会继续显示已删除的数据。
      // 清库是前台同步完成的操作，这里直接刷新即可。
      await refreshAllModules(ref);

      if (!mounted) return;
      
      // 关闭加载对话框
      Navigator.pop(context);
      
      HapticFeedback.heavyImpact();
      
      // 显示成功提示。相机/相册权限是系统层授予的，清除数据不会
      // 自动收回，所以给一个直达系统设置的入口（而不是口头承诺）。
      final l10n = context.l10n;
      final canOpenSettings = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  canOpenSettings
                      ? l10n.settingsClearedWithPermissions
                      : l10n.settingsCleared,
                ),
              ),
            ],
          ),
          action: canOpenSettings
              ? SnackBarAction(
                  label: l10n.settingsOpenSystemSettings,
                  textColor: Colors.white,
                  onPressed: () => AppSystemChannel.openAppSettings(),
                )
              : null,
          behavior: SnackBarBehavior.floating,
          backgroundColor: GlowColors.successText,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 6),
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
          backgroundColor: Theme.of(context).colorScheme.error,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _showPrivacyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        final l10n = dialogContext.l10n;
        final colorScheme = Theme.of(dialogContext).colorScheme;
        Widget bullet(String text) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: TextStyle(color: colorScheme.primary)),
                  Expanded(child: Text(text)),
                ],
              ),
            );
        return AlertDialog(
          title: Text(l10n.settingsPrivacyTitle),
          scrollable: true,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.settingsPrivacyIntro,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Text(l10n.settingsPrivacyPoint1),
              const SizedBox(height: 8),
              Text(l10n.settingsPrivacyPoint2),
              const SizedBox(height: 8),
              Text(l10n.settingsPrivacyPoint3),
              const SizedBox(height: 8),
              Text(l10n.settingsPrivacyPoint4),
              const SizedBox(height: 16),
              Text(
                l10n.settingsPrivacyPermissionsTitle,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              bullet(l10n.settingsPrivacyPermCamera),
              bullet(l10n.settingsPrivacyPermPhotos),
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                bullet(l10n.settingsPrivacyPermHealthConnect),
              const SizedBox(height: 8),
              Text(
                l10n.settingsPrivacyExportNote,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.settingsPrivacyOutro,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.settingsGotIt),
            ),
          ],
        );
      },
    );
  }
}

/// 「清除所有数据」第一次确认的选择
enum _ClearDataChoice { cancel, confirm, confirmAndResetSettings, exportFirst }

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

/// 导出格式选项：一张卡片 + 两个动作（分享 / 保存到本机）
class _ExportFormatOption extends StatelessWidget {
  final ExportFormat format;
  final VoidCallback onShare;
  final VoidCallback onSaveToDevice;

  const _ExportFormatOption({
    required this.format,
    required this.onShare,
    required this.onSaveToDevice,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  format == ExportFormat.zip
                      ? Icons.folder_zip_outlined
                      : Icons.table_chart_outlined,
                  color: colorScheme.primary,
                  size: 32,
                ),
                const SizedBox(width: 14),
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
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: onShare,
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: Text(context.l10n.settingsExportShare),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onSaveToDevice,
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: Text(
                      context.l10n.settingsExportSaveToDevice,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ),
              ],
            ),
          ],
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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.value = 0;
      }
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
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
          child: IgnorePointer(
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: child,
              ),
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
