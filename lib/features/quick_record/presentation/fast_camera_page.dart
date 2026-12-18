import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' hide XFile;

import 'package:glow_app/core/l10n/app_locales.dart';
import 'package:glow_app/core/services/app_system_channel.dart';
import 'package:glow_app/core/services/camera_cache_service.dart';
import 'package:glow_app/core/services/preferences_service.dart';
import 'package:glow_app/core/theme/glow_tokens.dart';
import 'package:glow_app/core/utils/date_utils.dart';
import 'package:glow_app/core/utils/meal_utils.dart';
import 'package:glow_app/core/utils/number_format.dart';
import 'package:glow_app/core/widgets/glow_pressable.dart';

/// 内置极速相机支持的记录模式
enum FastCameraMode { meal, exercise }

/// 内置相机的返回结果
sealed class FastCameraOutcome {
  const FastCameraOutcome();
}

/// 拍到或从相册选到了照片（直接带临时文件返回，主界面乐观保存、不等待压缩）
class FastCapturePhotoOutcome extends FastCameraOutcome {
  final File file;
  final FastCameraMode mode;
  final MealType mealType;
  final DateTime date;
  final bool fromCamera;

  const FastCapturePhotoOutcome({
    required this.file,
    required this.mode,
    required this.mealType,
    required this.date,
    required this.fromCamera,
  });
}

/// 用户在相机里选择切到补录面板（文字补记 / 手动调参数）
class FastCameraOpenSheetOutcome extends FastCameraOutcome {
  final FastCameraMode mode;
  final MealType mealType;
  final DateTime date;

  const FastCameraOpenSheetOutcome({
    required this.mode,
    required this.mealType,
    required this.date,
  });
}

/// 运动模式下在相机里点一键无图打卡
class FastCameraExerciseCheckInOutcome extends FastCameraOutcome {
  final DateTime date;

  const FastCameraExerciseCheckInOutcome({required this.date});
}

