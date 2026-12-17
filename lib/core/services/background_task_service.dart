import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:glow_app/core/l10n/app_locales.dart';

/// 后台任务状态
enum TaskStatus {
  pending,
  running,
  completed,
  failed,
}

/// 后台任务
class BackgroundTask {
  final String id;
  final String title;
  final String? description;
  TaskStatus status;
  double progress;
  String? result;
  String? error;
  final DateTime createdAt;
  DateTime? completedAt;

  BackgroundTask({
    required this.id,
    required this.title,
    this.description,
    this.status = TaskStatus.pending,
    this.progress = 0.0,
    this.result,
    this.error,
    DateTime? createdAt,
    this.completedAt,
  }) : createdAt = createdAt ?? DateTime.now();

  BackgroundTask copyWith({
    TaskStatus? status,
    double? progress,
    String? result,
    String? error,
    DateTime? completedAt,
  }) {
    return BackgroundTask(
      id: id,
      title: title,
      description: description,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      result: result ?? this.result,
      error: error ?? this.error,
      createdAt: createdAt,
      completedAt: completedAt ?? this.completedAt,
    );
  }
}

/// 后台任务服务 - 管理后台任务的执行和通知
class BackgroundTaskService extends ChangeNotifier {
  BackgroundTaskService._();

  static final BackgroundTaskService instance = BackgroundTaskService._();

  final Map<String, BackgroundTask> _tasks = {};
  final _taskStreamController = StreamController<BackgroundTask>.broadcast();

  /// 任务更新流
  Stream<BackgroundTask> get taskStream => _taskStreamController.stream;

  /// 获取所有任务
  List<BackgroundTask> get allTasks => _tasks.values.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// 获取运行中的任务
  List<BackgroundTask> get runningTasks =>
      allTasks.where((t) => t.status == TaskStatus.running).toList();

  /// 获取已完成的任务（最近的）
  List<BackgroundTask> get recentCompletedTasks => allTasks
      .where((t) =>
          t.status == TaskStatus.completed || t.status == TaskStatus.failed)
      .take(5)
      .toList();

  /// 是否有运行中的任务
  bool get hasRunningTasks => runningTasks.isNotEmpty;

  /// 创建新任务
  BackgroundTask createTask({
    required String id,
    required String title,
    String? description,
  }) {
    final task = BackgroundTask(
      id: id,
      title: title,
      description: description,
      status: TaskStatus.pending,
    );
    _tasks[id] = task;
    notifyListeners();
    return task;
  }

  /// 更新任务状态
  void updateTask(
    String id, {
    TaskStatus? status,
    double? progress,
    String? result,
    String? error,
  }) {
    final task = _tasks[id];
    if (task == null) return;

    final updatedTask = task.copyWith(
      status: status,
      progress: progress,
      result: result,
      error: error,
      completedAt: (status == TaskStatus.completed || status == TaskStatus.failed)
          ? DateTime.now()
          : null,
    );

    _tasks[id] = updatedTask;
    if (!_taskStreamController.isClosed) {
      _taskStreamController.add(updatedTask);
    }
    notifyListeners();
  }

  /// 标记任务开始
  void startTask(String id) {
    updateTask(id, status: TaskStatus.running, progress: 0.0);
  }

  /// 标记任务完成
  void completeTask(String id, {String? result}) {
    updateTask(
      id,
      status: TaskStatus.completed,
      progress: 1.0,
      result: result,
    );
  }

  /// 标记任务失败
  void failTask(String id, {String? error}) {
    updateTask(id, status: TaskStatus.failed, error: error);
  }

  /// 移除任务
  void removeTask(String id) {
    _tasks.remove(id);
    notifyListeners();
  }

  /// 清除已完成的任务
  void clearCompletedTasks() {
    _tasks.removeWhere(
        (_, t) => t.status == TaskStatus.completed || t.status == TaskStatus.failed);
    notifyListeners();
  }

  /// 执行异步任务并管理任务状态流转
  Future<T> runInBackground<T>({
    required String taskId,
    required String title,
    required Future<T> Function() task,
    String? description,
  }) async {
    createTask(
      id: taskId,
      title: title,
      description: description,
    );

    startTask(taskId);

    try {
      final result = await task();
      completeTask(
        taskId,
        result: AppLocales.current.taskCompleted,
      );
      return result;
    } catch (e) {
      failTask(taskId, error: e.toString());
      rethrow;
    }
  }

  @override
  void dispose() {
    _taskStreamController.close();
    super.dispose();
  }
}
