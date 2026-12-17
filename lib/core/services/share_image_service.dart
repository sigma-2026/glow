import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show debugPrint;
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

  /// 清洗文件名中的危险字符（如 `/`、`\`、`:` 等），避免路径穿越或写文件崩溃
  static String sanitizeFilenamePart(String raw, {String fallback = 'glow'}) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'(?:[\\/:*?"<>|\x00-\x1F\s]|\.{2,})+'), '_')
        .replaceAll(RegExp(r'^[_.]+|[_.]+$'), '');
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 32 ? cleaned.substring(0, 32) : cleaned;
  }

  /// 将 Widget 截图为图片字节
  Future<Uint8List?> captureWidget(GlobalKey key, {double pixelRatio = 3.0}) async {
    ui.Image? image;
    try {
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;

      image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('截图失败: $e');
      return null;
    } finally {
      image?.dispose();
    }
  }

  /// 保存图片到临时目录
  Future<String?> saveToTemp(Uint8List imageBytes) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final safeName = sanitizeFilenamePart(
        PreferencesService.instance.getUsername(),
      );
      final filePath = path.join(tempDir.path, 'glow_share_${safeName}_$timestamp.png');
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
    try {
      final bytes = await captureWidget(key);
      if (bytes == null) return false;

      final filePath = await saveToTemp(bytes);
      if (filePath == null) return false;

      await shareImage(filePath, text: text);
      return true;
    } catch (e) {
      debugPrint('分享失败: $e');
      return false;
    }
  }
}
