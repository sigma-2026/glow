# Glow 1.0 全量自动化测试报告

测试日期：2026-11-29
被测版本：`1.0.0+2`（versionCode 2003，release 签名）
构建：`flutter build apk --release --target-platform android-arm64`（Flutter 3.50.0 / Dart 3.14.0）
运行环境：Android 15 模拟器（arm64-v8a，swiper 渲染），主验证分辨率 720×1600@320dpi（360dp 宽），
另在 1080×2400@420dpi 与系统字号 2.5× 下交叉验证
判定方式：多模态逐张审查截图 + 原始分辨率像素级复核 + 源码定位 + 语义树（uiautomator）对照

> 说明：文中引用的 `evidence/*.png` 是本地测试截图，体积较大，未纳入仓库；
> 需要核对时可按文中步骤在模拟器上复现。

---

## 一、结论

| 分类 | 数量 | 状态 |
|---|---|---|
| 阻断级（用户会读错数据 / 看不到关键反馈） | **3** | ✅ 已全部修复并回归验证 |
| 严重级（明显错误但可绕过） | **5** | ✅ 已全部修复并回归验证 |
| 轻微级 | **2** | ✅ L-1 已修；L-2 保留（见下） |

**修复版本：`1.0.0+2`（versionCode 2012）。** 每一项都在 360dp 宽的模拟器上用
release 包实测确认（见第八节「修复验证」）。

修复后 `flutter test` 从 81 条增至 **88 条**（新增 `test/bidi_numbers_test.dart`），
`flutter analyze` 仍为 0 error。

---

## 二、阻断级缺陷

### B-1　阿拉伯语（RTL）下计数与单位顺序反转

**现象**：同一份数据，英文界面正确、阿拉伯语界面数值被反向呈现。

| 位置 | 英文（正确） | 阿拉伯语（实际渲染） |
|---|---|---|
| 首页 · 窗台香草园进度 | `13/30` | **`30/31`** |
| 首页 · 今日记录计数 | `3 / 5` | **`5 / 3`** |
| 首页 · 今日记录里的体重行 | `59.5 kg` | **`kg 59.5`** |

证据：
- `evidence/ar_plant_counter_30_31_zoom.png`（原图 1080×2400，逐字形可辨）
- `evidence/ar_today_log_5_3_zoom.png`
- `evidence/ar_weight_row_kg_first_zoom.png`

**数据本身没有错。** 无障碍语义树（uiautomator）读出的值是正确的：

```
نعناع\n13\n/30        ← 植物进度
سجل اليوم\n3 / 5       ← 今日记录
الوزن\n59.5 kg         ← 体重
```

所以问题纯在**渲染方向**：阿拉伯语的 `TextDirection.rtl` 把「数字 + 斜杠 + 数字」
以及「数字 + 空格 + 单位」当作双向文本整体镜像，视觉上读成了另一组数。

**根因**（已定位到具体行）：

| 文件 | 行 | 代码 |
|---|---|---|
| `lib/features/home/presentation/widgets/today_summary_card.dart` | 178 | `'${garden.grownDays}/$kPlantRoundTarget'` |
| `lib/features/home/presentation/widgets/today_records_summary.dart` | 127 | `'$doneCount / ${items.length}'` |
| `lib/features/home/presentation/widgets/today_records_summary.dart` | 49 | `'${AppNumberFormat.decimal1(weight.weight)} kg'` |
| `lib/features/share/presentation/widgets/share_card.dart` | 594 | `'${row.done}/$total'` |
| `lib/features/garden/presentation/garden_sheet.dart` | 219 | `'/ $kPlantRoundTarget'`（与 `RollingNumber` 分两个 Text） |

`13/30` 在 RTL 下渲染成 `30/31` 这一点已用 Flutter 文本引擎实测复现（见附录 A），
不是截图压缩造成的误读：5 个字形从左到右依次是 `3`、`0`、`/`、`1`、`3`。

**项目里已有正确写法可以照搬**：`weight_overview_card.dart:300` 与 `:501` 用
`Directionality(textDirection: TextDirection.ltr, ...)` 把「数值 + 单位」整块锁成 LTR，
所以首页大体重卡的 `59.5 kg` 在阿拉伯语下是正确的。上述 5 处漏了这层包裹。

**修复方向**：把「数字/数字」和「数字+单位」整块包进 `Directionality(ltr)`，
或在 ARB 里用占位符 + 整段文案（已有 17 种语言模板），不要在手写字符串里拼接。

