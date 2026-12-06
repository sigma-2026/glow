import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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

  /// 执行后台任务（使用 compute）
  Future<T> runInBackground<T>({
    required String taskId,
    required String title,
    String? description,
    required Future<T> Function() task,
  }) async {
    final bgTask = createTask(
      id: taskId,
      title: title,
      description: description,
    );

    startTask(taskId);

    try {
      final result = await task();
      completeTask(
        taskId,
        result: result is String ? result : AppLocales.current.taskCompleted,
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

/// 后台任务通知 Widget
class BackgroundTaskNotifier extends StatefulWidget {
  final Widget child;

  const BackgroundTaskNotifier({
    super.key,
    required this.child,
  });

  @override
  State<BackgroundTaskNotifier> createState() => _BackgroundTaskNotifierState();
}

class _BackgroundTaskNotifierState extends State<BackgroundTaskNotifier> {
  late StreamSubscription<BackgroundTask> _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = BackgroundTaskService.instance.taskStream.listen(_onTaskUpdate);
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  void _onTaskUpdate(BackgroundTask task) {
    if (!mounted) return;

    // 任务完成时显示通知
    if (task.status == TaskStatus.completed) {
      _showCompletionSnackBar(task);
    } else if (task.status == TaskStatus.failed) {
      _showErrorSnackBar(task);
    }
  }

  void _showCompletionSnackBar(BackgroundTask task) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (task.result != null)
                    Text(
                      task.result!,
                      style: const TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.green.shade700,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: AppLocales.current.taskView,
          textColor: Colors.white,
          onPressed: () {
            // 可以在这里添加查看详情的逻辑
          },
        ),
      ),
    );
  }

  void _showErrorSnackBar(BackgroundTask task) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocales.current.taskFailed(task.title),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (task.error != null)
                    Text(
                      task.error!,
                      style: const TextStyle(fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

/// 后台任务指示器 - 显示在 AppBar 或其他位置
class BackgroundTaskIndicator extends StatelessWidget {
  final VoidCallback? onTap;

  const BackgroundTaskIndicator({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BackgroundTaskService.instance,
      builder: (context, _) {
        final runningTasks = BackgroundTaskService.instance.runningTasks;

        if (runningTasks.isEmpty) {
          return const SizedBox.shrink();
        }

        return GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  AppLocales.current
                      .taskRunningCount(runningTasks.length),
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
