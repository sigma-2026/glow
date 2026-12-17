import 'package:camera/camera.dart';

/// 相机列表缓存服务
///
/// 刻意**不在** App 冷启动时调用 `availableCameras()`：
/// 在 iOS 上首次枚举相机可能触发权限提示，且增加启动耗时。
/// 只在用户真正进入内置相机时懒加载一次并缓存，后续打开毫秒级复用。
class CameraCacheService {
  CameraCacheService._();

  static final CameraCacheService instance = CameraCacheService._();

  List<CameraDescription>? _cachedCameras;
  Future<List<CameraDescription>>? _inflight;

  Future<List<CameraDescription>> getCameras() {
    final cached = _cachedCameras;
    if (cached != null && cached.isNotEmpty) {
      return Future.value(cached);
    }
    return _inflight ??= _load();
  }

  Future<List<CameraDescription>> _load() async {
    try {
      final list = await availableCameras();
      if (list.isNotEmpty) {
        _cachedCameras = list;
      }
      return list;
    } finally {
      _inflight = null;
    }
  }

  void clearCache() {
    _cachedCameras = null;
    _inflight = null;
  }
}
