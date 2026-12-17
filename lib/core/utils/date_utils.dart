import 'package:flutter/material.dart' show BuildContext, MaterialLocalizations, MediaQuery, TimeOfDay;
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

  /// 当前语言的 DateFormat。
  ///
  /// - locale 走 [appLocaleToIntlLocale]：繁中的 `zh_Hant` 要映射成
  ///   `zh_TW` 才会拿到台湾的星期用词（週一，而不是简体的周一）。
  /// - 数字固定用西文数字：阿语下框架的日期符号会输出阿拉伯-印度数字
  ///   「١٧ ديسمبر」，而界面其它数字（输入框、体重、图表刻度）都是西文
  ///   数字，同一屏混用两套字形。统一成西文数字。
  static DateFormat _localized(String pattern) {
    final format = DateFormat(pattern, appLocaleToIntlLocale(AppLocales.current));
    format.useNativeDigits = false;
    return format;
  }

  /// 星期短名格式：阿语的 'E' 在 intl 里会给出完整星期名
  /// （الاثنين，五到八个字母），首页七天周条里根本放不下；
  /// 改用窄格式 'EEEEE'（ح ن ث ر خ ج س，CLDR 的阿语单字母缩写）。
  static DateFormat get _weekdayShortFormat {
    final narrow = AppLocales.current.localeName.startsWith('ar');
    return _localized(narrow ? 'EEEEE' : 'E');
  }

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
  static String get yesterday {
    final now = DateTime.now();
    return dateToString(DateTime(now.year, now.month, now.day - 1));
  }

  /// 中等长度日期（如 11月18日 / Nov 18 / ١٨ نوفمبر）
  static String formatDisplayDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDate = DateTime(date.year, date.month, date.day);

    if (targetDate == today) {
      return AppLocales.current.commonToday;
    } else if (targetDate == DateTime(today.year, today.month, today.day - 1)) {
      return AppLocales.current.commonYesterday;
    } else if (targetDate == DateTime(today.year, today.month, today.day + 1)) {
      return AppLocales.current.commonTomorrow;
    }

    return _localized('MMMd').format(date);
  }

  /// 完整日期（如 2026年11月18日 / November 18, 2026）
  static String formatFullDate(DateTime date) {
    return _localized('yMMMd').format(date);
  }

  /// 完整日期 + 星期（如 2026年11月18日星期二 / Tuesday, November 18, 2026）
  static String formatFullDateWithWeekday(DateTime date) {
    final format = DateFormat.yMMMMEEEEd(appLocaleToIntlLocale(AppLocales.current));
    format.useNativeDigits = false;
    return format.format(date);
  }

  /// 格式化时间 (HH:mm)。
  /// 24 小时制在国际范围内歧义最小，健康记录也不需要 AM/PM 语境。
  /// UI 上请优先用 [formatClock]（跟随系统 12/24 小时偏好）。
  static String formatTime(DateTime dateTime) {
    return DateFormat('HH:mm', 'en_US').format(dateTime);
  }

  /// 界面显示用的钟点时间：跟随系统的 12/24 小时偏好与当前语言，
  /// 如中文 24h 下「03:26」、英文 12h 下「3:26 AM」。
  static String formatClock(BuildContext context, DateTime dateTime) {
    final localizations = MaterialLocalizations.of(context);
    return localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(dateTime),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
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

  /// 星期短名（周一 / Mon / الاثنين，阿语为单字母缩写）
  static String getWeekdayShortName(DateTime date) {
    return _weekdayShortFormat.format(date);
  }

  /// 星期第 `weekday` 天（1=周一）的短名
  static String weekdayShortNameByNumber(int weekday) {
    // 2024-01-01 是周一，用它作为锚点
    final anchor = DateTime(2024, 1, weekday);
    return _weekdayShortFormat.format(anchor);
  }

  /// 月份名称（跟随语言）
  static String getMonthName(int month) {
    final anchor = DateTime(2024, month, 1);
    return _localized('MMMM').format(anchor);
  }

  /// 月份 + 年（如 2026年12月 / December 2026，日历标题用；西文数字）
  static String formatMonthYear(DateTime date) {
    return _localized('yMMMM').format(date);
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
