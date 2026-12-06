import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/features/sleep/providers/sleep_provider.dart';

/// 睡眠打卡页面
class SleepPage extends ConsumerStatefulWidget {
  const SleepPage({super.key});

  @override
  ConsumerState<SleepPage> createState() => _SleepPageState();
}

class _SleepPageState extends ConsumerState<SleepPage> {
  double _sleepTargetHour = PreferencesService.defaultSleepTargetHour;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    await PreferencesService.instance.init();
    if (mounted) {
      setState(() {
        _sleepTargetHour = PreferencesService.instance.getSleepTargetHour();
      });
    }
  }

  /// 格式化睡眠目标时间（如 "23:30"；24 小时制，各语言通用）
  String _formatTargetTime() {
    final hour = _sleepTargetHour.floor();
    final minute = ((_sleepTargetHour - hour) >= 0.5) ? 30 : 0;
    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }

  /// 00:xx 的目标时间点明「次日凌晨」
  String _formatTargetTimeWithContext() {
    final time = _formatTargetTime();
    if (_sleepTargetHour.floor() != 0) return time;
    return '$time (${context.l10n.settingsAfterMidnight})';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final todaySleep = ref.watch(sleepNotifierProvider);
    final isChecked = todaySleep.value?.isEarlySleep ?? false;
    final targetTime = _formatTargetTimeWithContext();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(context.l10n.sleepCheckInTitle),
      ),
      // 返回移到拇指区（产品准则：操作都在单手够得到的位置）
      bottomNavigationBar: const GlowThumbBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // 日期显示
            Text(
              AppDateUtils.formatFullDate(DateTime.now()),
              style: theme.textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ).animate().fadeIn(duration: 300.ms),
            const SizedBox(height: 32),

            // 主要打卡区域
            Card(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    // 图标
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.purple.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isChecked
                            ? Icons.check_circle_rounded
                            : Icons.bedtime_rounded,
                        size: 64,
                        color: isChecked ? Colors.green : Colors.purple,
                      ),
                    ).animate().scale(duration: 300.ms, delay: 100.ms),
                    const SizedBox(height: 24),

                    // 问题文本
                    Text(
                      context.l10n.sleepQuestion(targetTime),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ).animate().fadeIn(duration: 300.ms, delay: 200.ms),
                    const SizedBox(height: 32),

                    // 选择按钮
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildOptionButton(
                          context,
                          label: context.l10n.commonYes,
                          icon: Icons.check_rounded,
                          isSelected: isChecked,
                          color: Colors.green,
                          onTap: () async {
                            await ref
                                .read(sleepNotifierProvider.notifier)
                                .saveSleep(AppDateUtils.today, true);
                          },
                        ).animate().fadeIn(duration: 300.ms, delay: 300.ms)
                            .slideX(begin: -0.2, end: 0),
                        const SizedBox(width: 24),
                        _buildOptionButton(
                          context,
                          label: context.l10n.commonNo,
                          icon: Icons.close_rounded,
                          isSelected: todaySleep.value != null && !isChecked,
                          color: Colors.red,
                          onTap: () async {
                            await ref
                                .read(sleepNotifierProvider.notifier)
                                .saveSleep(AppDateUtils.today, false);
                          },
                        ).animate().fadeIn(duration: 300.ms, delay: 400.ms)
                            .slideX(begin: 0.2, end: 0),
                      ],
                    ),
                  ],
                ),
              ),
            ).animate().fadeIn(duration: 300.ms),

            const SizedBox(height: 24),

            // 提示信息
            Card(
              color: colorScheme.primaryContainer.withOpacity(0.3),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        context.l10n.sleepTip(targetTime),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ).animate().fadeIn(duration: 300.ms, delay: 500.ms),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.2) : Colors.transparent,
          border: Border.all(
            color: isSelected ? color : theme.colorScheme.outline,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 32,
              color: isSelected ? color : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? color : theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
