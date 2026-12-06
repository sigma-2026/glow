import 'package:flutter/material.dart';

/// Glow 设计 tokens
///
/// 来自 ardot 设计稿（暖调奶油底 + 珊瑚主色 + 蜂蜜色点缀）。
/// 旧的 Material 紫色体系已整体替换：珊瑚色只用在主操作上，
/// 其余强调色都很克制，避免整屏都是饱和色。
class GlowColors {
  GlowColors._();

  // 品牌
  static const Color coral = Color(0xFFFF5A5F);
  static const Color coralDeep = Color(0xFFE5444D);
  static const Color coralSoft = Color(0xFFFFE0E0);
  static const Color honey = Color(0xFFD4A574);

  // 画布与表面
  static const Color canvas = Color(0xFFFFFBF6);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color sunken = Color(0xFFF7F2EE);
  static const Color sunkener = Color(0xFFFAF7F4);
  static const Color hairline = Color(0xFFF2E6D4);

  // 文字
  static const Color ink = Color(0xFF222222);
  static const Color inkSecondary = Color(0xFF717171);
  static const Color inkTertiary = Color(0xFF9A9188);
  static const Color inkOnWarm = Color(0xFF5F5349);

  // 语义
  static const Color success = Color(0xFF7BA688);
  static const Color successSoft = Color(0xFFEDF3EA);
  static const Color successDeep = Color(0xFF5E8A6D);
  static const Color warning = Color(0xFFFFB400);
  static const Color danger = Color(0xFFFF5A5F);

  // 模块色（用于图标、圆环、时间线色点）
  static const Color weight = Color(0xFFC98E5C);
  static const Color weightSoft = Color(0xFFFBF0E6);
  static const Color meal = Color(0xFFFF5A5F);
  static const Color mealSoft = Color(0xFFFFE9E8);
  static const Color exercise = Color(0xFF7BA688);
  static const Color exerciseSoft = Color(0xFFEDF3EA);
  static const Color sleep = Color(0xFF8A6A55);
  static const Color sleepSoft = Color(0xFFF6EFE9);
  static const Color water = Color(0xFFB09F6E);
  static const Color waterSoft = Color(0xFFF5F2E4);
}

/// 圆角与间距，和设计稿一一对应。
class GlowRadius {
  GlowRadius._();
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 28;
  static const double sheet = 30;
}

class GlowSpace {
  GlowSpace._();
  static const double page = 22;
  static const double card = 20;
  static const double gap = 14;
}

/// 字体族名，与 pubspec.yaml 里的 fonts 声明一一对应。
class GlowFonts {
  GlowFonts._();

  /// 标题与数字
  static const String display = 'InterTight';

  /// 正文与标签
  static const String body = 'DMSans';
}

/// 常用文字样式，避免每处都手写 fontSize / weight / color
class GlowText {
  GlowText._();

  static const TextStyle screenTitle = TextStyle(
    fontFamily: GlowFonts.display,
    fontSize: 26,
    fontWeight: FontWeight.w600,
    color: GlowColors.ink,
    height: 1.15,
    letterSpacing: -0.3,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: GlowFonts.display,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: GlowColors.ink,
    height: 1.2,
  );

  /// 大数字（体重等），等宽避免跳动
  static const TextStyle metric = TextStyle(
    fontFamily: GlowFonts.display,
    fontSize: 40,
    fontWeight: FontWeight.w600,
    color: GlowColors.ink,
    height: 1.05,
    letterSpacing: -0.8,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle body = TextStyle(
    fontFamily: GlowFonts.body,
    fontSize: 14,
    color: GlowColors.ink,
    height: 1.5,
  );

  static const TextStyle secondary = TextStyle(
    fontFamily: GlowFonts.body,
    fontSize: 13,
    color: GlowColors.inkSecondary,
    height: 1.45,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: GlowFonts.body,
    fontSize: 12,
    color: GlowColors.inkTertiary,
    height: 1.4,
  );

  static const TextStyle label = TextStyle(
    fontFamily: GlowFonts.body,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: GlowColors.inkTertiary,
    height: 1.3,
  );
}

/// 渐变与阴影
class GlowDecorations {
  GlowDecorations._();

  /// 主按钮的珊瑚渐变
  static const LinearGradient coralGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF6B69), Color(0xFFFF5A5F)],
  );

  /// 睡眠/体重卡片的暖米渐变
  static const LinearGradient warmGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFAF5ED), Color(0xFFF5EBE0)],
  );

  /// 主操作按钮的光晕阴影
  static List<BoxShadow> coralGlow({double opacity = 0.28}) => [
        BoxShadow(
          color: GlowColors.coral.withValues(alpha: opacity),
          blurRadius: 24,
          spreadRadius: -6,
          offset: const Offset(0, 10),
        ),
      ];

  /// 卡片极轻阴影
  static List<BoxShadow> softCard = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.03),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];
}

