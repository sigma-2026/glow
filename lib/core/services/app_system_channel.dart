import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// 系统能力桥（对应 MainActivity 的 `com.glow.app/system` 通道）。
///
/// 目前只有一件事：打开本应用的系统设置页。
/// 相机权限被永久拒绝后系统不再弹授权框，App 内任何「再试一次」
/// 都只会立刻失败；唯一出路是去系统设置里手动开权限，
/// 所以给用户一个直达按钮，而不是让他自己在设置里翻。
class AppSystemChannel {
  AppSystemChannel._();

  static const MethodChannel _channel = MethodChannel('com.glow.app/system');

  /// 打开本应用的系统设置详情页。
  ///
  /// 返回 true 表示系统设置页已成功拉起；非 Android 平台或失败返回 false。
  static Future<bool> openAppSettings() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final opened = await _channel.invokeMethod<bool>('openAppSettings');
      return opened ?? false;
    } catch (_) {
      // 原生端不存在（单元测试、桌面平台）或系统拒绝时静默返回 false，
      // 调用方据此给出兜底提示，而不是崩溃。
      return false;
    }
  }
}
