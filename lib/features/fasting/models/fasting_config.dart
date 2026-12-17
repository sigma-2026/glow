import 'dart:convert';

/// 轻断食常用方案预设
class FastingPreset {
  final String id;
  final int startMinutes;
  final int endMinutes;

  const FastingPreset({
    required this.id,
    required this.startMinutes,
    required this.endMinutes,
  });

  String get ratioLabel =>
      FastingConfig.computeRatioLabel(startMinutes, endMinutes);
}

const List<FastingPreset> kFastingPresets = [
  // 12:12：20:00 → 次日 08:00
  FastingPreset(id: '12:12', startMinutes: 20 * 60, endMinutes: 8 * 60),
  // 14:10：20:00 → 次日 10:00
  FastingPreset(id: '14:10', startMinutes: 20 * 60, endMinutes: 10 * 60),
  // 16:8（默认）：20:00 → 次日 12:00
  FastingPreset(id: '16:8', startMinutes: 20 * 60, endMinutes: 12 * 60),
  // 18:6：19:00 → 次日 13:00
  FastingPreset(id: '18:6', startMinutes: 19 * 60, endMinutes: 13 * 60),
];

/// 单次轻断食完成记录（用于近 7 天脚印与历史统计）
class FastingLogEntry {
  final String date; // 结束所在本地日历日 yyyy-MM-dd
  final DateTime startAt;
  final DateTime endAt;
  final int targetMinutes;
  final bool reached;

  const FastingLogEntry({
    required this.date,
    required this.startAt,
    required this.endAt,
    required this.targetMinutes,
    required this.reached,
  });

  int get durationMinutes =>
      endAt.difference(startAt).inMinutes.clamp(0, 48 * 60);

  Map<String, dynamic> toJson() => {
        'date': date,
        'startAt': startAt.toIso8601String(),
        'endAt': endAt.toIso8601String(),
        'targetMinutes': targetMinutes,
        'reached': reached,
      };

  static FastingLogEntry? tryFromJson(Map<String, dynamic> json) {
    final date = json['date'] as String?;
    final startRaw = json['startAt'] as String?;
    final endRaw = json['endAt'] as String?;
    if (date == null || startRaw == null || endRaw == null) return null;
    final start = DateTime.tryParse(startRaw);
    final end = DateTime.tryParse(endRaw);
    if (start == null || end == null) return null;
    final target = (json['targetMinutes'] as num?)?.toInt() ?? 16 * 60;
    final reached = json['reached'] == true;
    return FastingLogEntry(
      date: date,
      startAt: start,
      endAt: end,
      targetMinutes: target,
      reached: reached,
    );
  }
}

/// 轻断食配置与近期历史，整体序列化存入 `user_preferences.fasting_state`
class FastingConfig {
  static const int maxHistoryEntries = 60;

  static const FastingConfig defaults = FastingConfig(
    enabled: false,
    startMinutes: 20 * 60,
    endMinutes: 12 * 60,
  );

  final bool enabled;
  final int startMinutes; // 0..1439
  final int endMinutes; // 0..1439
  final DateTime? enabledAt;
  final DateTime? manualFastStartAt;
  final DateTime? manualFastEndedAt;
  final List<FastingLogEntry> history;

  const FastingConfig({
    required this.enabled,
    required this.startMinutes,
    required this.endMinutes,
    this.enabledAt,
    this.manualFastStartAt,
    this.manualFastEndedAt,
    this.history = const [],
  });

  bool get crossesMidnight => endMinutes <= startMinutes;

  int get fastingMinutes => computeFastingMinutes(startMinutes, endMinutes);

  int get eatingMinutes => 1440 - fastingMinutes;

  Duration get fastingDuration => Duration(minutes: fastingMinutes);

  String get ratioLabel => computeRatioLabel(startMinutes, endMinutes);

  String get startTimeText => formatMinutes(startMinutes);

  String get endTimeText => formatMinutes(endMinutes);

  static int computeFastingMinutes(int startMinutes, int endMinutes) {
    if (startMinutes == endMinutes) return 16 * 60;
    return endMinutes < startMinutes
        ? (1440 - startMinutes + endMinutes)
        : (endMinutes - startMinutes);
  }

