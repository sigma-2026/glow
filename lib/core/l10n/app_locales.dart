import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/services/widget_bridge.dart';
import 'package:glow_app/l10n/app_localizations.dart';

/// 支持的语言清单。
///
/// 语言代码、`Locale` 与本地名称放在一处：设置页的「应用语言」
/// 需要这些本地名称（用各语言自己的写法，用户在列表里才认得出），
/// 系统语言解析也需要同一份 `Locale` 列表。
///
/// 选语言的取舍：覆盖 Apple Health / Strava / MyFitnessPal 这类
/// 主流健康 App 常见的语种 —— 简中、繁中、英、日、韩、西、葡、法、
/// 德、意、俄、阿、印地、印尼、土、越、泰，共 17 种。
/// 阿拉伯语是唯一 RTL 语言，布局已做方向化改造（见各页 Directional 用法）。
///
/// 繁中带上 `countryCode: 'TW'`：Flutter 框架的 Material/Cupertino 本地化
/// 按「语言 + 脚本 + 地区」查表，`zh_Hant` 单独一个脚本码会落到港台通用的
/// 一套（如对话框遮罩文案「拒絕」），带上 TW 才会选中台湾用语（「關閉」）。
/// 应用自己的文案查找只看 `scriptCode`，不受影响。
const List<Locale> appSupportedLocales = <Locale>[
  Locale('en'),
  Locale('zh'),
  zhHantLocale,
  Locale('ja'),
  Locale('ko'),
  Locale('es'),
  Locale('pt'),
  Locale('fr'),
  Locale('de'),
  Locale('it'),
  Locale('ru'),
  Locale('ar'),
  Locale('hi'),
  Locale('id'),
  Locale('tr'),
  Locale('vi'),
  Locale('th'),
];

/// 繁体中文（台湾用语）。
const Locale zhHantLocale = Locale.fromSubtags(
  languageCode: 'zh',
  scriptCode: 'Hant',
  countryCode: 'TW',
);

/// 某语言的本地名称（该语言自己的写法）。
///
/// 刻意不写 `locale.toLanguageTag()`：设置列表里出现
/// 「zh-Hant」「pt」这种代码，用户无法辨认。
String localeNativeName(Locale locale) {
  switch (locale.languageCode) {
    case 'zh':
      return locale.scriptCode == 'Hant' ? '繁體中文' : '简体中文';
    case 'en':
      return 'English';
    case 'ja':
      return '日本語';
    case 'ko':
      return '한국어';
    case 'es':
      return 'Español';
    case 'pt':
      return 'Português';
    case 'fr':
      return 'Français';
    case 'de':
      return 'Deutsch';
    case 'it':
      return 'Italiano';
    case 'ru':
      return 'Русский';
    case 'ar':
      return 'العربية';
    case 'hi':
      return 'हिन्दी';
    case 'id':
      return 'Bahasa Indonesia';
    case 'tr':
      return 'Türkçe';
    case 'vi':
      return 'Tiếng Việt';
    case 'th':
      return 'ไทย';
    default:
      return locale.toLanguageTag();
  }
}

/// 把任意系统 locale 解析为受支持的语言。
///
/// 需要它而不是只依赖 Flutter 的默认匹配，原因有两个：
/// 1. 繁体中文设备上报的是 `zh_TW` / `zh_HK` / `zh_MO`（地区），
///    而 gen-l10n 为繁中生成的是 `zh_Hant`（脚本），
///    默认匹配会把它当成简中 `zh`。
/// 2. 地区变体（en_GB、pt_BR、es_419…）应落到同一语言的译文，
///    而不是回退到英文。
Locale? resolveAppLocale(Locale locale) {
  final language = locale.languageCode.toLowerCase();
  if (language == 'zh') {
    final script = locale.scriptCode?.toLowerCase();
    final country = locale.countryCode?.toUpperCase();
    final isTraditional = script == 'hant' ||
        const {'TW', 'HK', 'MO'}.contains(country);
    return isTraditional ? zhHantLocale : const Locale('zh');
  }
  for (final supported in appSupportedLocales) {
    if (supported.languageCode == language) return supported;
  }
  return null;
}

/// 应用语言的持久化状态。
///
/// `null` 表示跟随系统。手动选择后写入 PreferencesService
/// （数据库 key-value，与 theme_mode 同一套机制），重启后保持。
class AppLocaleNotifier extends StateNotifier<Locale?> {
  bool _dirty = false;

  AppLocaleNotifier() : super(null) {
    _loadFromPreferences();
  }

  Future<void> _loadFromPreferences() async {
    await PreferencesService.instance.init();
    final saved = PreferencesService.instance.getAppLocale();
    if (!mounted || _dirty) return;
    state = saved == null ? null : resolveAppLocale(saved) ?? saved;
  }

  /// `null` = 跟随系统
  Future<void> setLocale(Locale? locale) async {
    _dirty = true;
    state = locale;
    await PreferencesService.instance.setAppLocale(locale);
    unawaited(WidgetBridge.refresh());
  }
}

/// 应用语言 Provider（null = 跟随系统）
final appLocaleProvider =
    StateNotifierProvider<AppLocaleNotifier, Locale?>((ref) {
  return AppLocaleNotifier();
});

/// 非 widget 代码访问当前语言文案的地方。
///
/// 为什么需要它：`AppDateUtils`、`ExportService`、`BackgroundTaskService`
/// 这类纯 Dart 层拿不到 `BuildContext`，但它们产出的是直接给用户看的
/// 日期、任务标题与提示。由 `MaterialApp.builder` 在每次构建时绑定
/// 当前 `AppLocalizations`（Localizations 在 builder 之上，已就绪），
/// 这些层就能取到与界面一致的语言。
///
/// 只在 builder 里赋值，所以 widget 树重建（切语言）时会同步更新。
class AppLocales {
  AppLocales._();

  static AppLocalizations? _current;

  /// 当前语言的文案。未绑定（例如单元测试直接调用纯函数）时回退到英文。
  static AppLocalizations get current => _current ?? lookupAppLocalizations(const Locale('en'));

  /// 由 MaterialApp.builder 调用
  static void bind(AppLocalizations localizations) {
    _current = localizations;
  }

  @visibleForTesting
  static void reset() {
    _current = null;
  }
}

/// 把应用语言映射到 intl 的日期/数字数据 locale。
///
/// 应用的繁中资源名是 `zh_Hant`（脚本码），而 intl 的日期符号/星期规则
/// 按地区组织：`zh_Hant` 在 intl 里没有独立数据，会退到按 `zh` 处理的
/// 简体规则（星期显示成「周一」而不是「週一」）。映射到 `zh_TW`
/// 才是台湾的用词与格式。
///
/// 其余语言直接把 `en_US` 这样的资源名交给 intl 即可；
/// 没有地区的小语种（`ar`、`hi`…）intl 也能识别。
String appLocaleToIntlLocale(AppLocalizations l10n) {
  final name = l10n.localeName;
  if (name == 'zh_Hant') return 'zh_TW';
  return name;
}

/// 便捷扩展：`context.l10n.settingsTitle`
extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
