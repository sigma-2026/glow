import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/export_service.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/providers/daily_summary_provider.dart';

/// 数据攒够了却没有备份过时，首页的一次性提醒。
///
/// 为什么需要：数据只存在这台手机上，而系统自动备份是关的
/// （见 AndroidManifest 的 android:allowBackup 与 iOS 的备份排除标记）。
/// 换手机、丢手机、误删 App 时，照片和记录都会消失。
///
/// 这一块的边界（和产品「不催促」的原则一致）：
///   - 只提醒一次。用户点「知道了」或「暂不提醒」后永久不再出现，
///     没有第二次、没有推送、没有角标。
///   - 不在启动时弹出。它是一个安静的卡片，排在「本周小结」下面，
///     用户滚到那里才会看到。
///   - 已经有备份记录（PreferencesService.keyLastBackupAt）就不再出现。
///     用户自己从设置里导过一次，说明已经知道这件事了。
///   - 没有足够的数据时不出现：只记了一两天的人看到「备份」只会困惑。
class BackupNudgeCard extends ConsumerStatefulWidget {
  const BackupNudgeCard({super.key});

  /// 至少攒了这么多天有记录的日子才提醒。
  static const int minRecordedDays = 3;

  @override
  ConsumerState<BackupNudgeCard> createState() => _BackupNudgeCardState();
}

class _BackupNudgeCardState extends ConsumerState<BackupNudgeCard> {
  bool _exporting = false;

  /// 用户已经处理过提醒（本会话内），立刻收起，不等设置写库。
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    final prefs = PreferencesService.instance;
    if (_hidden ||
        prefs.isBackupNudgeDismissed() ||
        prefs.getLastBackupAt() != null) {
      return const SizedBox.shrink();
    }

    // 数据量不够时不出场。summaries 的 provider 首页本来就在用，
    // watch 它不会多一次查询。
    final summaries =
        ref.watch(allDailySummariesProvider).valueOrNull ?? const [];
    final today = AppDateUtils.today;
    var recordedDays = 0;
    for (final s in summaries) {
      if (!s.hasAnyRecord) continue;
      // 未来日期（补录时误触）不算
      if (s.date.compareTo(today) > 0) continue;
      recordedDays++;
    }
    if (recordedDays < BackupNudgeCard.minRecordedDays) {
      return const SizedBox.shrink();
    }

    final c = context.glowColors;
    final l10n = context.l10n;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GlowRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 18,
                color: GlowColors.honey,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.homeBackupNudgeTitle,
                  style: TextStyle(
                    fontFamily: GlowFonts.display,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.homeBackupNudgeBody,
            style: TextStyle(
              fontFamily: GlowFonts.body,
              fontSize: 13,
              height: 1.5,
              color: c.inkSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // 主操作：现在就导出。同一套导出流程，不另起一条路径。
              FilledButton.icon(
                onPressed: _exporting ? null : _export,
                icon: _exporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.file_upload_outlined, size: 18),
                label: Text(l10n.settingsExport),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
              ),
              const Spacer(),
              // 次操作：知道了，别再提。和「暂不提醒」同样永久，
              // 不给用户「下次还会再来」的错觉。
              TextButton(
                onPressed: _exporting ? null : _dismiss,
                child: Text(l10n.commonGotIt),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final status =
          await ExportService.instance.exportAndShare(format: ExportFormat.zip);
      // 用户在分享面板里真的选了一个目标才算备份成功；
      // 直接划掉面板时保留卡片，用户可以直接再点一次。
      if (status == ShareResultStatus.success) {
        await _dismiss();
      } else if (mounted) {
        setState(() => _exporting = false);
      }
    } catch (e) {
      // 失败时保留卡片并提示原因，用户可以直接再点一次
      if (mounted) {
        setState(() => _exporting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.settingsExportSaveFailed),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  Future<void> _dismiss() async {
    if (mounted) setState(() => _hidden = true);
    await PreferencesService.instance.dismissBackupNudge();
  }
}
