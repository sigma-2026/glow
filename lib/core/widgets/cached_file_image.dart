import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:glow_app/core/services/file_service.dart';

/// 路径缓存，避免重复异步调用
final Map<String, String> _pathCache = {};

/// 高性能本地图片组件
/// 使用同步路径获取和内存缓存，避免重复的异步调用
class CachedFileImage extends StatelessWidget {
  final String relativePath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;

  const CachedFileImage({
    super.key,
    required this.relativePath,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // 乐观写入期间可能直接传入拍摄的临时文件绝对路径，直接渲染实现零延迟展示
    if (p.isAbsolute(relativePath)) {
      return _buildImage(relativePath, colorScheme);
    }

    // 尝试同步获取路径（性能最优）
    final syncPath = FileService.instance.getFullPathSync(relativePath);
    
    if (syncPath != null) {
      return _buildImage(syncPath, colorScheme);
    }
    
    // 检查缓存
    final cachedPath = _pathCache[relativePath];
    if (cachedPath != null) {
      return _buildImage(cachedPath, colorScheme);
    }
    
    // 回退到异步获取（首次加载时），并缓存结果
    return FutureBuilder<String>(
      future: _getAndCachePath(relativePath),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return placeholder ?? _buildPlaceholder(colorScheme);
        }
        return _buildImage(snapshot.data!, colorScheme);
      },
    );
  }
  
  static Future<String> _getAndCachePath(String relativePath) async {
    final fullPath = await FileService.instance.getFullPath(relativePath);
    _pathCache[relativePath] = fullPath;
    return fullPath;
  }

  Widget _buildImage(String fullPath, ColorScheme colorScheme) {
    final file = File(fullPath);
    
    Widget image = Image.file(
      file,
      width: width,
      height: height,
      fit: fit,
      // 只在给定了有限尺寸时才指定解码尺寸；
      // double.infinity（撑满宽度）会让 (width * 2).toInt() 抛出
      // "Unsupported operation: Infinity or NaN toInt" 并把整页渲染成错误块。
      cacheWidth: width != null && width!.isFinite ? (width! * 2).toInt() : null,
      cacheHeight: height != null && height!.isFinite ? (height! * 2).toInt() : null,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => errorWidget ?? _buildErrorWidget(colorScheme),
    );
    
    if (borderRadius != null) {
      image = ClipRRect(
        borderRadius: borderRadius!,
        child: image,
      );
    }
    
    return image;
  }

  Widget _buildPlaceholder(ColorScheme colorScheme) {
    return Container(
      width: width,
      height: height,
      color: colorScheme.surfaceContainerHighest,
    );
  }

  Widget _buildErrorWidget(ColorScheme colorScheme) {
    return Container(
      width: width,
      height: height,
      color: colorScheme.surfaceContainerHighest,
      child: Icon(
        Icons.broken_image_outlined,
        size: 48,
        color: colorScheme.onSurfaceVariant.withOpacity(0.5),
      ),
    );
  }
}
