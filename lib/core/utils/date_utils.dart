import 'package:intl/intl.dart';

import 'package:glow_app/core/l10n/app_locales.dart';

/// 日期工具类
///
/// 两类格式索引（索引 = 用于数据库与比较的稳定键）：
/// - 「索引」格式：ISO (yyyy-MM-dd) —— 与语言无关，写库、排序、比较都用它。
/// - 「展示」格式：跟随当前语言（DateFormat 的本地化 pattern）——
///   中文用「M月d日」，英文用「MMM d」，阿语用阿语月份名。
///
/// 纯 Dart 层（仓库、provider）拿不到 BuildContext，这里的展示格式化
/// 统一读取 [AppLocales.current]，由 MaterialApp.builder 绑定当前语言，
/// 因此切换语言后所有页面下次重建时显示的就是新语言的日期。
class AppDateUtils {
  AppDateUtils._();

  /// 解析用的 formatter（永远是 yyyy-MM-dd，不随语言变化）
  static final DateFormat _dateFormatter = DateFormat('yyyy-MM-dd', 'en_US');

  /// 当前语言的 DateFormat（每次都按当前 locale 取，DateFormat 有缓存）
  static DateFormat _localized(String pattern) =>
      DateFormat(pattern, AppLocales.current.localeName);

  /// 将 DateTime 转换为日期字符串 (yyyy-MM-dd)
  static String dateToString(DateTime date) {
    return _dateFormatter.format(date);
  }

  /// 将日期字符串解析为 DateTime
  static DateTime stringToDate(String dateStr) {
    return _dateFormatter.parse(dateStr);
  }

  /// 获取今天的日期字符串
  static String get today => dateToString(DateTime.now());

  /// 获取昨天的日期字符串
  static String get yesterday => dateToString(
        DateTime.now().subtract(const Duration(days: 1)),
      );

  /// 中等长度日期（如 11月18日 / Nov 18 / ١٨ نوفمبر）
  static String formatDisplayDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDate = DateTime(date.year, date.month, date.day);

    if (targetDate == today) {
      return AppLocales.current.commonToday;
    } else if (targetDate == today.subtract(const Duration(days: 1))) {
      return AppLocales.current.commonYesterday;
    } else if (targetDate == today.add(const Duration(days: 1))) {
      return AppLocales.current.commonTomorrow;
    }

    return _localized('MMMd').format(date);
  }

  /// 完整日期（如 2026年11月18日 / November 18, 2026）
  static String formatFullDate(DateTime date) {
    return _localized('yMMMd').format(date);
  }

  /// 完整日期 + 星期（如 2026年11月18日 星期二 / Tuesday, November 18, 2026）
  static String formatFullDateWithWeekday(DateTime date) {
    return _localized('yMMMdEEEE').format(date);
  }

  /// 格式化时间 (HH:mm)。
  /// 24 小时制在国际范围内歧义最小，健康记录也不需要 AM/PM 语境。
  static String formatTime(DateTime dateTime) {
    return DateFormat('HH:mm', 'en_US').format(dateTime);
  }

  /// 格式化日期时间（写库/日志用，稳定格式）
  static String formatDateTime(DateTime dateTime) {
    return DateFormat('yyyy-MM-dd HH:mm:ss', 'en_US').format(dateTime);
  }

  /// 判断是否是同一天
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// 获取某天的开始时间 (00:00:00)
  static DateTime startOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// 获取某天的结束时间 (23:59:59)
  static DateTime endOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day, 23, 59, 59);
  }

  /// 获取过去 N 天的日期列表
  static List<DateTime> getLastNDays(int n) {
    final now = DateTime.now();
    return List.generate(
      n,
      (index) => DateTime(now.year, now.month, now.day - index),
    );
  }

  /// 获取过去 N 天的日期字符串列表
  static List<String> getLastNDaysString(int n) {
    return getLastNDays(n).map((date) => dateToString(date)).toList();
  }

  /// 星期名称（跟随语言）
  static String getWeekdayName(DateTime date) {
    return _localized('EEEE').format(date);
  }

  /// 星期短名（周一 / Mon / الاثنين）
  static String getWeekdayShortName(DateTime date) {
    return _localized('E').format(date);
  }

  /// 星期第 `weekday` 天（1=周一）的短名
  static String weekdayShortNameByNumber(int weekday) {
    // 2024-01-01 是周一，用它作为锚点
    final anchor = DateTime(2024, 1, 1).add(Duration(days: weekday - 1));
    return _localized('E').format(anchor);
  }

  /// 月份名称（跟随语言）
  static String getMonthName(int month) {
    final anchor = DateTime(2024, month, 1);
    return _localized('MMMM').format(anchor);
  }

  /// 月份 + 日，不带年份（表格行、坐标轴标签用）
  static String formatMonthDay(DateTime date) {
    return _localized('MMMd').format(date);
  }

  /// 月/日（紧凑，图表 x 轴用；阿语下会用阿语分隔符）
  static String formatShortMonthDay(DateTime date) {
    return _localized('MMMd').format(date);
  }
}