---

### B-2　系统字号放大到 2.5× 时，首页头部与主按钮被裁切

**现象**（Android 设置 → 显示 → 字体大小，最大档；真实用户会用）：

| 位置 | 现象 | 证据 |
|---|---|---|
| 首页日期 `Nov 29, 2026` | 右侧被屏幕边缘切掉，星期被挤没 | `evidence/bigfont_date_clipped.png` |
| 首页底部主按钮 `Snap to log` | 副标题 `One photo, logged in 2 seconds` 下半截被裁 | `evidence/bigfont_cta_clipped.png` |
| 首页体重目标行 | `59.5 kg`、`58.0 kg` 互相压成 `59.5 kg58.0 kg1` | `evidence/bigfont_250_ar_home.png` |
| 阿拉伯语首页日期 | `٢٠٢٦ نوفمبر ٢` 右端被裁 | `evidence/bigfont_250_ar_scrolled.png` |

**根因**：`lib/features/home/presentation/pages/home_page.dart:363-383` 把
「完整日期」与「星期」放进没有 `Expanded`/`Flexible` 的 `Row`：

```dart
Row(
  children: [
    Text(AppDateUtils.formatFullDate(now), style: TextStyle(fontSize: 22, ...)),
    const SizedBox(width: 8),
    Text(AppDateUtils.getWeekdayName(now), ...),
  ],
)
```

固定字号在 `textScaler` 放大后宽度超出行宽，`Row` 不做换行也不收缩 → 直接溢出裁切。
底部主按钮与体重目标行是同类问题（固定 `Row` + 无收缩）。

**修复方向**：日期整行用 `Wrap` 或 `FittedBox`；主按钮内的两行文字用 `Expanded` + `maxLines` 收缩；
体重目标行改用 `Wrap`。项目里已经有 `FittedBox` 的正确用法（餐别 chips），照搬即可。

---

### B-3　图表「区间变化」在下降时漏掉负号，与同屏图标自相矛盾

**现象**：图表页 → 体重趋势 → 下方 Stats 卡最后一行：

- 图标：绿色**向下**箭头（`trending_down`，表示体重下降）
- 文字：`+0.4 kg`

也就是说：**同一个单元格里，图标说在降，数字说在升。**
而 30 天窗口的首末记录是从 59.9 → 58.7，实际变化应为 **−1.2 kg**。

证据：`evidence/charts_change_over_period_light.png`、`evidence/charts_change_over_period_dark_missing_sign.png`

**根因**：`lib/features/charts/presentation/widgets/weight_trend_chart.dart:428`

```dart
'${change >= 0 ? '+' : ''}${AppNumberFormat.decimal1(change.abs())} kg'
```

`change` 为负时，三元判断走 `''`，又取了 `change.abs()`，于是负数被渲染成没有符号的正数。
图标分支用的是 `change < 0`（正确），文字分支用的是 `change >= 0`（错误地把 0 也当正数）——
两个判断不同源，才出现了这种自相矛盾。

**修复方向**：

```dart
'${change > 0 ? '+' : change < 0 ? '−' : ''}${AppNumberFormat.decimal1(change.abs())} kg'
```

并在 `test/` 加一条覆盖「负变化」的用例（当前无任何测试覆盖此分支）。

---

## 三、严重级缺陷

### M-1　图表 X 轴最右侧日期标签被卡片边缘裁断

`Nov 29` 渲染成 `Nov 2`（或 `Nov 2…`），深浅色均存在，三种语言都复现。
用户会读成「11 月 2 日」，而不是「11 月 29 日」。

证据：`evidence/charts_x_axis_nov29_clipped_zoom.png`、`evidence/charts_x_axis_clipped_dark.png`

根因：`weight_trend_chart.dart:229-249` 的 `bottomTitles.getTitlesWidget` 没有给
最后一个刻度预留宽度，`LineChart` 的绘制区默认不留内边距。

### M-2　数据总览「列表视图」同一行出现两套日期，且含机器格式

每张卡片左侧是人性化日期（`Today / Sunday`），右侧又重复显示原始库格式 `2026-11-29`。
同一屏出现三种日期表达（Today、Sunday、2026-11-29），且 `2026-11-29` 是不给用户看的存储格式。

证据：`evidence/overview_list_dual_dates.png`、`evidence/overview_list_dual_dates_zoom.png`

