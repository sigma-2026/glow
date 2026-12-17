# Glow 端到端真实使用指南（给评审 subagent）

你在模拟器上**真实使用**已安装的 release 版 Glow（`com.glow.app`，正式签名包），
像普通用户一样点按、输入、观察，然后给出改进建议。

## 设备与工具

- 唯一模拟器：`emulator-5554`（Android 16 / API 36，1080×2400，420dpi）。
  **其他角色也在排队使用同一台设备：你操作期间不会有别人碰它，但请勿启动/关闭模拟器。**
- 统一用这个脚本操作（内部已带 `-s emulator-5554`）：

```bash
U="python3 /Users/sigmaliu/github/glow/tool/e2e/glow_ui.py"

$U dump                # 当前屏幕所有无障碍节点（[i] 标签 @ 中心点 宽x高；~ 表示不可点击）
$U tap "<标签>"        # 按标签（包含匹配）点中心；--exact 精确匹配；--index N 第 N 个
$U tapxy <x> <y>       # 按坐标点（仅当节点树找不到时）
$U longpress "<标签>"  # 长按（默认 800ms，--ms 可调）
$U swipe x1 y1 x2 y2   # 滑动
$U scroll down|up [n]  # 屏幕中部上下滚
$U type "text"         # 往当前焦点输入英文/数字（中文不支持，别用）
$U key back|enter|del|home
$U wait "<标签>" [秒]  # 等某标签出现
$U shot /path.png      # 截图（之后必须用 Read 工具亲眼看图！）
$U state               # 前台 Activity/窗口
$U reset               # pm clear 清空 App 数据并重新启动（新用户状态）
$U stop / launch       # 关/开 App
$U fontscale 2.0       # 系统字体缩放（重启 App 生效）；测完务必 $U fontscale 1.0
$U crash               # 看最近 logcat 有无崩溃/异常
$U lock <你的角色名>   # 排队独占设备（见下）
$U unlock <你的角色名> # 用完释放
```

### 独占设备（必须遵守）

只有一台模拟器，多个角色排队使用。**开始操作的第一步**执行
`$U lock <角色名>`：成功会打印 `LOCK acquired by <角色名>`；若打印 `LOCK busy`（退出码 1）或
Bash 超时，**重新执行同一条命令**，直到拿到为止（每次最多等 90 秒，多试几次）。
持有期间每执行一条 `$U` 命令都会自动续租；但**不要**在持有期间做 5 分钟以上的纯思考/写文件，
否则锁会被下一个角色抢走。**写完 findings 文件后立刻 `$U unlock <角色名>`**，让下一个角色上场。
拿到锁后先 `$U reset` 从干净的新用户状态开始你的角色旅程。

- 坐标是 1080×2400 的物理像素。`Read` 工具看截图时显示为 900×2000 缩略图，
  原图坐标 = 缩略图坐标 × 1.2。
- 截图存到 `/Users/sigmaliu/github/glow/.screenshots/e2e/<你的角色名>/01_xxx.png`，
  **每完成一个关键页面/动作都截一张并用 Read 亲眼审阅**（这是你"看见"产品的唯一方式）。
- 系统弹窗（权限、文件选择器、分享面板）也用 `$U dump` + `$U tap "<标签>"` 操作。
- 键盘弹出会遮挡屏幕，必要时 `$U key back` 收起。
- 模拟器自带相机（拍出来是虚拟场景图）和相册：
  `/sdcard/Pictures/` 里有 breakfast.jpg / salad.jpg / dinner.jpg / run.jpg / hike.jpg / scale.jpg 测试照片。
  内置相机页底部有 `Meals` `Exercise`、餐别 `Breakfast` `Lunch` `Dinner` `Snack` `Beverage`、
  快门 `Take a photo`、`Library`（系统相册选择器，选第一张图后点右下 `Done`）、`Write it down`、`Close`。
- 首页/设置页里有些行本身不可点（`~`），点它的中心同样有效。
- 如果 `$U tap` 报 NOT FOUND，先 `$U dump` 看真实标签；仍找不到用 `$U tapxy`。
- 操作后等 1–2 秒再看 `dump`/截图；`adb` 偶发慢属正常。

## 你可以做（也鼓励做）的事

- 第一次启动：`$U reset`，走完权限弹窗、首页、每个入口。
- 拍照记录：首页 `Snap to log` 或 `More record options`（`+`）→ 底部半屏记录面板（选择 体重/饮食/运动/睡眠/饮水/断食等类型）。
- 首页每一项（Weight / Meals / Exercise / Sleep / Water，以及顶部的香草、断食卡片）都可点。
- 顶部四个图标：`Charts`、`Overview`、`Share`、`Settings`。
- `Settings` 里可滚动到底部：目标、深色模式、语言（17 种）、大字号（跟随系统字体缩放）、导出/导入、清空数据、健康平台同步、关于等。
- 深色/浅色：设置 → 外观/深色模式。
- 大字号：`adb -s emulator-5554 shell settings put system font_scale 2.0`（测完记得改回 1.0）。
- 语言：设置里切换（如 Arabic 阿拉伯语测 RTL、Deutsch 测长文案）。
- 日历/补录：记录面板里切换日期（左右箭头），数据总览里换日期、切日历/列表。
- 图表：体重趋势、五项达标率。
- 分享卡：Share 页生成图片并调起系统分享。
- 导出/导入：设置 → Export data（ZIP / Excel），导入（Import from another phone）走系统文件选择器。
- 断食：设置里开启 Intermittent fasting，首页/记录面板出现断食卡片。
- 不要清空 /sdcard/Pictures 里的照片；不要卸载 App；不要改系统语言以外的系统设置（font_scale 除外，用完还原）。

## 你的产出（必须写文件）

把结论写到 `/Users/sigmaliu/github/glow/tool/e2e/findings/<你的角色名>.md`，格式：

```markdown
# <角色名> 的真实使用报告

## 使用路径
（你实际点过哪些页面/流程，一句话一条）

## 发现与建议
### [严重度 P0|P1|P2|P3] 短标题
- 位置：页面/控件（尽量带截图路径）
- 现象：你看到了什么（原文文案、被裁切/错位/无反应/困惑点）
- 复现：简短的点击步骤（别人能照做）
- 建议：你希望它怎样
- 证据：`.screenshots/e2e/<角色名>/NN.png`

## 亮点（值得保留的）
- ...

## 一句话总评
```

要求：
- 真实动手用，不要只看代码猜测。**每条发现必须来自你亲眼看到的界面或亲身体验**；可读代码佐证根因，但不要写你没在设备上验证过的"建议"。
- 严重度：P0 阻断/崩溃/数据错误或丢失；P1 明显影响完成度或让用户困惑/反感；P2 体验打磨；P3 锦上添花。
- 建议要能落地：说清改什么、改成什么样；交互/视觉/文案/信息架构都可以提，不限 bug。
- 只要问题真实存在就写，不凑数；但也要"多挑刺"——你是来帮产品变好的，标准要高。
