import 'dart:io';
import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/file_service.dart';

/// 图片查看页面
class PhotoViewerPage extends StatelessWidget {
  final String imagePath;
  final String? heroTag;

  const PhotoViewerPage({
    super.key,
    required this.imagePath,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(context.l10n.photoViewerTitle),
      ),
      body: _buildPhotoView(context, colorScheme),
    );
  }

  Widget _buildPhotoView(BuildContext context, ColorScheme colorScheme) {
    // 尝试同步获取路径
    final syncPath = FileService.instance.getFullPathSync(imagePath);
    
    if (syncPath != null) {
      return _buildPhotoViewWidget(File(syncPath), colorScheme);
    }
    
    // 回退到异步获取
    return FutureBuilder<String>(
      future: FileService.instance.getFullPath(imagePath),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }
        
        if (!snapshot.hasData || snapshot.hasError) {
          return _buildErrorWidget(context, colorScheme);
        }
        
        return _buildPhotoViewWidget(File(snapshot.data!), colorScheme);
      },
    );
  }

  Widget _buildPhotoViewWidget(File file, ColorScheme colorScheme) {
    return PhotoView(
      imageProvider: FileImage(file),
      heroAttributes: heroTag != null
          ? PhotoViewHeroAttributes(tag: heroTag!)
          : null,
      minScale: PhotoViewComputedScale.contained,
      maxScale: PhotoViewComputedScale.covered * 3,
      backgroundDecoration: const BoxDecoration(color: Colors.black),
      loadingBuilder: (context, event) => Center(
        child: CircularProgressIndicator(
          value: event == null
              ? null
              : event.cumulativeBytesLoaded / (event.expectedTotalBytes ?? 1),
          color: Colors.white,
        ),
      ),
      errorBuilder: (context, error, stackTrace) =>
          _buildErrorWidget(context, colorScheme),
    );
  }

  Widget _buildErrorWidget(BuildContext context, ColorScheme colorScheme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 64,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.photoLoadFailed,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
