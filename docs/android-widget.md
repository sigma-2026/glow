# Android 桌面小组件

设计稿在 ardot（画板「桌面小组件 设计板」），实现全部在原生 Kotlin +
RemoteViews 里。小组件**不经过 Flutter 渲染**，也不新增任何依赖。

## 文件分布

| 位置 | 作用 |
|---|---|
| `lib/core/services/widget_bridge.dart` | App 侧唯一入口：数据变了就通知原生重画 |
| `android/app/src/main/kotlin/com/glow/app/widget/WidgetData.kt` | 直接读 Flutter 的 `glow_health.db`，聚合今日数据与植物状态 |
| `.../widget/WidgetStrings.kt` | 17 种语言文案，逐条对齐 `lib/l10n/app_*.arb` |
| `.../widget/WidgetRenderer.kt` | 按尺寸挑布局并绑定数据 |
| `.../widget/GlowWidgetProvider.kt` | AppWidgetProvider：onUpdate / 尺寸变化 / 重画全部 |
| `.../WidgetPreviewActivity.kt` | 开发预览（不导出，只能 adb 启动） |
| `android/app/src/main/res/layout/glow_widget_*.xml` | 五种尺寸的布局 |
| `.../res/drawable/plant_<species>_<stage>.xml` | 由 `assets/plants/*.svg` 转换来的 VectorDrawable |
| `.../res/xml/glow_widget_info.xml` | 尺寸契约与预览布局 |

## 数据为什么由原生直读数据库

小组件必须在本 App 从未启动、或设备刚重启时也能显示正确数据。
若改成「Flutter 写快照、原生读快照」，那些时刻快照是空的，
用户看到的是空白小组件。所以原生直接读同一个 SQLite，只读不写。

代价：聚合逻辑在 Dart 与 Kotlin 各有一份。两份都很短，且口径写在
`WidgetData.kt` 顶部注释里；改口径时两边要一起改。

## RemoteViews 的硬限制（踩过的坑，改布局前必读）

1. **只能用白名单视图**。`Space` 和裸 `View` 不在白名单里，inflate 直接崩。
   占位一律用零尺寸 `LinearLayout`。
2. **只能调用远程可调用（@RemotableViewMethod）的方法**。
   `setProgressDrawable` 看着像 setter，实际抛 `ActionException`。
   需要换颜色就放两条预置好的控件切换可见性（见 `plant_progress_done`）。
3. **给当前布局里不存在的 id 排任何动作都会抛异常**。
   绑定必须按 `Variant` 分支，不能统一写一遍再 try/catch。
4. **不要给容器 `layout_height="match_parent"`**（会撑成一条实心块），
   也不要把 wrap_content 的块塞进 0dp+weight 的容器里（会被裁）。
5. 文案**不能传 lambda / 函数**跨进程，只能传字符串；
   模板里的 `$` 在 Kotlin 字符串里要转义成 `\$`。

## 尺寸

| 尺寸 | dp | 布局 | 内容取舍 |
|---|---|---|---|
| 4×1 | 250×40 | `glow_widget_4x1` | 只留植物 + 天数 + 体重 + 计数 |
| 2×2 | 110×110 | `glow_widget_2x2` | 植物为主，体重一行小字 |
| 3×2 | 180×110 | `glow_widget_3x2` | 左植物，右体重与**五个彩色模块点**（放不下名字） |
| 4×2 | 250×110 | `glow_widget_4x2` | 三列：植物 / 体重 / 五行（名称 + 极短状态） |
| 4×4 | 250×250 | `glow_widget_4x4` | **左右两列**：左植物与进度，右体重与五行 |

4×4 之所以是左右两列：竖排实测放不下（250dp 减内边距只剩约 220dp，
「头部+植物+天数+进度+体重+五行」需要 260dp 以上，五行会被裁到只剩一行）。

## 刷新

`updatePeriodMillis = 0`，不做定时轮询。数据变化全部由 App 主动推：
五个模块的 `refresh()` 与导入/清库的 `refreshAllModules()` 都会调
`WidgetBridge.refresh()`，原生收到后 `refreshAll()` 重画所有实例。
`MainActivity.onCreate` 也会重画一次，兜住「系统语言/主题变了」这类
小组件自身感知不到的变化。

## 调试验证

模拟器的 `cmd appwidget` 不可用，用内置预览入口截图：

```bash
adb shell am start -n com.glow.app/.WidgetPreviewActivity \
  --ei width 250 --ei height 110 --ez dark false
adb exec-out screencap -p > /tmp/widget.png
```

宽高就是上面表里的 dp。`--ez dark true` 走深色资源。