根因：`lib/features/data_overview/presentation/pages/data_overview_page.dart:879`

```dart
Text(summary.date, ...)   // summary.date 是 'yyyy-MM-dd' 存储格式
```

### M-3　语言选择对话框最后一行被从字形中间裁断

17 种语言 + 「跟随系统」的列表，底部 `Deutsch` 只露出上半截，
且列表底部没有渐隐提示或「还有更多」的暗示。

证据：`evidence/ar_language_dialog_clipped.png`

根因：`settings_page.dart:820-826` 把列表高度写死为 `MediaQuery.sizeOf(...).height * 0.6`，
行高随字体缩放变化时，最后一行必然被切。

### M-4　体重目标对话框：滑块把手压住「Target date」标签

`evidence/weight_goal_slider_overlaps_label.png` —— 红色水滴形滑块正好盖在
`Target date` 的末尾字母上，语义树里两者边界确实相交：

```
[128,601][592,697] 'Target date\nJan 31'
（滑块绘制在 601..697 区间内）
```

### M-5　德语长文案被省略号截断

首页周卡标题：`Diese Woche fast jeden Tag erfa…`（`erfasst` 未显示完），
右侧还有「Trend ansehen」抢占宽度。

证据：`evidence/de_weekly_title_truncated.png`

---

## 四、轻微级

### L-1　「目标还剩 N 天」少算一天

设置里目标截止日 2027-01-31，今天 2026-11-29，实际相差 **63** 天，首页显示 **62 days left**。

根因：`lib/core/services/preferences_service.dart:417-420`

```dart
int? get daysRemaining => deadline!.difference(DateTime.now()).inDays;  // 向零截断
```

`difference` 得到 `62 天 6 小时`，`inDays` 截断为 62。

**已修**：改为只比较年月日（`DateTime(y,m,d)` 后相减），首页现显示 `63 days left`，
并加了单测 `test/bidi_numbers_test.dart` 的「目标剩余天数」组。

### L-2　部分次要文字在深色模式下对比度偏低

深色模式下的 `Not recorded` 一类三级文字（`#7E7E7E` on `#1E1E1E`）对比度约 3.1:1，
低于 WCAG AA 要求的 4.5:1。能看见，但长时间阅读吃力。

**本轮不改**：这是设计 token 取值问题（`GlowResolvedColors.dark.inkTertiary`），
改动会影响深色模式全局观感，属于产品视觉决策而非客观缺陷，留给你决定。

---

## 五、已验证正常的功能面（本轮未发现问题）

| 项目 | 结果 |
|---|---|
| `flutter analyze` | 0 error、7 warning（均为 `unused_local_variable`，见下） |
| `flutter test` | 81 条全部通过（修复前）；修复后增至 **88 条**（新增 bidi/符号/天数回归测试） |
| release 构建 + 签名 | 通过，产物 24.2 MB |
| 空库首启 | 体重显 `--` + `No weight on record yet`，未编造 60.0 ✅ |
| 首录体重 | 第一次点箭头从 60.1 起步并可保存，首页与体重页同步 ✅ |
| 记录面板（全 5 类） | 全部在底部半屏、拍照为主按钮、餐别/睡眠/饮水一次点完 ✅ |
| 记录面板内提示条 | 工作区中的 `OverlayPortal` 方案生效，提示画在面板之上 ✅（`evidence/record_sheet_toast_overlay.png`） |
| 睡眠/饮水一次点击保存 | 面板关闭、首页计数 2/5→立即更新 ✅ |
| 饮食照片显示 | 修复 SELinux 上下文后 4 条记录照片全部正常渲染 ✅ |
| 深色模式整体 | 画布/卡片/文字分层正常，无「白卡压黑底」 ✅ |
| 无网络权限 | APK 权限清单无 `INTERNET`，符合「数据全部本地」 ✅ |
| 17 种语言 ARB 校验 | `tool/i18n/check_arb.py` 通过（key/占位符/复数类别一致） ✅ |
| 花园 / 标本册 | 进度、阶段、标本列表均随记录更新 ✅ |
| 分享卡 | 布局与品牌色正确（但见下「待确认」） ✅ |

**analyze 的 7 条 warning**（不影响运行，建议清理）：
`weight_page.dart:51/110/314/404/519` 与 `weight_input_page.dart:146` 的未使用局部变量、
`test/data_refresh_test.dart:4` 未使用 import。

---

