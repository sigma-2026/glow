import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/file_service.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';

/// 图片查看页面：全屏沉浸 + 未放大时下滑关闭 + 多图左右滑动 + 底部拇指区关闭钮
class PhotoViewerPage extends StatefulWidget {
  final String imagePath;
  final String? heroTag;
  final List<String>? imagePaths;
  final List<String>? heroTags;
  final int initialIndex;

  const PhotoViewerPage({
    super.key,
    required this.imagePath,
    this.heroTag,
    this.imagePaths,
    this.heroTags,
    this.initialIndex = 0,
  });

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  PageController? _pageController;
  late int _currentIndex;
  bool _isZoomed = false;
  late Future<File?> _singleFileFuture;
  late Future<List<File?>> _galleryFilesFuture;

  List<String> get _paths =>
      (widget.imagePaths != null && widget.imagePaths!.isNotEmpty)
          ? widget.imagePaths!
          : [widget.imagePath];

  bool get _isGallery => _paths.length > 1;

  @override
  void initState() {
    super.initState();
    final maxIdx = _paths.length - 1;
    _currentIndex = widget.initialIndex.clamp(0, maxIdx < 0 ? 0 : maxIdx);
    if (_isGallery) {
      _pageController = PageController(initialPage: _currentIndex);
    }
    _initFutures();
  }

  void _initFutures() {
    _singleFileFuture = _resolveFile(widget.imagePath);
    _galleryFilesFuture = Future.wait(_paths.map(_resolveFile));
  }

  @override
  void didUpdateWidget(covariant PhotoViewerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagePath != widget.imagePath ||
        oldWidget.imagePaths != widget.imagePaths) {
      _initFutures();
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragEnd: _isZoomed
              ? null
              : (details) {
                  if ((details.primaryVelocity ?? 0) > 500) {
                    Navigator.of(context).maybePop();
                  }
                },
          child: Stack(
            fit: StackFit.expand,
            children: [
              _isGallery
                  ? _buildGallery(context, colorScheme)
                  : _buildSinglePhoto(context, colorScheme),
              if (_isGallery)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Center(
                      child: Semantics(
                        liveRegion: true,
                        label: '${_currentIndex + 1} / ${_paths.length}',
                        child: Container(
                          margin: const EdgeInsets.only(top: 12),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Text(
                            ltrNumber('${_currentIndex + 1} / ${_paths.length}'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Center(
                      child: GlowPressable(
                        semanticLabel: context.l10n.commonClose,
                        haptic: false,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).maybePop();
                        },
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSinglePhoto(BuildContext context, ColorScheme colorScheme) {
    return FutureBuilder<File?>(
      future: _singleFileFuture,
      initialData: _resolveFileSync(widget.imagePath),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            snapshot.data == null) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }
        final file = snapshot.data;
        if (file == null) {
          return _buildErrorWidget(context);
        }
        return _buildPhotoViewWidget(file);
      },
    );
  }

  Widget _buildGallery(BuildContext context, ColorScheme colorScheme) {
    final paths = _paths;
    return FutureBuilder<List<File?>>(
      future: _galleryFilesFuture,
      builder: (context, snapshot) {
        final files = snapshot.data ?? [for (final path in paths) _resolveFileSync(path)];
        if (snapshot.connectionState == ConnectionState.waiting &&
            files.every((f) => f == null)) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }
        return PhotoViewGallery.builder(
          pageController: _pageController,
          itemCount: paths.length,
          scrollPhysics: const BouncingScrollPhysics(),
          backgroundDecoration: const BoxDecoration(color: Colors.black),
          onPageChanged: (index) {
            setState(() {
              _currentIndex = index;
              _isZoomed = false;
            });
          },
          scaleStateChangedCallback: (state) {
            final zoomed = state != PhotoViewScaleState.initial;
            if (zoomed != _isZoomed) {
              setState(() => _isZoomed = zoomed);
            }
          },
          builder: (context, index) {
            final file = files[index];
            final tag = (widget.heroTags != null && index < widget.heroTags!.length)
                ? widget.heroTags![index]
                : (index == _currentIndex ? widget.heroTag : null);
            if (file == null) {
              return PhotoViewGalleryPageOptions.customChild(
                child: _buildErrorWidget(context),
              );
            }
            return PhotoViewGalleryPageOptions(
              imageProvider: ResizeImage.resizeIfNeeded(
                2048,
                null,
                FileImage(file),
              ),
              heroAttributes: (tag != null && tag.isNotEmpty)
                  ? PhotoViewHeroAttributes(tag: tag)
                  : null,
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 3,
              errorBuilder: (context, error, stackTrace) =>
                  _buildErrorWidget(context),
            );
          },
        );
      },
    );
  }

  File? _resolveFileSync(String path) {
    if (p.isAbsolute(path)) return File(path);
    final syncPath = FileService.instance.getFullPathSync(path);
    return syncPath != null ? File(syncPath) : null;
  }

  Future<File?> _resolveFile(String path) async {
    final sync = _resolveFileSync(path);
    if (sync != null) return sync;
    try {
      final resolved = await FileService.instance.getFullPath(path);
      return File(resolved);
    } catch (_) {
      return null;
    }
  }

  Widget _buildPhotoViewWidget(File file) {
    return PhotoView(
      imageProvider: ResizeImage.resizeIfNeeded(2048, null, FileImage(file)),
      heroAttributes: widget.heroTag != null
          ? PhotoViewHeroAttributes(tag: widget.heroTag!)
          : null,
      minScale: PhotoViewComputedScale.contained,
      maxScale: PhotoViewComputedScale.covered * 3,
      backgroundDecoration: const BoxDecoration(color: Colors.black),
      scaleStateChangedCallback: (state) {
        final zoomed = state != PhotoViewScaleState.initial;
        if (zoomed != _isZoomed) {
          setState(() => _isZoomed = zoomed);
        }
      },
      loadingBuilder: (context, event) => Center(
        child: CircularProgressIndicator(
          value: event == null
              ? null
              : event.cumulativeBytesLoaded / (event.expectedTotalBytes ?? 1),
          color: Colors.white,
        ),
      ),
      errorBuilder: (context, error, stackTrace) =>
          _buildErrorWidget(context),
    );
  }

  Widget _buildErrorWidget(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.broken_image_outlined,
              size: 64,
              color: Colors.white70,
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.photoLoadFailed,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
