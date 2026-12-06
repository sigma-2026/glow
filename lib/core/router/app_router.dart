import 'package:flutter/material.dart';
import 'package:glow_app/core/animations/animation_config.dart';
import 'package:glow_app/l10n/app_localizations.dart';
import 'package:glow_app/features/home/presentation/pages/home_page.dart';
import 'package:glow_app/features/weight/presentation/pages/weight_page.dart';
import 'package:glow_app/features/weight/presentation/pages/weight_input_page.dart';
import 'package:glow_app/features/meal/presentation/pages/meal_page.dart';
import 'package:glow_app/features/exercise/presentation/pages/exercise_page.dart';
import 'package:glow_app/features/sleep/presentation/pages/sleep_page.dart';
import 'package:glow_app/features/water/presentation/pages/water_page.dart';
import 'package:glow_app/features/charts/presentation/pages/charts_page.dart';
import 'package:glow_app/features/data_overview/presentation/pages/data_overview_page.dart';
import 'package:glow_app/features/settings/presentation/pages/settings_page.dart';
import 'package:glow_app/features/photo_viewer/presentation/pages/photo_viewer_page.dart';
import 'package:glow_app/features/share/presentation/pages/share_page.dart';

/// 应用路由管理器 - 业界顶尖动画效果
class AppRouter {
  AppRouter._();

  // 路由名称常量
  static const String home = '/';
  static const String weight = '/weight';
  static const String weightInput = '/weight/input';
  static const String meal = '/meal';
  static const String exercise = '/exercise';
  static const String sleep = '/sleep';
  static const String water = '/water';
  static const String charts = '/charts';
  static const String dataOverview = '/data-overview';
  static const String settings = '/settings';
  static const String photoViewer = '/photo-viewer';
  static const String share = '/share';

  /// 路由生成器
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case home:
        return _buildRoute(const HomePage(), settings, isRoot: true);
      
      case weight:
        return _buildRoute(const WeightPage(), settings);
      
      case weightInput:
        final args = settings.arguments as Map<String, dynamic>?;
        return _buildRoute(
          WeightInputPage(
            selectedDate: args?['selectedDate'] as DateTime?,
            existingWeight: args?['existingWeight'] as double?,
          ),
          settings,
          type: _TransitionType.slideUp,
        );
      
      case meal:
        return _buildRoute(const MealPage(), settings);
      
      case exercise:
        return _buildRoute(const ExercisePage(), settings);
      
      case sleep:
        return _buildRoute(const SleepPage(), settings);
      
      case water:
        return _buildRoute(const WaterPage(), settings);
      
      case charts:
        return _buildRoute(const ChartsPage(), settings);
      
      case dataOverview:
        return _buildRoute(const DataOverviewPage(), settings);
      
      case AppRouter.settings:
        return _buildRoute(const SettingsPage(), settings);
      
      case photoViewer:
        final args = settings.arguments as Map<String, dynamic>?;
        final imagePath = args?['imagePath'] as String?;
        if (imagePath == null || imagePath.isEmpty) {
          // 路由错误页在主 isolate 构建，用当前语言的文案；
          // 没有 context 时 AppLocales 已由 MaterialApp.builder 绑定。
          return _buildRoute(
            const _RouteErrorPage(messageKey: _RouteError.imageMissing),
            settings,
            type: _TransitionType.fade,
          );
        }
        return _buildRoute(
          PhotoViewerPage(
            imagePath: imagePath,
            heroTag: args?['heroTag'] as String?,
          ),
          settings,
          type: _TransitionType.fade,
        );
      
      case share:
        return _buildRoute(
          const SharePage(),
          settings,
          type: _TransitionType.slideUp,
        );
      