/// 打开内置极速相机
Future<FastCameraOutcome?> openFastCamera(
  BuildContext context, {
  FastCameraMode initialMode = FastCameraMode.meal,
  MealType? initialMealType,
  DateTime? initialDate,
  bool lockMode = false,
}) {
  return Navigator.of(context).push<FastCameraOutcome>(
    PageRouteBuilder<FastCameraOutcome>(
      opaque: true,
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 160),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (_, __, ___) => FastCameraPage(
        initialMode: initialMode,
        initialMealType: initialMealType,
        initialDate: initialDate,
        lockMode: lockMode,
      ),
      transitionsBuilder: (_, animation, __, child) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// 内置极速相机页：无系统确认页、快门即记录
class FastCameraPage extends StatefulWidget {
  final FastCameraMode initialMode;
  final MealType? initialMealType;
  final DateTime? initialDate;
  final bool lockMode;

  const FastCameraPage({
    super.key,
    this.initialMode = FastCameraMode.meal,
    this.initialMealType,
    this.initialDate,
    this.lockMode = false,
  });

  @override
  State<FastCameraPage> createState() => _FastCameraPageState();
}

class _FastCameraPageState extends State<FastCameraPage>
    with WidgetsBindingObserver {
  final ImagePicker _picker = ImagePicker();

  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;

  bool _initializing = true;
  bool _unavailable = false;

  /// 上次初始化失败是「权限没给」：和「设备没有相机 / 相机被占用」
  /// 分开，前者要给用户一条去系统设置的路，而不是说相机坏了。
  bool _permissionDenied = false;
  bool _capturing = false;
  bool _flashSupported = false;
  bool _showShutterFlash = false;
  FlashMode _flashMode = FlashMode.auto;

  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _zoom = 1.0;
  double _scaleStartZoom = 1.0;
  double _singleDragDy = 0.0;
  double _dragOffsetY = 0.0;
  bool _showZoomBadge = false;
  Timer? _zoomBadgeTimer;

  late FastCameraMode _mode;
  late MealType _mealType;
  late DateTime _date;

  // 点击对焦环状态
  Offset? _focusRingOffset;
  Timer? _focusRingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mode = widget.initialMode;
    _date = widget.initialDate ?? DateTime.now();
    _mealType = widget.initialMealType ?? MealUtils.getCurrentMealType();
    _maybeShowRationaleThenInit();
  }

  /// 首次进入内置相机前先说明用途，再触发系统授权弹窗。
  ///
  /// 直接把用户丢给系统权限框，拒绝后想再开就要去系统设置里找，
  /// 很多人到这里就放弃了。先讲清「只拍餐食/运动照片、不上传」
  /// 再继续，授权率更高，也符合隐私最小化的预期。
  Future<void> _maybeShowRationaleThenInit() async {
    if (kIsWeb) {
      await _initCamera();
      return;
    }
    final prefs = PreferencesService.instance;
    await prefs.init();
    if (!mounted) return;
    if (!prefs.isCameraRationaleShown()) {
      final proceed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.photo_camera_outlined),
          title: Text(ctx.l10n.cameraRationaleTitle),
          content: Text(ctx.l10n.cameraRationaleBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(ctx.l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(ctx.l10n.settingsContinue),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (proceed != true) {
        Navigator.of(context).maybePop();
        return;
      }
      await prefs.markCameraRationaleShown();
      if (!mounted) return;
    }
    await _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusRingTimer?.cancel();
    _zoomBadgeTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (kIsWeb || _unavailable) return;

    if (state == AppLifecycleState.inactive) {
      _controller = null;
      controller?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && mounted) {
        _initCamera(preferredIndex: _cameraIndex);
      }
    }
  }

  Future<void> _initCamera({int? preferredIndex}) async {
    if (kIsWeb) {
      if (mounted) {
        setState(() {
          _initializing = false;
          _unavailable = true;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _initializing = true;
        _unavailable = false;
        _permissionDenied = false;
      });
    }

    try {
      final cameras = _cameras.isNotEmpty
          ? _cameras
          : await CameraCacheService.instance.getCameras();
      if (!mounted) return;

      if (cameras.isEmpty) {
        setState(() {
          _initializing = false;
          _unavailable = true;
        });
        return;
      }

      _cameras = cameras;
      if (preferredIndex != null &&
          preferredIndex >= 0 &&
          preferredIndex < cameras.length) {
        _cameraIndex = preferredIndex;
      } else {
        final backIndex = cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
        );
        _cameraIndex = backIndex >= 0 ? backIndex : 0;
      }

      final previous = _controller;
      _controller = null;
      await previous?.dispose();

      // 严禁开启音频：只拍照不录像，绝不申请或触发麦克风
      final controller = CameraController(
        cameras[_cameraIndex],
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      bool flashOk = true;
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {
        flashOk = false;
      }

      double minZoom = 1.0;
      double maxZoom = 1.0;
      try {
        minZoom = await controller.getMinZoomLevel();
        maxZoom = await controller.getMaxZoomLevel();
      } catch (_) {}

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _initializing = false;
        _unavailable = false;
        _flashSupported = flashOk;
        _minZoom = minZoom;
        _maxZoom = maxZoom;
        _zoom = 1.0.clamp(minZoom, maxZoom);
      });
    } catch (e) {
      if (!mounted) return;
      // camera 插件的错误码（Android/iOS 一致）：
      // CameraAccessDenied = 用户拒绝了相机权限；CameraAccessRestricted /
      // CameraAccess = 系统层面禁用了访问；其余才是「相机不可用」。
      final denied = e is CameraException &&
          (e.code == 'CameraAccessDenied' ||
              e.code == 'CameraAccessRestricted' ||
              e.code == 'CameraAccess');
      setState(() {
        _initializing = false;
        _unavailable = true;
        _permissionDenied = denied;
      });
    }
  }

  Future<void> _openSystemSettings() async {
    final opened = await AppSystemChannel.openAppSettings();
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.commonPhotoPermissionDenied),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _flipCamera() async {
    if (_cameras.length < 2 || _capturing) return;
    HapticFeedback.selectionClick();
    final nextIndex = (_cameraIndex + 1) % _cameras.length;
    await _initCamera(preferredIndex: nextIndex);
  }

  Future<void> _cycleFlash() async {
    final controller = _controller;
    if (controller == null || !_flashSupported || _capturing) return;
    HapticFeedback.selectionClick();
    final next = switch (_flashMode) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.auto,
    };
    try {
      await controller.setFlashMode(next);
      if (mounted) {
        setState(() => _flashMode = next);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _flashSupported = false);
      }
    }
  }

  Future<void> _setZoom(double target) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final clamped = target.clamp(_minZoom, _maxZoom).toDouble();
    try {
      await controller.setZoomLevel(clamped);
      if (mounted) {
        _zoomBadgeTimer?.cancel();
        setState(() {
          _zoom = clamped;
          _showZoomBadge = true;
        });
        _zoomBadgeTimer = Timer(const Duration(milliseconds: 900), () {
          if (mounted) setState(() => _showZoomBadge = false);
        });
      }
    } catch (_) {}
  }

  Future<void> _onTapFocus(
    TapDownDetails details,
    BoxConstraints constraints,
  ) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (constraints.maxWidth <= 0 || constraints.maxHeight <= 0) return;

    final dx =
        (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final dy =
        (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);

    setState(() {
      _focusRingOffset = details.localPosition;
    });
    _focusRingTimer?.cancel();
    _focusRingTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        setState(() => _focusRingOffset = null);
      }
    });

    try {
      if (controller.value.focusPointSupported) {
        await controller.setFocusPoint(Offset(dx, dy));
      }
      if (controller.value.exposurePointSupported) {
        await controller.setExposurePoint(Offset(dx, dy));
      }
    } catch (_) {
      // 部分机型不支持手动测光/对焦点，静默忽略
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (_capturing ||
        controller == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture) {
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _capturing = true;
      _showShutterFlash = true;
    });

    Future<void>.delayed(const Duration(milliseconds: 90), () {
      if (mounted) {
        setState(() => _showShutterFlash = false);
      }
    });

    try {
      final XFile shot = await controller.takePicture();
      if (!mounted) return;
      Navigator.of(context).pop(
        FastCapturePhotoOutcome(
          file: File(shot.path),
          mode: _mode,
          mealType: _mealType,
          date: _date,
          fromCamera: true,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _capturing = false;
          _showShutterFlash = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.commonPhotoNotObtained),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _pickFromSource(ImageSource source) async {
    if (_capturing) return;
    HapticFeedback.selectionClick();
    setState(() => _capturing = true);
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (!mounted) return;
      if (picked == null) {
        setState(() => _capturing = false);
        return;
      }
      Navigator.of(context).pop(
        FastCapturePhotoOutcome(
          file: File(picked.path),
          mode: _mode,
          mealType: _mealType,
          date: _date,
          fromCamera: source == ImageSource.camera,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _capturing = false);
        // 系统相机 / 相册打不开（权限被拒、没有可用相机）时
        // 以前是静默无反应，用户只看到按钮闪一下。
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.commonPhotoNotObtained),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openFallbackSheet() {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(
      FastCameraOpenSheetOutcome(
        mode: _mode,
        mealType: _mealType,
        date: _date,
      ),
    );
  }

  void _quickExerciseCheckIn() {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(
      FastCameraExerciseCheckInOutcome(date: _date),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. 全屏沉浸取景区域（或不可用回退界面）
            _buildViewfinder(),

            // 2. 快门瞬闪遮罩
            if (_showShutterFlash)
              IgnorePointer(
                child: Container(
                  color: Colors.white.withValues(alpha: 0.45),
                ),
              ),

            // 3. 顶部工具栏
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _buildTopBar(context),
            ),

            // 4. 底部拇指操作区
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildBottomControls(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewfinder() {
    final controller = _controller;
    if (_unavailable) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) > 550 && !_capturing) {
            Navigator.of(context).maybePop();
          }
        },
        child: _buildUnavailableFallback(),
      );
    }
    if (_initializing || controller == null || !controller.value.isInitialized) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation(GlowColors.coral),
          ),
        ),
      );
    }

    final rawRatio = controller.value.previewSize != null &&
            controller.value.previewSize!.height > 0
        ? controller.value.aspectRatio
        : (16 / 9);

    return LayoutBuilder(
      builder: (context, constraints) {
        final previewW = constraints.maxWidth > 0 ? constraints.maxWidth : 360.0;
        final previewH = previewW * rawRatio;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _onTapFocus(d, constraints),
          onScaleStart: (details) {
            _scaleStartZoom = _zoom;
            _singleDragDy = 0.0;
          },
          onScaleUpdate: (details) {
            if (details.pointerCount >= 2 && _maxZoom > _minZoom) {
              if (_dragOffsetY != 0) setState(() => _dragOffsetY = 0.0);
              _setZoom(_scaleStartZoom * details.scale);
            } else if (details.pointerCount == 1) {
              _singleDragDy += details.focalPointDelta.dy;
              final nextOffset = _singleDragDy.clamp(0.0, 120.0);
              if ((nextOffset - _dragOffsetY).abs() >= 1.5) {
                setState(() => _dragOffsetY = nextOffset);
              }
            }
          },
          onScaleEnd: (details) {
            final vy = details.velocity.pixelsPerSecond.dy;
            final shouldPop = (_singleDragDy > 110 || vy > 550) && !_capturing;
            _singleDragDy = 0.0;
            if (shouldPop) {
              Navigator.of(context).maybePop();
            } else if (_dragOffsetY != 0) {
              setState(() => _dragOffsetY = 0.0);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 铺满屏幕的沉浸取景预览（下滑关闭时带轻柔跟手位移）
              AnimatedContainer(
                duration: _dragOffsetY == 0
                    ? const Duration(milliseconds: 180)
                    : Duration.zero,
                curve: Curves.easeOutCubic,
                transform: Matrix4.translationValues(0, _dragOffsetY * 0.35, 0),
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: previewW,
                    height: previewH,
                    child: CameraPreview(controller),
                  ),
                ),
              ),
              if (_showZoomBadge)
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 68,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${_zoom.toStringAsFixed(1)}×',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (_focusRingOffset != null)
                Positioned(
                  left: _focusRingOffset!.dx - 28,
                  top: _focusRingOffset!.dy - 28,
                  child: IgnorePointer(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: GlowColors.coral,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUnavailableFallback() {
    final l10n = context.l10n;
    // 权限被拒和「相机不可用」是两件事：
    // 前者用户自己一条开关就能解决，后者解决不了但还能用相册/文字。
    // 以前把所有失败都说成「Camera unavailable on this device」，
    // 拒绝过权限的用户会以为手机坏了。
    final denied = _permissionDenied;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                denied
                    ? Icons.no_photography_outlined
                    : Icons.camera_alt_outlined,
                color: Colors.white70,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              denied ? l10n.cameraPermissionOff : l10n.cameraUnavailable,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              denied
                  ? l10n.cameraPermissionOffBody
                  : l10n.cameraUnavailableBody,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (denied) ...[
                  // 权限被拒时「写下来」是主操作：不逼用户进系统设置，
                  // 一笔记账照常完成。
                  FilledButton.icon(
                    onPressed: _openFallbackSheet,
                    style: FilledButton.styleFrom(
                      backgroundColor: GlowColors.coralText,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: Text(l10n.recordTextMode),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openSystemSettings,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: Text(l10n.commonOpenSettings),
                  ),
                ] else ...[
                  FilledButton.icon(
                    onPressed: _capturing
                        ? null
                        : () => _pickFromSource(ImageSource.camera),
                    style: FilledButton.styleFrom(
                      backgroundColor: GlowColors.coralText,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: Text(l10n.cameraUseSystem),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openFallbackSheet,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: Text(l10n.recordTextMode),
                  ),
                ],
                if (!kIsWeb)
                  TextButton.icon(
                    onPressed: _initializing ? null : () => _initCamera(),
                    style: TextButton.styleFrom(foregroundColor: Colors.white70),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n.cameraRetry),
                  ),
              ],
            ),
            // 给底部控制区留出视觉重心空间
            const SizedBox(height: 120),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final l10n = context.l10n;
    final flashIcon = switch (_flashMode) {
      FlashMode.always => Icons.flash_on_rounded,
      FlashMode.off => Icons.flash_off_rounded,
      _ => Icons.flash_auto_rounded,
    };

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.55),
            Colors.transparent,
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Row(
                children: [
                  _RoundTranslucentButton(
                    icon: Icons.close_rounded,
                    semanticLabel: l10n.recordCloseSheet,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  if (_flashSupported && !_unavailable) ...[
                    _RoundTranslucentButton(
                      icon: flashIcon,
                      semanticLabel: l10n.cameraFlash,
                      onTap: _cycleFlash,
                    ),
                    const SizedBox(width: 10),
                  ],
                  if (_cameras.length > 1 && !_unavailable)
                    _RoundTranslucentButton(
                      icon: Icons.cameraswitch_outlined,
                      semanticLabel: l10n.cameraFlip,
                      onTap: _flipCamera,
                    ),
                ],
              ),
              if (AppDateUtils.dateToString(_date) != AppDateUtils.today)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Text(
                    AppRelativeDate.shortLabel(_date),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomControls(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.85),
            Colors.black.withValues(alpha: 0.45),
            Colors.transparent,
          ],
          stops: const [0.0, 0.7, 1.0],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 快捷焦段（1× / 2×），仅支持变焦时展示
              if (!_unavailable && _maxZoom >= 2.0) ...[
                _buildZoomPills(),
                const SizedBox(height: 10),
              ],

              // 模式切换（饮食 / 运动）
              if (!widget.lockMode) ...[
                _buildModeSwitcher(l10n.moduleMeal, l10n.moduleExercise),
                const SizedBox(height: 12),
              ],

              // 饮食模式下：5 餐别一键切换（已按当前时间预选）
              if (_mode == FastCameraMode.meal) ...[
                _buildMealTypeChips(),
                const SizedBox(height: 18),
              ] else
                const SizedBox(height: 8),

              // 快门一排：相册 | 珊瑚大快门 | 文字补记 / 无图运动打卡
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _RoundTranslucentButton(
                    icon: Icons.photo_library_outlined,
                    semanticLabel: l10n.recordGallery,
                    size: 50,
                    onTap: _capturing
                        ? null
                        : () => _pickFromSource(ImageSource.gallery),
                  ),
                  _ShutterButton(
                    busy: _capturing,
                    enabled: !_unavailable && !_initializing,
                    semanticLabel: l10n.recordCapture,
                    onTap: _unavailable
                        ? (_permissionDenied
                            ? _openSystemSettings
                            : () => _pickFromSource(ImageSource.camera))
                        : _capture,
                  ),
                  if (_mode == FastCameraMode.meal)
                    // 不可用态里降级页已有「写下来」主按钮，
                    // 底部再放一个同名入口就是重复。
                    if (!_unavailable)
                      _RoundTranslucentButton(
                        icon: Icons.edit_note_rounded,
                        semanticLabel: l10n.recordTextMode,
                        size: 50,
                        onTap: _capturing ? null : _openFallbackSheet,
                      )
                    else
                      const SizedBox(width: 50)
                  else
                    _RoundTranslucentButton(
                      icon: Icons.check_rounded,
                      semanticLabel: l10n.exerciseCheckIn,
                      size: 50,
                      tint: GlowColors.exercise,
                      onTap: _capturing ? null : _quickExerciseCheckIn,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildZoomPills() {
    final isTwoX = _zoom >= 1.6;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomPill(
            label: '1×',
            selected: !isTwoX,
            onTap: () {
              HapticFeedback.selectionClick();
              _setZoom(1.0);
            },
          ),
          _ZoomPill(
            label: '2×',
            selected: isTwoX,
            onTap: () {
              HapticFeedback.selectionClick();
              _setZoom(2.0);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildModeSwitcher(String mealLabel, String exerciseLabel) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeChip(
            label: mealLabel,
            selected: _mode == FastCameraMode.meal,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _mode = FastCameraMode.meal);
            },
          ),
          _ModeChip(
            label: exerciseLabel,
            selected: _mode == FastCameraMode.exercise,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _mode = FastCameraMode.exercise);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMealTypeChips() {
    // 大字号时 5 个等分列 + FittedBox(scaleDown) 会把文字压回原尺寸（等于不跟随字号）。
    // 改为两行 Wrap：放得下时与原来一样一行，放不下自然换行、字号真实放大。
    final largeText = MediaQuery.textScalerOf(context).scale(12) > 16;
    final chipFor = (MealType type) {
      return Semantics(
        button: true,
        selected: _mealType == type,
        label: type.label,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _mealType = type);
        },
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _mealType = type);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(
              vertical: largeText ? 10 : 8,
              horizontal: largeText ? 12 : 4,
            ),
            decoration: BoxDecoration(
              color: _mealType == type
                  ? GlowColors.coralText
                  : Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: largeText
                ? Text(
                    type.label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: _mealType == type
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: Colors.white,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      type.label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _mealType == type
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ),
          ),
        ),
      );
    };

    if (largeText) {
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [for (final type in MealType.values) chipFor(type)],
      );
    }
    return Row(
      children: [
        for (final type in MealType.values)
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                end: type == MealType.values.last ? 0 : 6,
              ),
              child: Center(child: chipFor(type)),
            ),
          ),
      ],
    );
  }
}

class _ZoomPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ZoomPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // 相机取景页是图标为主的界面：不给语义节点，读屏用户不知道可以点缩放
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.24)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? GlowColors.coralSoft : Colors.white70,
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? GlowColors.ink : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundTranslucentButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final double size;
  final Color? tint;

  const _RoundTranslucentButton({
    required this.icon,
    required this.semanticLabel,
    this.onTap,
    this.size = 42,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    return GlowPressable(
      semanticLabel: semanticLabel,
      enabled: onTap != null,
      haptic: false,
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: (tint ?? Colors.black).withValues(alpha: tint != null ? 0.85 : 0.45),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.22),
          ),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.48),
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  final bool busy;
  final bool enabled;
  final String semanticLabel;
  final VoidCallback onTap;

  const _ShutterButton({
    required this.busy,
    required this.enabled,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlowPressable(
      semanticLabel: semanticLabel,
      enabled: !busy,
      pressedScale: 0.93,
      haptic: false,
      onTap: onTap,
      child: Container(
        width: 78,
        height: 78,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: enabled ? GlowColors.coral : Colors.white54,
            width: 4,
          ),
          boxShadow: GlowDecorations.coralGlow(opacity: 0.35),
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: busy
              ? const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation(GlowColors.coral),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
