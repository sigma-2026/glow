import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/data/models/daily_summary.dart';
import 'package:glow_app/data/repositories/daily_summary_repository.dart';
import 'package:glow_app/features/share/presentation/widgets/share_card.dart';
import 'package:glow_app/core/services/share_image_service.dart';
import 'package:intl/intl.dart';

/// 分享页面 - 生成精美的打卡图片并分享
class SharePage extends ConsumerStatefulWidget {
  const SharePage({super.key});

  @override
  ConsumerState<SharePage> createState() => _SharePageState();
}

class _SharePageState extends ConsumerState<SharePage> {
  final GlobalKey _cardKey = GlobalKey();
  final _repository = DailySummaryRepository();
  
  List<DailySummary> _summaries = [];
  bool _isLoading = true;
  bool _isSharing = false;
  
  // 日期范围选择
  DateTimeRange? _selectedRange;
  int _selectedPreset = 0; // 0=今天, 1=最近7天, 2=最近30天, 3=自定义

  @override
  void initState() {
    super.initState();
    _loadTodayData();
  }

  Future<void> _loadTodayData() async {
    setState(() => _isLoading = true);
    try {
      final today = await _repository.getTodaySummary();
      if (mounted) {
        setState(() {
          // 与「最近 7 天 / 30 天」路径保持一致：当天没有任何记录时
          // getTodaySummary() 返回的是**空汇总对象**而不是 null，
          // 直接用会生成一张四项全空的卡片，还能分享出去。
          // 过滤后 _summaries 为空，页面会走已有的「暂无打卡记录」空态。
          final hasRecord = today.hasAnyRecord;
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

  Future<void> _loadRangeData(int days) async {
    setState(() => _isLoading = true);
    try {
      final summaries = await _repository.getRecentSummaries(days);
      if (mounted) {
        setState(() {
          _summaries = summaries.where((s) => s.hasAnyRecord).toList();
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
      if (mounted) {
        setState(() {
          _summaries = summaries.where((s) => s.hasAnyRecord).toList();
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
    
    setState(() => _isSharing = true);

    // 文案在 await 前取好：await 后 context 可能失效
    final shareText = context.l10n.shareText;
    final failedText = context.l10n.shareFailed;

    // 等待一帧确保渲染完成
    await Future.delayed(const Duration(milliseconds: 100));

    final success = await ShareImageService.instance.captureAndShare(
      _cardKey,
      text: shareText,
    );
    
    if (!mounted) return;
    setState(() => _isSharing = false);

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failedText)),
      );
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
      // 不指定 locale：跟随 MaterialApp 当前语言
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: const Color(0xFF6750A4),
            ),
          ),
          child: child!,
        );
      },
    );
    
    if (result == null) return false;
    await _loadCustomRange(result);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    
    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(context.l10n.shareTitle),
        centerTitle: true,
        actions: [
          if (!_isLoading && _summaries.isNotEmpty)
            IconButton(
              onPressed: _isSharing ? null : _shareImage,
              icon: _isSharing 
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.share),
              tooltip: context.l10n.shareAction,
            ),
        ],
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
          onTap: _isSharing ? null : _shareImage,
        ),
      ),
      body: Column(
        children: [
          // 日期范围选择器
          _buildDateSelector(colorScheme),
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
            final format = DateFormat('MMMd', AppLocales.current.localeName);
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
          ],
        ),
      );
    }
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: RepaintBoundary(
          key: _cardKey,
          child: ShareCard(summaries: _summaries),
        ),
      ),
    );
  }
}
