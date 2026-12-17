import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:uuid/uuid.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

/// 文件服务 - 管理应用私有目录下的文件存储
/// 包含高性能图片压缩功能
class FileService {
  FileService._();
  
  static final FileService instance = FileService._();
  
  static const String _imagesFolderName = 'images';
  static const Uuid _uuid = Uuid();
  
  // 图片压缩配置
  static const int _maxImageWidth = 1920;   // 最大宽度（Full HD）
  static const int _maxImageHeight = 1920;  // 最大高度
  static const int _imageQuality = 85;      // JPEG 质量（85% 是视觉无损的最佳平衡点）
  static const int _minCompressSize = 100 * 1024; // 小于 100KB 的图片不压缩
  
  // 缓存应用目录路径，避免重复IO
  String? _cachedAppDirPath;
  String? _cachedImagesDirPath;
  
  /// 获取应用私有目录路径（带缓存）
  Future<String> get _appDirPath async {
    if (_cachedAppDirPath != null) return _cachedAppDirPath!;
    final appDir = await getApplicationDocumentsDirectory();
    _cachedAppDirPath = appDir.path;
    return _cachedAppDirPath!;
  }
  
  /// 获取图片存储目录路径（带缓存）
  Future<String> get _imagesDirPath async {
    if (_cachedImagesDirPath != null) return _cachedImagesDirPath!;
    final appDirPath = await _appDirPath;
    _cachedImagesDirPath = path.join(appDirPath, _imagesFolderName);
    
    // 确保目录存在
    final imagesDir = Directory(_cachedImagesDirPath!);
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    
    return _cachedImagesDirPath!;
  }

  /// 获取图片存储目录
  Future<Directory> get imagesDirectory async {
    return Directory(await _imagesDirPath);
  }
  
  /// 保存图片到应用私有目录（带压缩，高性能版本）
  /// 返回相对路径（相对于应用文档目录）
  /// 
  /// 性能优化策略：
  /// 1. 使用原生压缩库（flutter_image_compress），比纯 Dart 快 10 倍以上
  /// 2. 小图片跳过压缩，直接复制
  /// 3. 压缩操作在原生层执行，不阻塞 UI 线程
  Future<String> saveImage(File imageFile, {String? prefix}) async {
    final imagesDirPath = await _imagesDirPath;

    // 生成唯一文件名（统一转码为 .jpg，体积更小且剥离 EXIF 隐私元数据）
    final fileName = '${prefix ?? 'img'}_${_uuid.v4()}.jpg';
    final targetPath = path.join(imagesDirPath, fileName);

    final originalSize = await imageFile.length();
    final compressedBytes = await _compressImage(imageFile);

    if (compressedBytes != null) {
      final targetFile = File(targetPath);
      await targetFile.writeAsBytes(compressedBytes, flush: false);

      final compressedSize = compressedBytes.length;
      final ratio = originalSize > 0
          ? ((1 - compressedSize / originalSize) * 100).toStringAsFixed(1)
          : '0.0';
      debugPrint(
          '📷 图片处理完成: ${_formatFileSize(originalSize)} → ${_formatFileSize(compressedSize)} (减少 $ratio%)');
    } else {
      // 压缩失败，回退到直接复制
      await imageFile.copy(targetPath);
      debugPrint('📷 压缩失败，使用原图');
    }

    // 延时清理临时目录里的拍摄源文件（留足时间给缩略图浮条解码）
    unawaited(_cleanupTempSourceDelayed(imageFile));

    // 返回相对路径
    return path.join(_imagesFolderName, fileName);
  }

  Future<void> _cleanupTempSourceDelayed(File sourceFile) async {
    if (kIsWeb) return;
    try {
      final tempDir = await getTemporaryDirectory();
      final sourceAbs = path.normalize(sourceFile.absolute.path);
      final tempAbs = path.normalize(tempDir.absolute.path);
      if (!path.isWithin(tempAbs, sourceAbs)) return;
      await Future<void>.delayed(const Duration(seconds: 15));
      if (await sourceFile.exists()) {
        await sourceFile.delete();
      }
    } catch (_) {
      // 临时文件清理失败不影响主流程
    }
  }
  
  /// 高性能原生图片压缩
  /// 使用 flutter_image_compress 在原生层执行，不阻塞 Dart 线程
  Future<Uint8List?> _compressImage(File file) async {
    try {
      final result = await FlutterImageCompress.compressWithFile(
        file.absolute.path,
        minWidth: _maxImageWidth,
        minHeight: _maxImageHeight,
        quality: _imageQuality,
        format: CompressFormat.jpeg,
        keepExif: false, // 移除 EXIF 数据，减小体积
      );
      return result;
    } catch (e) {
      debugPrint('图片压缩异常: $e');
      return null;
    }
  }
  