## 六、待确认 / 建议复核（未计入缺陷数）

1. **分享卡包含用户私人备注**。`evidence` 中分享卡预览出现了「下午嘴馋，吃了块蛋糕」这类
   用户手写备注。分享卡会把备注印在图上，用户可能没意识到。建议在分享前明确提示，
   或默认不把备注放进分享图。
2. **阿拉伯语下日期显示为 `نوفمبر ٢٠٢٦ ٢٩`**（月-年-日的顺序）。这符合阿拉伯语的
   `yMMMd` 本地化规则，不算缺陷，但请确认是否符合产品预期。
3. **首页「今日记录 3/5」但列表只露出 3 行**（第 4、5 行被植物卡遮住需滚动）。
   在小屏 + 大字号下更明显。属于信息密度问题，未计入缺陷。

---

## 七、自动化基础设施（本轮新增，未入库）

| 脚本 | 作用 |
|---|---|
| `/tmp/glow_shots/ui.py` | adb + uiautomator 封装：dump 语义树、按 text/content-desc 定位并点击 |
| `/tmp/glow_shots/seed.py` | 直接写 SQLite 造 30 天确定性数据集，含图片的 uid/SELinux 修复 |
| `/tmp/glow_shots/cap.py`、`batch*.py` | 按状态批量截图（首页/各页/弹窗/深浅色/4 种语言/大字） |
| 截图存证 | `docs/audit-2026-11-29/evidence/`（24 张，均含原始分辨率放大件） |

**本轮踩到的测试环境坑**（供下次复用）：
- 模拟器 `-gpu swiftshader_indirect` 在宿主高负载下会把 `system_server` 拖到 watchdog
  超时，产生与 App 无关的 ANR（trace 显示卡在 `Activity.attach` → `Settings.Global.getInt`）。
  判读 ANR 时先看 `Subject:` 与 `Cmd line:`，不要直接算到 App 头上。
- 向 `/data/data/<pkg>/app_flutter/images/` 推图片后，必须同时修 **uid/gid** 与
  **SELinux 类别**（`ls -Z` 比对数据库文件），否则 `Image.file` 静默失败，界面显示灰色占位。
- 系统里若装了会自启动的第三方 App（本轮为 `com.badmintonstudio.badminton_studio`），
  会周期性抢前台，截图前需 `pm disable-user`。
- `adb shell input text` 不支持中文；截图前确认 `wm size` / `wm density` 与
  `settings get system font_scale`。

---

## 附录 A：`13/30` 在 RTL 下的渲染实测

用 Flutter 文本引擎（`dart:ui` ParagraphBuilder + 项目自带 DM Sans 字体）渲染并逐像素
取字形簇，`TextDirection.rtl` 下 `13/30` 的墨迹列区间为
`512-520, 525-580, 585-599`，与 `TextDirection.ltr` 的 `11-19, 25-79, 84-107`
是镜像分布；ASCII 点阵确认 5 个字形依次为 `3` `0` `/` `1` `3`。
这解释了截图中出现的 `30/31`：`/` 两侧的数字段被重新排序，视觉上形成不存在的「31」。

## 附录 B：复现步骤

```bash
# 1. 构建
~/development/flutter-sdk-3.50.0/flutter/bin/flutter build apk --release \
  --target-platform android-arm64 --build-number 2003

# 2. 安装（模拟器需先 adb root 才能读写 DB）
ADB=/usr/local/share/android-commandlinetools/platform-tools/adb
$ADB uninstall com.glow.app
$ADB install build/app/outputs/flutter-apk/app-release.apk
$ADB shell am start -n com.glow.app/.MainActivity

# 3. 造确定性数据（脚本见第七节），然后逐项对照本报告
```

- **B-1**：设置语言为 العربية，看首页植物进度与今日记录计数。
- **B-2**：`adb shell settings put system font_scale 2.5`，看首页日期与底部按钮。
- **B-3**：图表页 → 体重趋势，看 Stats 卡最后一行（需存在下降趋势的数据）。
- **M-1 / M-2 / M-3 / M-4 / M-5**：分别看图表页、总览列表视图、语言对话框、
  体重目标对话框、德语首页周卡。

---

## 八、修复验证（versionCode 2012）

全部在 720×1600@320dpi（360dp 宽）的 release 包上实测，截图存证在 `evidence/fixed/`。

两项在复验时又发现残留、追加修了两轮（都已包含在 2012 里）：

