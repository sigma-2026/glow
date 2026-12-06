/// 体重记录的来源。
///
/// 这个字段只有一个用途：区分「用户在 Glow 里亲手记的」和
/// 「从系统健康平台同步进来的」，从而让同步逻辑知道哪些记录可以安全覆盖。
///
/// 硬约束（改动前务必读）：
/// - 用户手动记的记录永远优先。同步绝不会覆盖 [manual] 记录，
///   哪怕健康平台里的数字更「新」—— 用户亲手填的就是事实。
/// - 删掉一条同步记录不会删掉健康平台里的数据，只是不再显示；
///   下次同步如果那条样本还在，它会被重新写回来。这是刻意的取舍：
///   在「用户明确删掉」和「自动同步」之间，选让用户能立刻清掉视图。
enum WeightSource {
  /// 用户在 App 内录入（默认，历史数据全部是这一类）
  manual,

  /// 从 Android Health Connect 读取（只读同步）
  healthConnect,

  /// 从其他健康平台读取（iOS HealthKit 预留，当前未启用）
  healthKit;

  /// 数据库存字符串而不是枚举序号：以后调整枚举顺序不会污染旧数据
  static WeightSource fromDb(String? value) {
    if (value == null || value.isEmpty) return WeightSource.manual;
    return WeightSource.values.firstWhere(
      (s) => s.name == value,
      orElse: () => WeightSource.manual,
    );
  }

  String get dbValue => name;

  /// 是否是同步进来的（非用户手动录入）
  bool get isSynced => this != WeightSource.manual;
}
