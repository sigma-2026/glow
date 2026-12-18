part of '../pages/settings_page.dart';

/// 脉冲心形动画 - 带烟花彩蛋（高性能版）
class _PulsingHeart extends StatefulWidget {
  final ColorScheme colorScheme;

  const _PulsingHeart({required this.colorScheme});

  @override
  State<_PulsingHeart> createState() => _PulsingHeartState();
}

class _PulsingHeartState extends State<_PulsingHeart>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _scaleAnimation;
  
  // 烟花相关 - 使用 OverlayEntry 避免重建整个组件树
  final List<OverlayEntry> _overlayEntries = [];
  final Random _random = Random();
  int _tapCount = 0;
  DateTime? _lastTapTime;
  
  // 扩展的 emoji 列表 - 更多种类
  static const List<String> _emojis = [
    // 爱心系列
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💖', 
    '💗', '💓', '💕', '💞', '💝', '💘', '❣️', '💟', '♥️',
    // 星星闪光
    '✨', '⭐', '🌟', '💫', '⚡', '🔥', '💥', '💢', '💦', '💨',
    // 庆祝
    '🎉', '🎊', '🎈', '🎁', '🎀', '🎇', '🎆', '🪅', '🎏', '🎐',
    // 自然
    '🌈', '🦋', '🐝', '🐞', '🌸', '🌺', '🌻', '🌷', '🌹', '💐',
    '🍀', '🌿', '🍃', '🍂', '🍁', '🌾', '☘️', '🪻', '🪷', '🌼',
    // 水果
    '🍎', '🍊', '🍋', '🍇', '🍓', '🍒', '🍑', '🥭', '🍍', '🥝',
    '🫐', '🍈', '🍉', '🍌', '🥥', '🍏', '🍐', '🫒',
    // 甜点
    '🍰', '🎂', '🧁', '🍩', '🍪', '🍫', '🍬', '🍭', '🍮', '🍯',
    // 动物
    '🐱', '🐶', '🐰', '🐻', '🐼', '🦊', '🦁', '🐯', '🦄', '🐸',
    '🐥', '🐣', '🦔', '🐿️', '🦜', '🦩', '🦚', '🐳', '🐬', '🦈',
    // 表情
    '😊', '🥰', '😍', '🤩', '😘', '😻', '💀', '👻', '👽', '🤖',
    // 天气
    '☀️', '🌙', '⭐', '🌤️', '🌧️', '❄️', '🌊', '🔮', '🪐', '🌍',
    // 其他可爱物品
    '🎵', '🎶', '🎤', '🎸', '🎹', '🥁', '🎨', '🖼️', '🎭', '🎪',
    '💎', '💍', '👑', '🏆', '🥇', '🎖️', '🏅', '🎗️', '🧸', '🪆',
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 1.1,
    ).animate(CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.value = 0;
      }
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    // 清理所有 overlay
    for (final entry in _overlayEntries) {
      entry.remove();
    }
    _overlayEntries.clear();
    super.dispose();
  }
  
  void _onTap() {
    final now = DateTime.now();
    
    // 检测快速点击（500ms 内）
    if (_lastTapTime != null && now.difference(_lastTapTime!).inMilliseconds < 500) {
      _tapCount++;
    } else {
      _tapCount = 1;
    }
    _lastTapTime = now;
    
    // 快速点击 3 次触发烟花
    if (_tapCount >= 3) {
      _triggerFireworks();
      _tapCount = 0;
    }
    
    HapticFeedback.lightImpact();
  }
  
  void _triggerFireworks() {
    HapticFeedback.heavyImpact();
    
    // 获取当前位置
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final position = box.localToGlobal(Offset(box.size.width / 2, box.size.height / 2));
    
    // 一次性生成所有粒子数据（减少 setState 调用）
    final particleCount = 12 + _random.nextInt(8);
    
    for (int i = 0; i < particleCount; i++) {
      // 错开启动时间但不使用 Future.delayed
      Future.microtask(() {
        if (!mounted) return;
        _createParticleOverlay(position, i * 15);
      });
    }
  }
  
  void _createParticleOverlay(Offset center, int delayMs) {
    final emoji = _emojis[_random.nextInt(_emojis.length)];
    final angle = _random.nextDouble() * 2 * pi;
    final distance = 60 + _random.nextDouble() * 80;
    final duration = 600 + _random.nextInt(300);
    final startScale = 0.6 + _random.nextDouble() * 0.4;
    
    late OverlayEntry entry;
    
    entry = OverlayEntry(
      builder: (context) => _ParticleWidget(
        emoji: emoji,
        center: center,
        angle: angle,
        distance: distance,
        duration: duration,
        delayMs: delayMs,
        startScale: startScale,
        onComplete: () {
          entry.remove();
          _overlayEntries.remove(entry);
        },
      ),
    );
    
    _overlayEntries.add(entry);
    Overlay.of(context).insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      height: 100,
      child: Center(
        child: GestureDetector(
          onTap: _onTap,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: widget.colorScheme.primaryContainer.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.favorite_rounded,
                size: 32,
                color: widget.colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 单个粒子 Widget - 独立动画控制器，性能更好
class _ParticleWidget extends StatefulWidget {
  final String emoji;
  final Offset center;
  final double angle;
  final double distance;
  final int duration;
  final int delayMs;
  final double startScale;
  final VoidCallback onComplete;

  const _ParticleWidget({
    required this.emoji,
    required this.center,
    required this.angle,
    required this.distance,
    required this.duration,
    required this.delayMs,
    required this.startScale,
    required this.onComplete,
  });

  @override
  State<_ParticleWidget> createState() => _ParticleWidgetState();
}

class _ParticleWidgetState extends State<_ParticleWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.duration),
    );
    
    // 延迟启动
    if (widget.delayMs > 0) {
      Future.delayed(Duration(milliseconds: widget.delayMs), _start);
    } else {
      _start();
    }
  }
  
  void _start() {
    if (!mounted) return;
    setState(() => _started = true);
    _controller.forward().then((_) {
      if (mounted) {
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return const SizedBox.shrink();
    
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        
        // 使用更简单的缓动函数
        final easeOut = 1 - (1 - t) * (1 - t);
        
        // 位置
        final dx = cos(widget.angle) * widget.distance * easeOut;
        final dy = sin(widget.angle) * widget.distance * easeOut - 30 * easeOut;
        
        // 缩放和透明度
        final scale = widget.startScale * (t < 0.3 ? 1 + t : 1.3 - t * 0.8);
        final opacity = (1 - t * t).clamp(0.0, 1.0);
        
        return Positioned(
          left: widget.center.dx + dx - 14,
          top: widget.center.dy + dy - 14,
          child: IgnorePointer(
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: child,
              ),
            ),
          ),
        );
      },
      child: Text(
        widget.emoji,
        style: const TextStyle(fontSize: 24),
      ),
    );
  }
}