      default:
        return _buildRoute(
          _RouteErrorPage(
            messageKey: _RouteError.pageNotFound,
            routeName: settings.name,
          ),
          settings,
        );
    }
  }

  /// 构建带有顶尖动画的路由
  static PageRoute<T> _buildRoute<T>(
    Widget page, 
    RouteSettings settings, {
    _TransitionType type = _TransitionType.slide,
    bool isRoot = false,
  }) {
    if (isRoot) {
      return MaterialPageRoute<T>(
        settings: settings,
        builder: (_) => page,
      );
    }

    return PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        switch (type) {
          case _TransitionType.slide:
            return _buildSlideTransition(animation, secondaryAnimation, child);
          case _TransitionType.slideUp:
            return _buildSlideUpTransition(animation, child);
          case _TransitionType.fade:
            return _buildFadeTransition(animation, child);
          case _TransitionType.scale:
            return _buildScaleTransition(animation, child);
        }
      },
      transitionDuration: AnimationConfig.pageTransition,
      reverseTransitionDuration: AnimationConfig.pageReverseTransition,
    );
  }

  /// iOS 风格水平滑动 - 最流畅
  static Widget _buildSlideTransition(
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // 新页面从右滑入
    final slideIn = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.iosCurve,
    ));

    // 当前页面视差滑出
    final slideOut = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.25, 0.0),
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: AnimationConfig.iosCurve,
    ));

    // 新页面淡入
    final fadeIn = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
    );

    // 当前页面轻微暗淡
    final fadeOut = Tween<double>(
      begin: 1.0,
      end: 0.92,
    ).animate(CurvedAnimation(
      parent: secondaryAnimation,
      curve: AnimationConfig.iosCurve,
    ));

    // 新页面阴影
    final elevation = Tween<double>(
      begin: 0.0,
      end: 8.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.standardCurve,
    ));

    return SlideTransition(
      position: slideOut,
      child: FadeTransition(
        opacity: fadeOut,
        child: SlideTransition(
          position: slideIn,
          child: FadeTransition(
            opacity: fadeIn,
            child: AnimatedBuilder(
              animation: elevation,
              builder: (context, child) {
                return DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.15),
                        blurRadius: elevation.value * 2,
                        offset: Offset(-elevation.value / 2, 0),
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  /// 底部滑入过渡 - 用于模态页面
  static Widget _buildSlideUpTransition(
    Animation<double> animation,
    Widget child,
  ) {
    final slide = Tween<Offset>(
      begin: const Offset(0.0, 0.15),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.emphasizedCurve,
    ));

    final fade = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
    ));

    final scale = Tween<double>(
      begin: 0.95,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.emphasizedCurve,
    ));

    return SlideTransition(
      position: slide,
      child: FadeTransition(
        opacity: fade,
        child: ScaleTransition(
          scale: scale,
          child: child,
        ),
      ),
    );
  }

  /// 淡入淡出过渡 - 用于图片查看
  static Widget _buildFadeTransition(
    Animation<double> animation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: AnimationConfig.standardCurve,
      ),
      child: child,
    );
  }

  /// 缩放淡入过渡
  static Widget _buildScaleTransition(
    Animation<double> animation,
    Widget child,
  ) {
    final scale = Tween<double>(
      begin: 0.9,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: AnimationConfig.springCurve,
    ));

    final fade = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    ));

    return FadeTransition(
      opacity: fade,
      child: ScaleTransition(
        scale: scale,
        child: child,
      ),
    );
  }
}

/// 路由错误提示
enum _RouteError { imageMissing, pageNotFound }

/// 路由错误页：文案跟随语言，需要 BuildContext 才能取 l10n，
/// 所以做成独立 widget 而不是在 generateRoute 里直接拼字符串。
class _RouteErrorPage extends StatelessWidget {
  final _RouteError messageKey;
  final String? routeName;

  const _RouteErrorPage({required this.messageKey, this.routeName});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = switch (messageKey) {
      _RouteError.imageMissing => l10n.routeImageMissing,
      _RouteError.pageNotFound =>
        l10n.routePageNotFound(routeName ?? ''),
    };
    return Scaffold(body: Center(child: Text(text)));
  }
}

/// 页面过渡类型
enum _TransitionType {
  slide,    // iOS 风格水平滑动
  slideUp,  // 底部滑入
  fade,     // 淡入淡出
  scale,    // 缩放
}
