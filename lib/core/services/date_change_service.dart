import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glow_app/core/utils/date_utils.dart';

/// 日期变化服务
/// 
/// 用于检测日期变化（跨过午夜）并自动刷新数据
/// 解决问题：用户在 23:59 使用 app，跨过午夜后需要手动重启才能看到新一天的状态
class DateChangeService with WidgetsBindingObserver {
  static final DateChangeService _instance = DateChangeService._internal();
  static DateChangeService get instance => _instance;
  
  DateChangeService._internal();
  
  /// 上次记录的日期
  String _lastKnownDate = AppDateUtils.today;
  
  /// 定时器（每分钟检查一次）
  Timer? _timer;
  
  /// 对齐到整分钟的一次性延迟定时器
  Timer? _alignTimer;
  
  /// 日期变化回调
  VoidCallback? _onDateChanged;
  bool _initialized = false;

  /// 初始化服务（幂等，防止重复注册 lifecycle observer）
  void initialize({
    required VoidCallback onDateChanged,
  }) {
    _onDateChanged = onDateChanged;
    _lastKnownDate = AppDateUtils.today;

    if (!_initialized) {
      WidgetsBinding.instance.addObserver(this);
      _initialized = true;
    }

    // 启动定时检查
    _startTimer();
  }

  /// 释放服务
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _alignTimer?.cancel();
    _alignTimer = null;
    if (_initialized) {
      WidgetsBinding.instance.removeObserver(this);
      _initialized = false;
    }
  }
  
  /// 启动定时器
  void _startTimer() {
    _timer?.cancel();
    _alignTimer?.cancel();
    
    // 计算到下一分钟的时间
    final now = DateTime.now();
    final secondsToNextMinute = 60 - now.second;
    
    // 先等待到下一分钟整点（保存引用，避免重复调用产生孤儿定时器）
    _alignTimer = Timer(Duration(seconds: secondsToNextMinute), () {
      _alignTimer = null;
      _checkDateChange();
      // 然后每分钟检查一次
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(minutes: 1), (_) {
        _checkDateChange();
      });
    });
  }
  
  /// 检查日期是否变化
  void _checkDateChange() {
    final currentDate = AppDateUtils.today;
    if (currentDate != _lastKnownDate) {
      _lastKnownDate = currentDate;
      _onDateChanged?.call();
    }
  }
  
  /// 应用恢复到前台时检查
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 应用从后台恢复时检查日期变化
      _checkDateChange();
      // 重新启动定时器（后台时可能被暂停）
      _startTimer();
    }
  }
  
  /// 手动触发日期检查（可从外部调用）
  void checkAndRefresh() {
    _checkDateChange();
  }
  
  /// 获取当前跟踪的日期
  String get trackedDate => _lastKnownDate;
}

/// 当前日期 Provider（会在日期变化时自动更新）
final currentDateProvider = StateProvider<String>((ref) {
  return AppDateUtils.today;
});

/// 日期变化事件 Provider（用于触发刷新）
final dateChangeEventProvider = StateProvider<int>((ref) => 0);
