part of '../pages/settings_page.dart';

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
                  HapticFeedback.lightImpact();
                  _controller.forward().then((_) {
                    if (mounted) _controller.reverse();
                  });
                  widget.onTap?.call();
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