  static bool isValidSchedule(int startMinutes, int endMinutes) {
    if (startMinutes < 0 ||
        startMinutes >= 1440 ||
        endMinutes < 0 ||
        endMinutes >= 1440) {
      return false;
    }
    if (startMinutes == endMinutes) return false;
    final fast = computeFastingMinutes(startMinutes, endMinutes);
    return fast >= 60 && fast <= 23 * 60;
  }

  static String formatMinutes(int minutes) {
    final normalized = ((minutes % 1440) + 1440) % 1440;
    final h = normalized ~/ 60;
    final m = normalized % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  static String formatHoursValue(int minutes) {
    if (minutes % 60 == 0) {
      return '${minutes ~/ 60}';
    }
    final hours = minutes / 60;
    final fixed = hours.toStringAsFixed(1);
    return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
  }

  static String computeRatioLabel(int startMinutes, int endMinutes) {
    final fast = computeFastingMinutes(startMinutes, endMinutes);
    final eat = 1440 - fast;
    return '${formatHoursValue(fast)}:${formatHoursValue(eat)}';
  }

  FastingConfig copyWith({
    bool? enabled,
    int? startMinutes,
    int? endMinutes,
    DateTime? enabledAt,
    DateTime? manualFastStartAt,
    DateTime? manualFastEndedAt,
    List<FastingLogEntry>? history,
    bool clearEnabledAt = false,
    bool clearManualStart = false,
    bool clearManualEnd = false,
  }) {
    return FastingConfig(
      enabled: enabled ?? this.enabled,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      enabledAt: clearEnabledAt ? null : (enabledAt ?? this.enabledAt),
      manualFastStartAt: clearManualStart
          ? null
          : (manualFastStartAt ?? this.manualFastStartAt),
      manualFastEndedAt: clearManualEnd
          ? null
          : (manualFastEndedAt ?? this.manualFastEndedAt),
      history: history ?? this.history,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        if (enabledAt != null) 'enabledAt': enabledAt!.toIso8601String(),
        if (manualFastStartAt != null)
          'manualFastStartAt': manualFastStartAt!.toIso8601String(),
        if (manualFastEndedAt != null)
          'manualFastEndedAt': manualFastEndedAt!.toIso8601String(),
        'history': [for (final e in history) e.toJson()],
      };

  String encode() => jsonEncode(toJson());

  static FastingConfig decode(String? raw) {
    if (raw == null || raw.isEmpty) return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return defaults;

      final enabled = decoded['enabled'] == true;
      var start = (decoded['startMinutes'] as num?)?.toInt() ?? 20 * 60;
      var end = (decoded['endMinutes'] as num?)?.toInt() ?? 12 * 60;
      if (!isValidSchedule(start, end)) {
        start = defaults.startMinutes;
        end = defaults.endMinutes;
      }

      final enabledAt = decoded['enabledAt'] is String
          ? DateTime.tryParse(decoded['enabledAt'] as String)
          : null;
      final manualStart = decoded['manualFastStartAt'] is String
          ? DateTime.tryParse(decoded['manualFastStartAt'] as String)
          : null;
      final manualEnd = decoded['manualFastEndedAt'] is String
          ? DateTime.tryParse(decoded['manualFastEndedAt'] as String)
          : null;

      final rawHistory = decoded['history'];
      final history = <FastingLogEntry>[];
      if (rawHistory is List) {
        for (final item in rawHistory) {
          if (item is Map<String, dynamic>) {
            final parsed = FastingLogEntry.tryFromJson(item);
            if (parsed != null) history.add(parsed);
          } else if (item is Map) {
            final parsed = FastingLogEntry.tryFromJson(
              Map<String, dynamic>.from(item),
            );
            if (parsed != null) history.add(parsed);
          }
        }
      }

      final trimmed = history.length > maxHistoryEntries
          ? history.sublist(history.length - maxHistoryEntries)
          : history;

      return FastingConfig(
        enabled: enabled,
        startMinutes: start,
        endMinutes: end,
        enabledAt: enabledAt,
        manualFastStartAt: manualStart,
        manualFastEndedAt: manualEnd,
        history: trimmed,
      );
    } catch (_) {
      return defaults;
    }
  }
}
