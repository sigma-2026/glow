import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' as intl;

import 'package:glow_app/core/l10n/app_locales.dart';

/// 数字格式化工具：跟随当前语言。
///
/// 为什么不用 `value.toStringAsFixed(1)`：
/// - 小数点符号不同：德/西/俄/印尼用逗号（60,5），英/中用句点（60.5）。
///   阿拉伯语用阿拉伯-印度数字或本地小数分隔符，差别更大。
/// - 语义不同：toStringAsFixed 是「给程序员看的字符串」，
///   NumberFormat 才是「给用户看的数字」。
///
/// 用法：
/// - 单独的指标（体重、百分比）→ [decimal1] / [decimal0]
/// - 带单位的完整句子 → 交给 ARB 的 `decimalPattern` 占位符（自动格式化）
class AppNumberFormat {
  AppNumberFormat._();

  /// intl 的数字 locale：繁中映射到 zh_TW（见 [appLocaleToIntlLocale]）
  static String get _intlLocale => appLocaleToIntlLocale(AppLocales.current);

  /// 固定 1 位小数，跟随当前语言（60.5 / 60,5 / 60.5）
  static String decimal1(num value) {
    return intl.NumberFormat.decimalPatternDigits(
      locale: _intlLocale,
      decimalDigits: 1,
    ).format(value);
  }

  /// 固定 0 位小数
  static String decimal0(num value) {
    return intl.NumberFormat.decimalPatternDigits(
      locale: _intlLocale,
      decimalDigits: 0,
    ).format(value);
  }

  /// 整数 / 小数自适应：1 → "1"，1.5 → "1.5"（跟随语言）
  static String compact(num value) {
    final pattern = value == value.roundToDouble()
        ? intl.NumberFormat.decimalPattern(_intlLocale)
        : intl.NumberFormat.decimalPatternDigits(
            locale: _intlLocale,
            decimalDigits: 1,
          );
    return pattern.format(value);
  }

  /// 百分比，固定 1 位小数（如 87.5% / 87,5 % / 87.5٪）
  static String percent1(num value) {
    final format = intl.NumberFormat.decimalPercentPattern(
      locale: _intlLocale,
      decimalDigits: 1,
    );
    return ltrNumber(format.format(value / 100));
  }

  /// 百分比，不保留小数（如 100% / 100 % / 100٪）。
  ///
  /// 用于达成率这类本身就是整数的指标；`percent1` 会显示成 "100.0%"，
  /// 读起来像仪表盘而不是给人看的一句话。
  static String percent0(num value) {
    final format = intl.NumberFormat.decimalPercentPattern(
      locale: _intlLocale,
      decimalDigits: 0,
    );
    return ltrNumber(format.format(value / 100));
  }

  /// 快速符号（+ / − / 无）用于「较上次变化」这类对比数值。
  /// 负号用真正的减号 U+2212，避免和连接符混淆。
  static String signed1(num value) {
    final formatted = decimal1(value.abs());
    if (value > 0) return '+$formatted';
    if (value < 0) return '−$formatted';
    return formatted;
  }
}

/// 工具方法：把当今天日期换算成「今天 / 昨天 / 前天 / 具体日期」。
///
/// 放在这里而不是 AppDateUtils：它需要 l10n 文案，属于 UI 层语义。
class AppRelativeDate {
  AppRelativeDate._();

  /// 相对今天的自然日差（0 = 今天，1 = 昨天，-1 = 明天）
  static int daysFromToday(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    return today.difference(target).inDays;
  }

  /// 短标签：「今天 / 昨天 / 前天 / 11月18日」
  static String shortLabel(DateTime date) {
    final l10n = AppLocales.current;
    final diff = daysFromToday(date);
    if (diff == 0) return l10n.commonToday;
    if (diff == 1) return l10n.commonYesterday;
    if (diff == 2) return l10n.commonDayBeforeYesterday;
    final now = DateTime.now();
    final locale = appLocaleToIntlLocale(l10n);
    if (date.year == now.year) {
      return _dateFormat('MMMd', locale).format(date);
    }
    return _dateFormat('yMMMd', locale).format(date);
  }

