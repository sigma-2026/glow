import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/database_service.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/utils/weight_unit.dart';
import 'package:glow_app/features/fasting/models/fasting_config.dart';
import 'package:glow_app/features/garden/models/garden_state.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm, Database;

/// 用户偏好设置服务
/// 持久化存储用户配置
class PreferencesService {
  PreferencesService._();
  
  static final PreferencesService instance = PreferencesService._();
  
  // 内存缓存
  final Map<String, String> _cache = {};
  bool _initialized = false;
  Future<void>? _initFuture;
  
  // 配置键
  static const String keyThemeMode = 'theme_mode';
  static const String keyAppLocale = 'app_locale';
  static const String keyWeightGoal = 'weight_goal';
  static const String keyWeightGoalDeadline = 'weight_goal_deadline';
  static const String keyUsername = 'username';
  static const String keySleepTargetHour = 'sleep_target_hour';
  static const String keyWaterTargetLiters = 'water_target_liters';

  /// 是否开启从系统健康平台读取体重
  static const String keyHealthSyncEnabled = 'health_sync_enabled';

  /// 上次成功同步的时间（ISO8601），用于设置页展示
  static const String keyHealthSyncLastAt = 'health_sync_last_at';

  /// 用户明确删除过的同步记录日期（yyyy-MM-dd，逗号分隔）。
  ///
  /// 为什么需要：删掉一条同步进来的记录后，下一次同步会把同一天
  /// 的样本又导回来 —— 用户看到刚删的记录自己长回来，会认为删除坏了。
  /// 这里记住「用户不要这一天」，同步时跳过。
  static const String keyHealthSyncIgnoredDates = 'health_sync_ignored_dates';

  /// 上限：只保留最近这么多条，避免无限增长
  static const int maxIgnoredDates = 200;

  /// 窗台香草园状态（当前在养的植物 + 标本册），存 JSON 字符串。
  ///
  /// 不建表的理由：整个花园只有一个对象、几百字节，
  /// 为它升一次 DB 版本不值得。解析失败在 GardenState.decode 里
  /// 一律回落到空状态——花园丢了可以，App 起不来不行。
  static const String keyGardenState = 'garden_state';

  /// 用户最近一次成功发起「完整备份」（ZIP 导出）的时间（ISO8601）。
  ///
  /// 系统自动备份是关的（隐私第一），换机和丢机只能靠用户自己导出的
  /// ZIP。这个键用来判断「还要不要在首页提醒一次备份」：有值就不再提醒。
  static const String keyLastBackupAt = 'last_backup_at';

  /// 用户是否明确处理过备份提醒（「知道了」/「暂不提醒」）。
  /// 处理过就永久不再提醒 —— 这正好是用户说的「别再提」。
  static const String keyBackupNudgeDismissed = 'backup_nudge_dismissed';

  /// 启动应用时直接进入极速拍照页（可选设置，默认关闭）
  static const String keyLaunchToCamera = 'launch_to_camera';

  /// 轻断食开关、窗口时间与近 60 天完成记录（JSON 字符串）
  static const String keyFastingState = 'fasting_state';

  /// 是否已向用户说明「相机只用于拍餐食/运动照片」（只弹一次）。
  /// 系统授权弹窗出现前先解释用途，用户拒绝后更容易再给一次机会。
  static const String keyCameraRationaleShown = 'camera_rationale_shown';

  /// 体重展示/输入单位（'kg' | 'lb'）
  static const String keyWeightUnit = 'weight_unit';
  
  // 默认用户名（仅保留常量供历史调用点引用；实际取当前语言的值，
  // 见 getUsername / AppLocales.current.defaultUsername）
  static const String defaultUsername = '健康达人';
  
  // 默认习惯目标
  static const double defaultSleepTargetHour = 0.0; // 默认 0 点（午夜）
  static const double defaultWaterTargetLiters = 1.0; // 默认 1L
  
  /// 初始化服务（并发安全、幂等）
  Future<void> init() async {
    if (_initialized) return;
    _initFuture ??= _doInit();
    try {
      await _initFuture;
    } finally {
      if (!_initialized) _initFuture = null;
    }
  }

  Future<void> _doInit() async {
    if (!kIsWeb) {
      await _loadFromDatabase();
    }
    _initialized = true;
  }