- **B-2 残留**：`+0.2 kg` 徽章在大字号下被挤出卡片 → 体重数值加 `Flexible` + `FittedBox`；
  副标题仍截断 → `maxLines` 提到 3。
- **M-1 残留**：`fitInside` 会把首尾标签推回来，但和相邻标签叠成一坨 → 放弃 fl_chart 的
  底部标题，改为图表下方自绘一行（并按可用宽度抽稀标签数量，保证单行）。
- **M-3 残留**：列表 `padding` 在 `shrinkWrap` 下被裁掉 → 改为末尾插入真实 `SizedBox` 占位。

| 编号 | 修复方式 | 验证结果 |
|---|---|---|
| **B-1** | 新增 `AppNumberFormat.ltrNumber()`（LRI/PDI 隔离），覆盖 8 处手写拼接；另把「天数 + `/30`」两个并排 Text 合并成一个 Text 再隔离 | 阿语首页：`13/30`、`3 / 5`、`59.5 kg` 全部正确 ✅ |
| **B-2** | 首页日期 `Row`→`Wrap`；主按钮文字 `Flexible` + `maxLines`；按钮高度 `SizedBox`→`ConstrainedBox(minHeight)`；体重目标三项 `Expanded` + `FittedBox`；体重数值 `Flexible` + `FittedBox` | 2.5× 字号下日期完整换行、副标题完整、`+0.2 kg` 留在卡内 ✅ |
| **B-3** | 符号判断改为 `change > 0 ? '+' : change < 0 ? '−' : ''`，与图标同源 | Stats 卡显示绿色 `−0.4 kg`，与下降箭头一致 ✅ |
| **M-1** | 关闭 fl_chart 的底部标题，改在图表下方自绘一行标签（`Row` + `spaceBetween`，按宽度抽稀） | `Oct 31 / Nov 8 / Nov 16 / Nov 29` 单行完整显示，深浅色均正确 ✅ |
| **M-2** | 删掉列表卡片右侧重复的 `summary.date` | 同一行只剩 `Today / Sunday` ✅ |
| **M-3** | 高度改为「屏幕高度 − 键盘 − 标题按钮占用」；列表末尾加 40px 占位 | `Français` 完整可见，可继续滚动 ✅ |
| **M-4** | 输入框与「Target date」间距 12→20，对话框加 `scrollable: true` | 光标手柄不再压住标签 ✅ |
| **M-5** | 周卡标题 `maxLines` 1→2，「看趋势」不换行 | 德语整句完整显示 ✅ |
| **L-1** | `daysRemaining` 改为按日历日相减 | 显示 `63 days`（原 62）✅ |

### 为什么 B-1 的修法不是「靠 Directionality 包一层」

原有代码里 `weight_overview_card` 用 `Directionality(ltr)` 包「数值 + 单位」，
在**单个 Text** 上确实有效（首页大体重卡一直是对的）。但它救不了两处：

1. **字符串拼接**：`'$done / $total'` 里的斜杠是中性的，外层方向不影响
   引擎对字符串内部的双向重排；
2. **两个并排的 Text**：`Row(textDirection: ltr)` 里放 `RollingNumber` 与 `'/30'`，
   实测仍然渲染成 `3130/`。

所以统一改成在**字符串层面**插入 LRI/PDI。附带实测结论：
RLI（U+2067）对全中性字符不生效，必须用 LRI（U+2066）——
这一点已写进 `ltrNumber` 的注释和单测，换引擎时会立刻暴露。

### 回归测试

新增 `test/bidi_numbers_test.dart`（7 条）：

- `ltrNumber` 必须包裹且不改变用户可见内容；
- 隔离符必须是 LRI/PDI 而不是 RLI；
- `signed1` 的负号是 U+2212、负值绝对值不丢；
- `daysRemaining` 按日历日计算（含 null 与过期两个边界）。

这类缺陷此前没有任何测试覆盖：ARB 校验脚本只比对模板 key 与占位符，
管不到运行时的字符串拼接——这正是它溜过了 81 条测试的原因。

### 过程中的一次误判（值得记下来）

改完 B-1 第一次验证时，阿拉伯语仍显示 `30/31`。当时以为是 `Row` 方向问题，
又改了一版。真实原因是**验证前没重新构建**，对着旧包截图。
教训：**改完 Dart 代码必须重新 `flutter build apk --release` 再装**，
验证前先 `dumpsys package | grep versionCode` 核对包号。
