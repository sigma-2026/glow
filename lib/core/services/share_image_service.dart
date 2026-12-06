import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as path;
import 'package:glow_app/core/services/preferences_service.dart';

/// 分享图片服务
class ShareImageService {
  ShareImageService._();
  static final ShareImageService instance = ShareImageService._();

  /// 将 Widget 截图为图片字节
  Future<Uint8List?> captureWidget(GlobalKey key, {double pixelRatio = 3.0}) async {
    try {
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('截图失败: $e');
      return null;
    }
  }

  /// 保存图片到临时目录
  Future<String?> saveToTemp(Uint8List imageBytes) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final username = PreferencesService.instance.getUsername();
      final filePath = path.join(tempDir.path, '${username}_打卡_$timestamp.png');
      final file = File(filePath);
      await file.writeAsBytes(imageBytes);
      return filePath;
    } catch (e) {
      debugPrint('保存图片失败: $e');
      return null;
    }
  }

  /// 分享图片
  Future<void> shareImage(String filePath, {String? text}) async {
    await Share.shareXFiles(
      [XFile(filePath)],
      text: text,
    );
  }

  /// 截图并分享
  Future<bool> captureAndShare(GlobalKey key, {String? text}) async {
    final bytes = await captureWidget(key);
    if (bytes == null) return false;
    
    final filePath = await saveToTemp(bytes);
    if (filePath == null) return false;
    
    await shareImage(filePath, text: text);
    return true;
  }
}