/// 跟随主题解析的颜色
///
/// `GlowColors` 是一组固定的浅色常量，用在任何主题下都是浅色 ——
/// 深色模式下会直接失配（白卡片压在黑底上、文字看不见）。
///
/// 这里提供一套按当前主题解析的等价色：
/// 需要同时支持深浅色的地方用 `context.glowColors`，
/// 只出现在浅色场景的地方继续用 `GlowColors` 常量。
extension GlowColorContext on BuildContext {
  GlowResolvedColors get glowColors {
    final isDark = Theme.of(this).brightness == Brightness.dark;
    return isDark ? GlowResolvedColors.dark : GlowResolvedColors.light;
  }
}

class GlowResolvedColors {
  final Color canvas;
  /// 品牌柔色：浅色下是极浅的粉/绿，深色下是低透明度品牌色
  final Color coralSoft;
  final Color successSoft;
  final Color mealSoft;
  final Color weightSoft;
  final Color surface;
  final Color sunken;
  final Color sunkener;
  final Color hairline;
  final Color ink;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color inkOnWarm;

  const GlowResolvedColors({
    required this.canvas,
    required this.coralSoft,
    required this.successSoft,
    required this.mealSoft,
    required this.weightSoft,
    required this.surface,
    required this.sunken,
    required this.sunkener,
    required this.hairline,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.inkOnWarm,
  });

  /// 浅色：与 GlowColors 常量一致
  static const light = GlowResolvedColors(
    canvas: GlowColors.canvas,
    coralSoft: GlowColors.coralSoft,
    successSoft: GlowColors.successSoft,
    mealSoft: GlowColors.mealSoft,
    weightSoft: GlowColors.weightSoft,
    surface: GlowColors.surface,
    sunken: GlowColors.sunken,
    sunkener: GlowColors.sunkener,
    hairline: GlowColors.hairline,
    ink: GlowColors.ink,
    inkSecondary: GlowColors.inkSecondary,
    inkTertiary: GlowColors.inkTertiary,
    inkOnWarm: GlowColors.inkOnWarm,
  );

  /// 深色：暖调黑，不是纯黑也不是冷灰
  ///
  /// 关键取值：
  /// - canvas #17130F  带一点棕的深色，比纯黑柔和
  /// - surface #221C17 卡片比画布亮一档，靠明度而非阴影分层
  /// - ink #F5EFE8     暖白，不是纯白（纯白在暖底上会发蓝）
  static const dark = GlowResolvedColors(
    // 中性灰：不抢品牌色，长时间阅读更稳
    canvas: Color(0xFF141414),
    coralSoft: Color(0x33FF5A5F),
    successSoft: Color(0x337BA688),
    mealSoft: Color(0x33FF5A5F),
    weightSoft: Color(0x33C98E5C),
    surface: Color(0xFF1E1E1E),
    sunken: Color(0xFF2A2A2A),
    sunkener: Color(0xFF232323),
    hairline: Color(0xFF343434),
    ink: Color(0xFFF2F2F2),
    inkSecondary: Color(0xFFA8A8A8),
    inkTertiary: Color(0xFF7E7E7E),
    inkOnWarm: Color(0xFFC9C9C9),
  );
}

/// 跟随主题的文字样式
///
/// `GlowText` 的常量把 `GlowColors.ink` 写死了，深色模式下
/// 深色字压深色底，标题会直接看不见。
/// 需要跨主题的地方改用 `context.glowText`。
extension GlowTextContext on BuildContext {
  GlowResolvedText get glowText {
    final c = glowColors;
    return GlowResolvedText(c);
  }
}

class GlowResolvedText {
  final GlowResolvedColors c;

  const GlowResolvedText(this.c);

  TextStyle get screenTitle => TextStyle(
        fontFamily: GlowFonts.display,
        fontSize: 26,
        fontWeight: FontWeight.w600,
        color: c.ink,
        height: 1.15,
        letterSpacing: -0.3,
      );

  TextStyle get sectionTitle => TextStyle(
        fontFamily: GlowFonts.display,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: c.ink,
        height: 1.2,
      );

  TextStyle get body => TextStyle(
        fontFamily: GlowFonts.body,
        fontSize: 14,
        color: c.ink,
        height: 1.5,
      );

  TextStyle get secondary => TextStyle(
        fontFamily: GlowFonts.body,
        fontSize: 13,
        color: c.inkSecondary,
        height: 1.45,
      );

  TextStyle get caption => TextStyle(
        fontFamily: GlowFonts.body,
        fontSize: 12,
        color: c.inkTertiary,
        height: 1.4,
      );

  TextStyle get label => TextStyle(
        fontFamily: GlowFonts.body,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: c.inkTertiary,
        height: 1.3,
      );
}
