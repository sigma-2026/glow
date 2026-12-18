import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/providers/habit_targets_provider.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/providers/daily_summary_provider.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/features/fasting/providers/fasting_provider.dart';
import 'package:glow_app/features/share/presentation/widgets/share_card.dart';
import 'package:glow_app/core/services/share_image_service.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/features/quick_record/presentation/glow_record_sheet.dart';
import 'package:intl/intl.dart';

/// 分享页面 - 生成精美的打卡图片并分享
class SharePage extends ConsumerStatefulWidget {
  const SharePage({super.key});

  @override
  ConsumerState<SharePage> createState() => _SharePageState();
}

class _SharePageState extends ConsumerState<SharePage> {
  final GlobalKey _cardKey = GlobalKey();
  get _repository => ref.read(dailySummaryRepositoryProvider);
  
  List<DailySummary> _summaries = [];
  bool _isLoading = true;
  bool _isSharing = false;
  
  // 日期范围选择
  DateTimeRange? _selectedRange;
  int _selectedPreset = 0; // 0=今天, 1=最近7天, 2=最近30天, 3=自定义
  bool _hideWeight = false;
  bool _hideNotes = true;

  @override
  void initState() {
    super.initState();
    _loadTodayData();
  }

  Set<String> _fastingDates() {
    final config = ref.read(fastingNotifierProvider);
    if (!config.enabled) return const {};
    return {for (final e in config.history) e.date};
  }

