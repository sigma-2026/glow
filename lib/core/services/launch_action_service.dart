import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Reads Android App Shortcuts launch intents and warm-launch callbacks.
class LaunchActionService {
  LaunchActionService._();

  static final LaunchActionService instance = LaunchActionService._();

  static const String actionSnapMeal = 'snap_meal';
  static const String actionQuickRecord = 'quick_record';

  static const MethodChannel _channel =
      MethodChannel('com.glow.app/launch_action');

  void Function(String action)? _listener;

  /// Consumes a cold-start shortcut action if present, returning null on web
  /// or platforms that do not implement the channel.
  Future<String?> consumeInitialAction() async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('getInitialAction');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Registers or clears the warm-launch callback for incoming shortcut intents.
  void setActionListener(void Function(String action)? onAction) {
    _listener = onAction;
    if (kIsWeb) return;
    if (onAction == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAction' && call.arguments is String) {
        _listener?.call(call.arguments as String);
      }
    });
  }
}