  /// 短标签 + 星期：「今天 星期二」
  static String shortLabelWithWeekday(DateTime date) {
    final weekday = _dateFormat(
      'EEEE',
      appLocaleToIntlLocale(AppLocales.current),
    ).format(date);
    return '${shortLabel(date)} $weekday';
  }

  static intl.DateFormat _dateFormat(String pattern, String locale) {
    final format = intl.DateFormat(pattern, locale);
    format.useNativeDigits = false;
    return format;
  }
}

/// 数字工具：与 UI 无关的数学格式，仍在这里集中，避免散落 toStringAsFixed。
///
/// 保留给「必须稳定、不能跟随语言」的场景：文件名、日志、调试输出。
String stableDecimal(double value, [int digits = 1]) {
  return value.toStringAsFixed(digits);
}

/// 把 BuildContext 里的 TextDirection 暴露给自绘组件（图表坐标轴等）。
///
/// 图表的数据坐标（时间从左到右）在 RTL 下不镜像 —— 与 Excel、股票 App
/// 一致：多语环境下时间轴始终保持同向，避免用户误读。文字标签本身
/// 仍由 Text 按 bidi 规则排布。
TextDirection textDirectionOf(BuildContext context) {
  return Directionality.maybeOf(context) ?? TextDirection.ltr;
}

/// 把「数字 + 符号 + 单位」这类**必须按固定顺序阅读**的字符串
/// 钉在 LTR 方向下渲染。
///
/// 为什么需要它：阿拉伯语下 `TextDirection.rtl` 会让 Flutter 的 bidi
/// 算法重排中性的分隔符与单位 —— 实测（见 docs/audit-2026-11-29）：
/// - `3 / 5`  → `5 / 3`（带空格的斜杠两侧整段交换）
/// - `59.5 kg` → `kg 59.5`（单位跑到数字前面）
/// - 两个并排的 Text（`RollingNumber` + `/30`）在 RTL 的 Row 里
///   从右往左排，视觉上读成 `30/13`
///
/// 这不是「阿拉伯语要用阿拉伯语顺序」的问题：`13/30` 里的
/// 分子分母、`59.5 kg` 里的数值与单位，是**同一个语义整体**，
/// 拆开重排会让用户读到不存在的数字（例如 `30` 天里的第 `31` 天）。
///
/// 用 LRI/PDI（U+2066/U+2069）而不是 RLI：本机实测 RLI 不生效
/// （`3 / 5` 仍渲染成 `5 / 3`），LRI 才把整段钉成 LTR。
/// Unicode 规定两者对「全中性字符」的处理本就不同，这里以实测为准；
/// 若将来换引擎，请重跑 test/bidi_numbers_test.dart。
///
/// 用转义序列而不是直接写不可见字符：后者会让源码里出现
/// 「看不见的字符」，diff 与编辑器都很难排查。
const String _lri = '\u2066';
const String _pdi = '\u2069';

String ltrNumber(String text) => '$_lri$text$_pdi';

/// \u6d4b\u8bd5\u7528\uff1a\u628a\u5e26\u9694\u79bb\u7b26\u7684\u5b57\u7b26\u4e32\u8fd8\u539f\u6210\u7528\u6237\u5b9e\u9645\u770b\u5230\u7684\u5185\u5bb9\u3002
///
/// `ltrNumber('3 / 5')` \u7684\u8fd4\u56de\u503c\u91cc\u6709\u4e0d\u53ef\u89c1\u63a7\u5236\u7b26\uff0c\u76f4\u63a5\u4e0e
/// \u666e\u901a\u5b57\u7b26\u4e32\u6bd4\u8f83\u6c38\u8fdc\u4e0d\u76f8\u7b49\uff1b\u65ad\u8a00\u65f6\u5148\u8fc7\u4e00\u904d\u8fd9\u4e2a\u51fd\u6570\u3002
@visibleForTesting
String stripBidiIsolates(String text) =>
    text.replaceAll(_lri, '').replaceAll(_pdi, '');

/// \u6d4b\u8bd5\u7528\uff1a\u8fd9\u6bb5\u6587\u5b57\u662f\u5426\u5df2\u7ecf\u88ab\u9694\u79bb\u7b26\u5305\u88f9\u3002
@visibleForTesting
bool hasBidiIsolation(String text) =>
    text.startsWith(_lri) && text.endsWith(_pdi);