  /// 格式化文件大小显示
  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
  
  /// 保存字节数据为图片文件（统一重编码/压缩并尊重扩展名）
  Future<String> saveImageBytes(List<int> bytes, {String? prefix, String extension = '.jpg'}) async {
    final imagesDirPath = await _imagesDirPath;
    final normalizedExt = extension.startsWith('.') ? extension : '.$extension';
    final isJpeg = normalizedExt.toLowerCase() == '.jpg' ||
        normalizedExt.toLowerCase() == '.jpeg';

    // 生成唯一文件名
    final fileName = '${prefix ?? 'img'}_${_uuid.v4()}$normalizedExt';
    final targetPath = path.join(imagesDirPath, fileName);

    if (isJpeg || bytes.length > _minCompressSize) {
      final compressedBytes = await _compressBytes(Uint8List.fromList(bytes));
      if (compressedBytes != null) {
        final file = File(targetPath);
        await file.writeAsBytes(compressedBytes, flush: false);
        debugPrint('📷 字节数据压缩: ${_formatFileSize(bytes.length)} → ${_formatFileSize(compressedBytes.length)}');
        return path.join(_imagesFolderName, fileName);
      }
    }

    // 非 JPEG 且较小、或压缩失败，直接写入
    final file = File(targetPath);
    await file.writeAsBytes(bytes, flush: false);

    // 返回相对路径
    return path.join(_imagesFolderName, fileName);
  }
  
  /// 压缩字节数据
  Future<Uint8List?> _compressBytes(Uint8List bytes) async {
    try {
      final result = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: _maxImageWidth,
        minHeight: _maxImageHeight,
        quality: _imageQuality,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      return result;
    } catch (e) {
      debugPrint('字节压缩异常: $e');
      return null;
    }
  }
  
  /// 根据相对路径获取完整文件路径（同步版本，需先初始化）
  String? getFullPathSync(String relativePath) {
    if (_cachedAppDirPath == null) return null;
    return path.join(_cachedAppDirPath!, relativePath);
  }
  
  /// 根据相对路径获取完整文件路径
  Future<String> getFullPath(String relativePath) async {
    final appDirPath = await _appDirPath;
    return path.join(appDirPath, relativePath);
  }
  
  /// 根据相对路径获取 File 对象
  Future<File> getFile(String relativePath) async {
    final fullPath = await getFullPath(relativePath);
    return File(fullPath);
  }
  
  /// 删除图片文件
  Future<void> deleteImage(String relativePath) async {
    try {
      final file = await getFile(relativePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      // 忽略删除失败的情况
    }
  }
  
  /// 获取图片目录下所有文件
  Future<List<File>> getAllImages() async {
    final imagesDir = await imagesDirectory;
    final files = <File>[];
    
    await for (final entity in imagesDir.list()) {
      if (entity is File) {
        files.add(entity);
      }
    }
    
    return files;
  }
  
  /// 获取应用数据目录路径
  Future<String> get appDirectoryPath async {
    return await _appDirPath;
  }
  
  /// 获取图片目录总大小（字节）
  Future<int> getImagesDirectorySize() async {
    try {
      final imagesDir = await imagesDirectory;
      int totalSize = 0;
      
      await for (final entity in imagesDir.list(recursive: true)) {
        if (entity is File) {
          totalSize += await entity.length();
        }
      }
      
      return totalSize;
    } catch (e) {
      return 0;
    }
  }
  
  /// 获取图片文件数量
  Future<int> getImagesCount() async {
    try {
      final imagesDir = await imagesDirectory;
      int count = 0;
      
      await for (final entity in imagesDir.list()) {
        if (entity is File) {
          count++;
        }
      }
      
      return count;
    } catch (e) {
      return 0;
    }
  }
  
  /// 清除所有图片文件
  Future<void> clearAllImages() async {
    try {
      final imagesDir = await imagesDirectory;
      
      await for (final entity in imagesDir.list()) {
        if (entity is File) {
          await entity.delete();
        }
      }
    } catch (e) {
      // 忽略错误，可能目录不存在
    }
  }
  
  /// 初始化缓存（应用启动时调用）
  Future<void> initialize() async {
    await _appDirPath;
    await _imagesDirPath;
  }
}