  Future<void> _ensureTableExists(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_preferences (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  /// 从数据库加载设置
  Future<void> _loadFromDatabase() async {
    try {
      final db = await DatabaseService.instance.database;
      await _ensureTableExists(db);

      // 加载所有设置
      final rows = await db.query('user_preferences');
      for (final row in rows) {
        _cache[row['key'] as String] = row['value'] as String;
      }
    } catch (e) {
      // 忽略错误，使用默认值
    }
  }
  
  /// 从数据库重新加载设置（丢弃内存缓存）。
  ///
  /// 用于「导入备份」这类**直接写库**的场景：它们绕过了 _save，
  /// 内存里还是旧值，界面会一直显示导入前的用户名/目标/主题，
  /// 直到杀进程重启。导入完成后调用一次即可。
  Future<void> reloadFromDatabase() async {
    if (kIsWeb) return;
    _cache.clear();
    await _loadFromDatabase();
  }

  /// 保存设置（有可用数据库时仅在落库成功后更新缓存；Web 或无 DB 的单测环境写入内存缓存）
  Future<void> _save(String key, String value) async {
    if (kIsWeb) {
      _cache[key] = value;
      return;
    }
    final Database db;
    try {
      db = await DatabaseService.instance.database;
    } catch (_) {
      // 无数据库引擎环境（如未初始化 sqflite 的纯单测）退回内存缓存
      _cache[key] = value;
      return;
    }
    try {
      await _ensureTableExists(db);
      await db.insert(
        'user_preferences',
        {
          'key': key,
          'value': value,
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      _cache[key] = value;
    } catch (e) {
      // 忽略保存错误，避免内存与磁盘不一致
    }
  }

  Future<void> _deleteKeys(List<String> keys) async {
    if (keys.isEmpty) return;
    if (kIsWeb) {
      for (final k in keys) {
        _cache.remove(k);
      }
      return;
    }
    final Database db;
    try {
      db = await DatabaseService.instance.database;
    } catch (_) {
      for (final k in keys) {
        _cache.remove(k);
      }
      return;
    }
    try {
      await _ensureTableExists(db);
      final placeholders = List.filled(keys.length, '?').join(', ');
      await db.delete(
        'user_preferences',
        where: 'key IN ($placeholders)',
        whereArgs: keys,
      );
      for (final k in keys) {
        _cache.remove(k);
      }
    } catch (e) {
      // 忽略删除错误
    }
  }
  
  /// 获取设置
  String? _get(String key) {
    return _cache[key];
  }
  
  // ================== 主题设置 ==================
  
  /// 获取主题模式
  ThemeMode getThemeMode() {
    final value = _get(keyThemeMode);
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
  
  /// 设置主题模式
  Future<void> setThemeMode(ThemeMode mode) async {
    String value;
    switch (mode) {
      case ThemeMode.light:
        value = 'light';
        break;
      case ThemeMode.dark:
        value = 'dark';
        break;
      case ThemeMode.system:
        value = 'system';
        break;
    }
    await _save(keyThemeMode, value);
  }
  
  // ================== 语言设置 ==================

  /// 获取用户手动选择的应用语言。
  ///
  /// 返回 null 表示「跟随系统」。注意这里不能拿 `defaultUsername`
  /// 那种「缺省就返回默认值」的做法 —— 语言的三态是
  /// 「系统 / 某个具体语言」，null 本身就是有意义的取值。
  Locale? getAppLocale() => parseAppLocaleCodeForTest(_get(keyAppLocale));

  /// 把持久化的语言代码解析成 Locale。
  /// 独立成方法便于测试「脚本码 vs 地区码」的歧义（zh_Hant）。
  @visibleForTesting
  Locale? parseAppLocaleCodeForTest(String? value) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split('_');
    if (parts.length == 1) return Locale(parts.first);
    // 第二段可能是脚本码（Hant / Hans）也可能是地区码（TW / BR）。
    // 脚本码固定 4 个字母且首字母大写（BCP-47），地区码是 2 字母或 3 位数字。
    // 之前把 Hant 当成国家码会导致繁中被解析成 Locale('zh','Hant')，
    // 落回简体 —— 用户选了繁体却显示简体。
    bool isScript(String part) =>
        part.length == 4 && RegExp(r'^[A-Z][a-z]{3}$').hasMatch(part);
    if (parts.length == 2 && isScript(parts[1])) {
      return Locale.fromSubtags(
        languageCode: parts[0],
        scriptCode: parts[1],
      );
    }
    if (parts.length == 2) return Locale(parts[0], parts[1]);
    return Locale.fromSubtags(
      languageCode: parts[0],
      scriptCode: parts[1],
      countryCode: parts[2],
    );
  }

  /// 设置应用语言；传 null 表示跟随系统
  Future<void> setAppLocale(Locale? locale) async {
    if (locale == null) {
      await _deleteKeys([keyAppLocale]);
      return;
    }
    final code = locale.scriptCode == null
        ? (locale.countryCode == null
            ? locale.languageCode
            : '${locale.languageCode}_${locale.countryCode}')
        : '${locale.languageCode}_${locale.scriptCode}';
    await _save(keyAppLocale, code);
  }

  // ================== 用户名设置 ==================
  
  /// 获取用户名。
  ///
  /// 未设置过时返回「当前语言的默认名」（健康的你 / Healthy Friend…），
  /// 而不是把中文名写进存储 —— 否则英文用户一打开就带着一个中文昵称。
  /// 用户显式保存过的名字始终优先。
  String getUsername() {
    return _get(keyUsername) ?? AppLocales.current.defaultUsername;
  }

  /// 用户是否显式设置过自己的名字（而不是在用按语言取的默认名）
  bool hasCustomUsername() => _get(keyUsername) != null;

  /// 设置用户名
  Future<void> setUsername(String username) async {
    final trimmed = username.trim();
    if (trimmed.isEmpty) {
      // 清空 = 恢复「当前语言的默认名」：直接删 key，
      // 让 getUsername 重新按语言取默认值。
      await _deleteKeys([keyUsername]);
    } else {
      await _save(keyUsername, trimmed);
    }
  }
  
  // ================== 体重目标设置 ==================
  
  /// 获取体重目标
  WeightGoal? getWeightGoal() {
    final goalStr = _get(keyWeightGoal);
    final deadlineStr = _get(keyWeightGoalDeadline);
    
    if (goalStr == null) return null;
    
    final goal = double.tryParse(goalStr);
    if (goal == null) return null;
    
    DateTime? deadline;
    if (deadlineStr != null) {
      deadline = DateTime.tryParse(deadlineStr);
    }
    
    return WeightGoal(target: goal, deadline: deadline);
  }
  
  /// 设置体重目标
  Future<void> setWeightGoal(double? target, DateTime? deadline) async {
    if (target == null) {
      await _deleteKeys([keyWeightGoal, keyWeightGoalDeadline]);
      return;
    }

    await _save(keyWeightGoal, target.toString());
    if (deadline != null) {
      await _save(keyWeightGoalDeadline, deadline.toIso8601String());
    } else {
      // 未设置日期时清除旧的截止日期，避免残留
      await _deleteKeys([keyWeightGoalDeadline]);
    }
  }
  
  // ================== 习惯目标设置 ==================
  
  /// 获取睡眠目标时间（24小时制，支持半小时，如 22.5 表示 22:30）
  /// 默认 0 表示午夜
  double getSleepTargetHour() {
    final value = _get(keySleepTargetHour);
    if (value == null) return defaultSleepTargetHour;
    return double.tryParse(value) ?? defaultSleepTargetHour;
  }
  
  /// 设置睡眠目标时间（24小时制，支持半小时）
  Future<void> setSleepTargetHour(double hour) async {
    await _save(keySleepTargetHour, hour.toString());
  }
  
  /// 获取饮水目标（升）
  double getWaterTargetLiters() {
    final value = _get(keyWaterTargetLiters);
    if (value == null) return defaultWaterTargetLiters;
    return double.tryParse(value) ?? defaultWaterTargetLiters;
  }
  
  /// 设置饮水目标（升）
  Future<void> setWaterTargetLiters(double liters) async {
    await _save(keyWaterTargetLiters, liters.toString());
  }
  
  /// 获取习惯设置
  HabitSettings getHabitSettings() {
    return HabitSettings(
      sleepTargetHour: getSleepTargetHour(),
      waterTargetLiters: getWaterTargetLiters(),
    );
  }

  // ================== 健康平台同步 ==================

  /// 是否开启健康平台同步。默认关闭 —— 这是需要用户主动同意的能力，
  /// 不能装完就偷偷去读系统里的体重数据。
  bool getHealthSyncEnabled() {
    return _get(keyHealthSyncEnabled) == 'true';
  }

  Future<void> setHealthSyncEnabled(bool enabled) async {
    await _save(keyHealthSyncEnabled, enabled ? 'true' : 'false');
  }

  /// 上次成功导入数据的时间；从未成功同步过返回 null
  DateTime? getHealthSyncLastAt() {
    final value = _get(keyHealthSyncLastAt);
    if (value == null) return null;
    return DateTime.tryParse(value);
  }

  Future<void> setHealthSyncLastAt(DateTime at) async {
    await _save(keyHealthSyncLastAt, at.toIso8601String());
  }

  /// 用户删掉过同步记录的那些日期
  Set<String> getHealthSyncIgnoredDates() {
    final raw = _get(keyHealthSyncIgnoredDates);
    if (raw == null || raw.isEmpty) return <String>{};
    return raw.split(',').where((s) => s.isNotEmpty).toSet();
  }

  /// 记住「这一天用户不要」，下次同步跳过
  Future<void> addHealthSyncIgnoredDate(String date) async {
    final dates = getHealthSyncIgnoredDates()..add(date);
    // 只留最近的一批：Set 的迭代顺序是插入顺序，直接丢掉最早的
    final list = dates.toList();
    final capped = list.length > maxIgnoredDates
        ? list.sublist(list.length - maxIgnoredDates)
        : list;
    await _save(keyHealthSyncIgnoredDates, capped.join(','));
  }

  /// 清空「用户删过哪些同步日期」的记录与上次同步时间。
  Future<void> clearHealthSyncIgnoredDates() async {
    await _save(keyHealthSyncIgnoredDates, '');
    await _deleteKeys([keyHealthSyncLastAt]);
  }

  // ================== 窗台香草园 ==================

  /// 读取花园状态。未初始化或解析失败时返回空花园。
  GardenState getGardenState() {
    return GardenState.decode(_get(keyGardenState));
  }

  /// 写入花园状态
  /// 最近一次完整备份的时间；从未备份过返回 null。
  DateTime? getLastBackupAt() {
    final raw = _get(keyLastBackupAt);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// 记录一次成功发起的完整备份。
  Future<void> markBackedUp({DateTime? at}) async {
    final when = at ?? DateTime.now();
    await _save(keyLastBackupAt, when.toIso8601String());
  }

  /// 备份提醒是否已被用户处理过（永久生效）。
  bool isBackupNudgeDismissed() => _get(keyBackupNudgeDismissed) == '1';

  /// 用户点了「知道了」：以后不再提醒备份。
  ///
  /// 同时写上 last_backup_at 不是一个好主意 —— 那会让「上次备份」
  /// 显示成一个用户从没做过的时间。两个键各管各的：
  /// 提醒只看 dismissed，展示只看 last_backup_at。
  Future<void> dismissBackupNudge() async {
    await _save(keyBackupNudgeDismissed, '1');
  }

  /// 写一条原始键值。
  ///
  /// 给「桌面小组件快照」这类内部数据用：它不属于用户设置，
  /// 不该为它在 PreferencesService 上开一个语义化的 setter，
  /// 但必须和设置落在同一张表里 —— 原生小组件只读这一张表。
  Future<void> setRaw(String key, String value) => _save(key, value);

  /// 读一条原始键值（未写入时返回 null）。
  String? getRaw(String key) => _cache[key];

  Future<void> setGardenState(GardenState state) async {
    await _save(keyGardenState, state.encode());
  }

  /// 清空花园（只在「清除所有数据」时调用）。
  ///
  /// 记录都没了，植物不该还挂在窗台上 —— 那会让用户觉得数据没清干净。
  Future<void> resetGarden() async {
    await _save(keyGardenState, GardenState.empty.encode());
  }

  /// 启动时是否直接进入内置拍照页（默认关闭）
  bool getLaunchToCamera() => _get(keyLaunchToCamera) == 'true';

  /// 设置「启动即进拍照」开关
  Future<void> setLaunchToCamera(bool enabled) async {
    await _save(keyLaunchToCamera, enabled ? 'true' : 'false');
  }

  /// 是否已经弹过相机用途说明
  bool isCameraRationaleShown() => _get(keyCameraRationaleShown) == '1';

  /// 标记相机用途说明已展示
  Future<void> markCameraRationaleShown() =>
      _save(keyCameraRationaleShown, '1');

  // ================== 轻断食 ==================

  /// 读取轻断食配置（默认关闭，20:00 → 次日 12:00）
  FastingConfig getFastingConfig() {
    return FastingConfig.decode(_get(keyFastingState));
  }

  /// 写入轻断食配置
  Future<void> setFastingConfig(FastingConfig config) async {
    await _save(keyFastingState, config.encode());
  }

  /// 清空轻断食记录与开关（「清除所有数据」时调用）
  Future<void> resetFasting() async {
    await _save(keyFastingState, FastingConfig.defaults.encode());
  }

  // ================== 体重单位 ==================

  /// 读取体重单位（默认 kg）
  WeightUnit getWeightUnit() => WeightUnit.fromStorage(_get(keyWeightUnit));

  /// 设置体重单位
  Future<void> setWeightUnit(WeightUnit unit) =>
      _save(keyWeightUnit, unit.storageKey);

  /// 把用户的个性化设置恢复为默认值（「清除所有数据」时用户可勾选）。
  ///
  /// 记录和照片由调用方清；这里只动设置类键。健康同步开关不在此列：
  /// 调用方在清数据时已经把它关掉，这里顺带清掉它的附属状态。
  Future<void> resetSettingsToDefaults() async {
    await _deleteKeys(const [
      keyThemeMode,
      keyAppLocale,
      keyUsername,
      keyWeightGoal,
      keyWeightGoalDeadline,
      keySleepTargetHour,
      keyWaterTargetLiters,
      keyHealthSyncEnabled,
      keyHealthSyncLastAt,
      keyHealthSyncIgnoredDates,
      keyGardenState,
      keyLaunchToCamera,
      keyFastingState,
      keyWeightUnit,
      keyLastBackupAt,
      keyBackupNudgeDismissed,
      keyCameraRationaleShown,
    ]);
  }
}

/// 体重目标
class WeightGoal {
  final double target;
  final DateTime? deadline;
  
  WeightGoal({required this.target, this.deadline});
  
  /// 计算距离目标还有多少天。
  ///
  /// 按**日历日**相减，而不是 `difference().inDays`：
  /// 后者是按 24 小时截断的，截止日 2027-01-31、今天 2026-11-29
  /// 时得到「62 天 6 小时」，`inDays` 截成 62 —— 首页就会少报一天
  ///（docs/audit-2026-11-29 L-1）。改为只比较年月日。
  int? get daysRemaining {
    if (deadline == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(deadline!.year, deadline!.month, deadline!.day);
    return target.difference(today).inDays;
  }
  
  /// 目标是否已过期（按日历日判定，截止日当天仍未过期）
  bool get isExpired {
    final rem = daysRemaining;
    return rem != null && rem < 0;
  }
}

/// 习惯设置
class HabitSettings {
  final double sleepTargetHour; // 睡眠目标时间（24小时制，支持半小时）
  final double waterTargetLiters; // 饮水目标（升）
  
  const HabitSettings({
    required this.sleepTargetHour,
    required this.waterTargetLiters,
  });
  
  /// 格式化睡眠目标显示（如 22:30前睡觉）
  String get sleepTargetDisplay {
    final hour = sleepTargetHour.floor();
    final hasHalfHour = (sleepTargetHour - hour) >= 0.5;
    final minute = hasHalfHour ? '30' : '00';
    final time = '${hour.toString().padLeft(2, '0')}:$minute';
    if (hour == 0 && !hasHalfHour) {
      return AppLocales.current.settingsBeforeMidnight;
    }
    return AppLocales.current.settingsBeforeTime(ltrNumber(time));
  }

  /// 简化的睡眠目标显示
  String get sleepTargetShortDisplay {
    final hour = sleepTargetHour.floor();
    final hasHalfHour = (sleepTargetHour - hour) >= 0.5;
    final time = hasHalfHour
        ? '${hour.toString().padLeft(2, '0')}:30'
        : '${hour.toString().padLeft(2, '0')}:00';
    return AppLocales.current.settingsBeforeTime(ltrNumber(time));
  }

  /// 格式化饮水目标显示
  String get waterTargetDisplay {
    return AppLocales.current.waterLiters(AppNumberFormat.compact(waterTargetLiters));
  }
}
