import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/widgets/glow_thumb_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/features/weight/providers/weight_provider.dart';

/// 体重输入页面
class WeightInputPage extends ConsumerStatefulWidget {
  final DateTime? selectedDate;
  final double? existingWeight;

  const WeightInputPage({
    super.key,
    this.selectedDate,
    this.existingWeight,
  });

  @override
  ConsumerState<WeightInputPage> createState() => _WeightInputPageState();
}

class _WeightInputPageState extends ConsumerState<WeightInputPage> {
  late TextEditingController _weightController;
  late DateTime _selectedDate;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.selectedDate ?? DateTime.now();
    _weightController = TextEditingController(
      text: widget.existingWeight?.toStringAsFixed(1) ?? '',
    );
  }

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isEditing = widget.existingWeight != null;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(isEditing
            ? context.l10n.weightEditTitle
            : context.l10n.weightNewTitle),
      ),
      // 返回移到拇指区（产品准则）
      bottomNavigationBar: const GlowThumbBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 日期显示
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today_rounded),
                  title: Text(
                    AppDateUtils.formatFullDate(_selectedDate),
                    style: theme.textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    AppDateUtils.getWeekdayName(_selectedDate),
                    style: TextStyle(color: colorScheme.primary),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              
              // 体重输入
              Text(
                context.l10n.weightInputLabel,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _weightController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,1}')),
                ],
                decoration: InputDecoration(
                  hintText: '0.0',
                  hintStyle: theme.textTheme.displaySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant.withOpacity(0.5),
                  ),
                  suffixText: 'kg',
                  suffixStyle: theme.textTheme.titleLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 16),
              
              // 快捷输入按钮
              _buildQuickInputButtons(context),
              
              const Spacer(),
              
              // 保存按钮
              FilledButton(
                onPressed: _isLoading ? null : _saveWeight,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          isEditing
                              ? context.l10n.weightSaveEdit
                              : context.l10n.weightSaveNew,
                          style: const TextStyle(fontSize: 16),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickInputButtons(BuildContext context) {
    final theme = Theme.of(context);
    
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildQuickButton('-1.0', () => _adjustWeight(-1.0)),
        _buildQuickButton('-0.5', () => _adjustWeight(-0.5)),
        _buildQuickButton('-0.1', () => _adjustWeight(-0.1)),
        _buildQuickButton('+0.1', () => _adjustWeight(0.1)),
        _buildQuickButton('+0.5', () => _adjustWeight(0.5)),
        _buildQuickButton('+1.0', () => _adjustWeight(1.0)),
      ],
    );
  }

  Widget _buildQuickButton(String label, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      child: Text(label),
    );
  }

  void _adjustWeight(double delta) {
    final currentText = _weightController.text;
    final currentWeight = double.tryParse(currentText) ?? 0.0;
    final newWeight = (currentWeight + delta).clamp(0.0, 500.0);
    _weightController.text = newWeight.toStringAsFixed(1);
  }

  Future<void> _saveWeight() async {
    final weightText = _weightController.text.trim();
    if (weightText.isEmpty) {
      _showError(context.l10n.weightErrorEmpty);
      return;
    }

    final weight = double.tryParse(weightText);
    if (weight == null || weight <= 0) {
      _showError(context.l10n.weightErrorInvalid);
      return;
    }

    if (weight > 500) {
      _showError(context.l10n.weightErrorRange);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final dateStr = AppDateUtils.dateToString(_selectedDate);
      await ref.read(weightNotifierProvider.notifier).saveWeight(dateStr, weight);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.weightSaved),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        _showError(context.l10n.commonSaveFailed('$e'));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}