  Future<void> _loadTodayData() async {
    setState(() => _isLoading = true);
    try {
      final today = await _repository.getTodaySummary();
      final fastingDates = _fastingDates();
      if (mounted) {
        setState(() {
          final hasRecord =
              today.hasAnyRecord || fastingDates.contains(today.date);
          _summaries = hasRecord ? [today] : <DailySummary>[];
          _selectedPreset = 0;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Loading share data failed: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<DailySummary> _mergeWithFasting(
    List<DailySummary> raw,
    Set<String> fastingDates, {
    required String startDateStr,
    required String endDateStr,
  }) {
    final byDate = <String, DailySummary>{
      for (final s in raw)
        if (s.hasAnyRecord || fastingDates.contains(s.date)) s.date: s,
    };
    for (final d in fastingDates) {
      if (d.compareTo(startDateStr) >= 0 &&
          d.compareTo(endDateStr) <= 0 &&
          !byDate.containsKey(d)) {
        byDate[d] = DailySummary(date: d);
      }
    }
    final list = byDate.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<void> _loadRangeData(int days) async {
    setState(() => _isLoading = true);
    try {
      final summaries = await _repository.getRecentSummaries(days);
      final fastingDates = _fastingDates();
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day - (days - 1));
      if (mounted) {
        setState(() {
          _summaries = _mergeWithFasting(
            summaries,
            fastingDates,
            startDateStr: AppDateUtils.dateToString(start),
            endDateStr: AppDateUtils.dateToString(now),
          );
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Loading share data failed: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadCustomRange(DateTimeRange range) async {
    setState(() {
      _isLoading = true;
      _selectedRange = range;
    });
    try {
      final summaries = await _repository.getSummariesInRange(range.start, range.end);
      final fastingDates = _fastingDates();
      if (mounted) {
        setState(() {
          _summaries = _mergeWithFasting(
            summaries,
            fastingDates,
            startDateStr: AppDateUtils.dateToString(range.start),
            endDateStr: AppDateUtils.dateToString(range.end),
          );
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Loading share data failed: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _shareImage() async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.shareWebUnsupported)),
      );
      return;
    }
    if (_isSharing) return;

    setState(() => _isSharing = true);

    // 文案在 await 前取好：await 后 context 可能失效
    final messenger = ScaffoldMessenger.of(context);
    final shareText = context.l10n.shareText;
    final failedText = context.l10n.shareFailed;

    try {
      // 等待下一帧渲染完成，确保隐私开关切换或布局完成后再截图
      await WidgetsBinding.instance.endOfFrame;
      final success = await ShareImageService.instance.captureAndShare(
        _cardKey,
        text: shareText,
      );
      if (!success && mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(failedText)),
        );
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(failedText)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _selectPreset(int preset) async {
    // 已选中的 chip 再点一次通常应该重开——「自定义」尤其如此：
    // 用户取消过一次日期选择后，仍然想再点它选范围。
    // 原来这里直接 return，取消一次后 Custom 就再也打不开了。
    if (_selectedPreset == preset && preset != 3) return;

    // 自定义：先弹选择器，只有用户真的选了范围才切到「自定义」。
    // 取消时保持原来的选中态，避免 chip 显示 Custom、
    // 预览却还是上一个范围的自相矛盾。
    if (preset == 3) {
      final previous = _selectedPreset;
      setState(() => _selectedPreset = 3);
      final picked = await _showDateRangePicker();
      if (!picked) {
        if (mounted) setState(() => _selectedPreset = previous);
      }
      return;
    }

    setState(() => _selectedPreset = preset);

    switch (preset) {
      case 0:
        await _loadTodayData();
        break;
      case 1:
        await _loadRangeData(7);
        break;
      case 2:
        await _loadRangeData(30);
        break;
    }
  }

  /// 返回 true 表示用户真的选了范围（而不是取消/直接关掉）。
  Future<bool> _showDateRangePicker() async {
    final now = DateTime.now();
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _selectedRange ?? DateTimeRange(
        start: now.subtract(const Duration(days: 7)),
        end: now,
      ),
    );
    
    if (result == null) return false;
    await _loadCustomRange(result);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(habitTargetsProvider);
    ref.watch(fastingNotifierProvider);
    final colorScheme = Theme.of(context).colorScheme;
    final canShare = !_isLoading && _summaries.isNotEmpty;
    
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(context.l10n.shareTitle),
        centerTitle: true,
      ),
      // 返回移到拇指区（产品准则）
      // 返回与分享同一条底栏：两个操作都在拇指区，
      // 也避免底部堆两条栏挤掉预览区。
      bottomNavigationBar: GlowThumbBar(
        primaryAction: GlowPrimaryAction(
          icon: Icons.share_rounded,
          label: _isSharing
              ? context.l10n.shareGenerating
              : context.l10n.shareAction,
          enabled: canShare && !_isSharing,
          onTap: canShare && !_isSharing ? _shareImage : null,
        ),
      ),
      body: Column(
        children: [
          // 日期范围选择器
          _buildDateSelector(colorScheme),
          if (canShare) _buildPrivacyToggles(),
          // 卡片预览区域
          Expanded(
            child: _buildCardPreview(colorScheme),
          ),
          // 底部分享按钮：分享入口已在 GlowThumbBar 的拇指区，
          // 这里不再重复一条按钮把预览区挤矮。
          const SizedBox.shrink(),
        ],
      ),
    );
  }

  Widget _buildPrivacyToggles() {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _PrivacyChip(
              icon: Icons.monitor_weight_outlined,
              label: l10n.shareHideWeight,
              selected: _hideWeight,
              onTap: () => setState(() => _hideWeight = !_hideWeight),
            ),
            _PrivacyChip(
              icon: Icons.notes_rounded,
              label: l10n.shareHideNotes,
              selected: _hideNotes,
              onTap: () => setState(() => _hideNotes = !_hideNotes),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateSelector(ColorScheme colorScheme) {
    final presets = [
      context.l10n.sharePresetToday,
      context.l10n.sharePreset7,
      context.l10n.sharePreset30,
      context.l10n.sharePresetCustom,
    ];
    
    // 四个预设等分一行，不再横向滚动：
    // 横向滚动会把最后一项「自定义」裁成半个词（英文下就是 Cu…），
    // 用户会以为按钮坏了。等分 + 自适应字号保证四项始终完整可见。
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: List.generate(presets.length, (index) {
          final isSelected = _selectedPreset == index;
          String label = presets[index];

          // 自定义日期显示范围
          if (index == 3 && _selectedRange != null && _selectedPreset == 3) {
            final format = DateFormat(
              'MMMd',
              appLocaleToIntlLocale(AppLocales.current),
            )..useNativeDigits = false;
            label = '${format.format(_selectedRange!.start)} - '
                '${format.format(_selectedRange!.end)}';
          }

          return Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                end: index == presets.length - 1 ? 0 : 8,
              ),
              child: ChoiceChip(
                label: SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, softWrap: false),
                  ),
                ),
                selected: isSelected,
                onSelected: (_) => _selectPreset(index),
                selectedColor: colorScheme.primaryContainer,
                labelStyle: TextStyle(
                  color: isSelected
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurface,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCardPreview(ColorScheme colorScheme) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }
    
    if (_summaries.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.event_busy,
              size: 64,
              color: colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.shareEmpty,
              style: TextStyle(
                color: colorScheme.outline,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            // 空态给出口：没有记录时直接告诉用户下一步做什么，
            // 而不是让分享页成为死胡同。
            FilledButton.tonalIcon(
              onPressed: () async {
                await showGlowRecordSheet(
                  context,
                  initialType: GlowRecordType.meal,
                );
                if (!mounted) return;
                // 记完后按当前预设刷新，空态立刻变成可分享的卡片
                switch (_selectedPreset) {
                  case 1:
                    await _loadRangeData(7);
                    break;
                  case 2:
                    await _loadRangeData(30);
                    break;
                  case 3:
                    if (_selectedRange != null) {
                      await _loadCustomRange(_selectedRange!);
                    } else {
                      await _loadTodayData();
                    }
                    break;
                  default:
                    await _loadTodayData();
                }
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.l10n.shareEmptyCta),
            ),
          ],
        ),
      );
    }
    
    final weightUnit = ref.watch(weightUnitProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: RepaintBoundary(
          key: _cardKey,
          child: ShareCard(
            summaries: _summaries,
            hideWeight: _hideWeight,
            hideNotes: _hideNotes,
            weightUnit: weightUnit,
            range: switch (_selectedPreset) {
              0 => ShareCardRange.today,
              1 => ShareCardRange.last7Days,
              2 => ShareCardRange.last30Days,
              _ => ShareCardRange.custom,
            },
          ),
        ),
      ),
    );
  }
}

class _PrivacyChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PrivacyChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.glowColors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GlowPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.coralSoft : c.sunken,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? c.coralText.withValues(alpha: 0.45)
                : c.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? c.coralText : c.inkSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: GlowFonts.body,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? c.coralText : c.inkSecondary,
              ),
            ),
            const SizedBox(width: 4),
            // 选中态除底色外再给一个对勾：色弱/低对比环境下也能分辨开关状态
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked,
              size: 14,
              color: selected ? c.coralText : c.inkTertiary,
            ),
          ],
        ),
      ),
      ),
    );
  }
}
