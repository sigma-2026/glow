import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// 桌面小组件的刷新桥。
///
/// **为什么小组件不从这里拿数据**：原生小组件（Kotlin + RemoteViews）
/// 直接读同一个 `glow_health.db`。这样即使 App 从未启动、或设备刚重启，
/// 小组件也能显示正确的数字 —— 如果改成「Flutter 写快照、原生读快照」，
/// 数据就会卡在最后一次 Flutter 运行时的状态，重启后一片空白。
///
/// 所以这个类只做一件事：**告诉原生「数据变了，重画」**。
/// 数据库里的聚合同样由原生自己算（见 `WidgetData.kt`），
/// 两边共用一张表，不存在第二份真相。
///
/// 代价是聚合逻辑在 Dart 与 Kotlin 各有一份。这两份都很短
///（今日体重、五项是否达标、植物累计天数），且都有明确的产品口径注释；
/// 比让小组件显示过期数据要好得多。
class WidgetBridge {
  WidgetBridge._();

  static const String _channel = 'com.glow.app/widget';

  static bool _scheduled = false;

  /// 请求原生端刷新所有小组件实例。
  ///
  /// 合并同一帧内的多次调用：一次导入会连着写几十条记录，
  /// 每条都触发一次 `updateAppWidget` 会明显卡顿，也会闪。
  static Future<void> refresh() async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (_scheduled) return;
    _scheduled = true;
    await Future<void>.delayed(Duration.zero);
    _scheduled = false;
    try {
      await const MethodChannel(_channel).invokeMethod<void>('refresh');
    } catch (_) {
      // 原生端不存在（单元测试、桌面平台）时静默忽略。
      // 刷新失败不该让「记一笔」看起来失败。
    }
  }
}
