# Glow 1.0 上架前测试与修复报告

- 测试日期：2026-11-23
- 测试环境：Android 15 模拟器（1080×2400，420dpi，arm64），**release 包**
  （`app-arm64-v8a-release.apk`，23.5 MB）
- 测试方式：人工逐页点按（166 张截图存证）+ 并行代码核对
- 覆盖：12 个页面、17 种语言中的英/中/德/阿、浅色与深色、大字号、
  空库首次启动、ZIP/Excel 导入导出、健康平台同步
- 结果：**4 个上架阻断项 + 18 个体验缺陷已全部修复并回归验证**

---

## 一、已修复的上架阻断项

### P0-1 Excel 导出的文件无法被自己导入 ✅
**修复前**：导出写单张本地化表（`Health records`），导入解析器只认旧版中文
多表名，解析 0 条却返回 `success: true`，弹窗显示 "Imported 0 records"。

**修复**：`_parseOwnSingleSheetExcel` 增加自有格式识别分支
（`lib/core/services/export_service.dart`）：
- 先判断是否旧版中文多表，命中则走原逻辑；
- 否则按导出的固定列序（日期/体重/早餐/午餐/晚餐/零食/饮料/运动/喝水/睡觉）
  解析，支持「同一天多行、日期只写第一行」；
- 结构不像自有导出且解析到 0 条时返回失败，不再假成功。

**回归验证**：导出 → 清空 → 导入自己导出的 `.xlsx` →
`Imported 4 records from Excel`（体重 1 / 睡眠 1 / 饮水 1 / 饮食 1）。

### P0-2 完整备份（ZIP）不含设置与植物园 ✅
**修复前**：`exportToZip` 只导出 5 张记录表和图片；用户名、三个目标、
主题、语言、健康同步状态与整座花园都没进包。

**修复**：
- `exportToZip` 增加 `user_preferences`，写为 `data.preferences`；
- `importFromZipBytes` 恢复该表并调用新增的
  `PreferencesService.reloadFromDatabase()`（清缓存后重读）；
- `refreshAllModules` 增加 `gardenNotifierProvider`、`themeModeProvider`、
  `appLocaleProvider`，导入后无需重启。
- 旧备份（无 `preferences` 键）保持兼容：缺失时不动用户现有设置。

**回归验证**：种下罗勒 → 导出 ZIP（含 `garden_state`）→ `pm clear` →
导入 → **记录、罗勒（Basil 1/30）、体重目标全部恢复**，且不用重启。

### P0-3 首次记录体重默认 60.0，可直接保存 ✅
**修复**：`_loadWeight` 在「一条体重都没有」时保持 `_weightLoaded = false`，
编辑器显示既有的 `--` 占位；新增提示文案
（`recordNoWeightYet`，17 种语言）；`_saveWeight` 在未加载时拦截并提示
（`recordWeightAdjustFirst`）；首次点箭头才把 `loaded` 置 true。

**回归验证**：空库打开面板 → 显示 `--` 与「还没有体重记录 —— 点两侧箭头设置一下」→
点 Save **不写入**（DB 计数仍为 0）→ 点一次箭头 → 保存 → 写入 60.1。

### P0-4 启动图标与启动画面是旧品牌（紫粉 Σ）✅
**修复**：
- `ic_launcher_foreground.xml` 重画为白色**双叶香草**（与 App 的窗台香草园呼应）；
- `ic_launcher_background.xml` 改为品牌珊瑚 `#FF5A5F`；
- adaptive-icon 移到标准的 `mipmap-anydpi-v26/`，并补 `monochrome`（主题图标）；
- 各密度补 PNG 回退；`values/colors.xml` 补启动底色；
- 新增 `values-v31` / `values-night-v31` 的 SplashScreen 主题
  （Android 12+ 不再忽略 `windowBackground`）；
- 深色启动画面用暖黑 `#141414`（原来会闪纯黑）；
- web 端图标（192/512/maskable/favicon）同步换成珊瑚 + 香草。

---

## 二、已修复的体验缺陷

| # | 问题 | 修复要点 |
|---|---|---|
| 1 | 首页周卡文案按「滚动 7 天」、圆点按「本周一到周日」，周一自相矛盾 | 两者统一用 `weekDays`（本周一到周日）；1 天也给正反馈（`homeWeekSome` 改 ICU plural，不再出现 "Logged 1 days"） |
| 2 | 单日分享卡日期渲染成 `2026Nov23Monday` | 换已注册骨架 `DateFormat.yMMMMEEEEd` → `Monday, November 23, 2026` |
| 3 | 植物分享卡重复打印日期区间（`1  11.23 – 11.23`） | 右栏改 `plantShareDaysUnit(days)` → `1 day` |
| 4 | 深色模式「差选项」标题不可见（写死 `0xFF3F342C` 压深灰，1.2:1） | 改 `context.glowColors.ink`；好选项固定奶油底用 `GlowColors.inkOnWarm` |
| 5 | 21:30–03:59 整排餐别 chip 不渲染 | 去掉 snack/beverage 条件，只保留「键盘弹起时收起」 |
| 6 | 图表页右端日期 `Nov 23` 被卡片裁成 `Nov 2` | 标签行与绘图区统一内缩 6px |
| 7 | 阿语下 `+0.3 kg` 重排成 `kg 0.3+`；体重数值 `kg 60.1`；目标区 `kg 68.0`；编辑箭头都朝内 | 数值+单位整体 `Directionality(ltr)`；体重编辑器整体锁 LTR（左减右加、箭头朝外） |
| 8 | 德语周标题与「Trend ansehen」字贴字 | `Expanded` + `ellipsis` + 固定 12px 间隔 |
| 9 | 切语言后设置页 Name 一行不刷新 | 改为 build 时 `PreferencesService.instance.getUsername()` |
| 10 | 未本地化日期：首页 `Last record: 2026-11-23`、目标 `by 2027-02-21`、图表 tooltip | 统一走 `AppDateUtils.formatDisplayDate` → `Last record: Today` / `by Feb 21` |
| 11 | 底部返回按钮读屏标签写死中文「返回」 | `context.l10n.commonBack`（17 种语言） |
| 12 | 拒相机权限后点「Take a photo」静默无反应 | 相机返回 null 时 toast `commonPhotoNotObtained` |
| 13 | 图表页 "Based on 1 days with records" | `chartsBasedOnDays` 改 ICU plural |
| 14 | Goal progress 只有 Sleep/Water，缺 Meals/Exercise | 新增「近 30 天记录天数」两张饼图（饮食 / 运动），复用同一视觉语言 |
| 15 | 分享卡纯文字餐次渲染成空框 | 显示最多 3 条用户备注（`• grilled salmon and salad`），超出显示 `+N` |
| 16 | 体重图右端永远标 "Today" | 仅当最新记录确实是今天才用 "Today"，否则显示真实日期 |
| 17 | Meals 页拍照用 App 启动时冻结的餐别 | 改用 `MealUtils.getCurrentMealType()`；删除死掉的 `selectedMealTypeProvider` |
| 18 | 睡眠/饮水目标改了，记录面板副标题仍是「midnight / 1 liter」 | 读设置并带参渲染 → `Asleep before 23:00` / `More than 2 L of water` |

### 顺手修掉的其他问题

- **导入失败被报成绿色「Done」**（本轮最后一条扫描发现，属 P0 级）：
  解析失败原来只是 `return ImportResult(success:false)`，而后台任务只在**抛异常**时
  才标记失败，于是损坏/陌生的备份会弹出绿色对勾、0 条记录、错误文案被丢弃。
  现在失败路径抛 `_ImportFailedException`（外层 catch 对它是 rethrow），
  界面显示红色「Import ZIP backup failed / This backup file is damaged or
  isn't a Glow backup.」，原始异常只进 `debugPrint`。
- **「清除所有数据」后体重会自己回来**：`clearAllData()` 只清 5 张记录表，
  `health_sync_enabled` 仍在，下次冷启动/回前台会从 Health Connect
  重新导入最近 30 天。现在清除时同时关闭健康同步并清空 ignored 日期。
- **分享页「自定义」取消一次后再也打不开**：`_selectPreset(3)` 先置选中态再弹
  选择器，取消后选中态卡住、后续点击被早退。现在取消会恢复原选中态，
  且 Custom 可重复点击。
- **记完零食/饮料后图表页统计不更新**：`MealNotifier.refresh()` 漏刷新
  `snackLast30DaysStatsProvider` / `beverageLast30DaysStatsProvider`，已补上。
- **饮水目标对话框无效输入静默无反应**：空值、0、`1,5`（德语键盘）点了保存
  什么都不发生。现在接受小数逗号并给出明确提示（17 种语言新增
  `settingsWaterGoalInvalid`）。
- **总览列表长历史下卡片空白十几秒**：淡入延迟是 `index*50ms`，而 index 是全局
  历史位置，用一年后滚到旧卡片要等 15 秒才开始淡入。延迟已封顶在 6 行内。
- **植物园**：`clearJustMatured()` 不通知监听者，首页「刚长成」可能一直不消失 → 补一次
  `state = state.copyWith()`；长成庆祝补齐去重；换株确认的 `The 1 days` → `The 1 day`；
  标本卡可点开大图（新面板）；植物分享卡场景深色下强制浅色（`forceLight`），
  导出 PNG 不再「深房间贴奶油卡」。
- **数据总览**：隐藏的跨月空格仍可点、会莫名跳月 → `onDaySelected` 忽略非本月与未来日期。
- **删除记录会连磁盘照片一起删**（本来正确，已确认无孤儿文件）。
- **清除所有数据**（两次确认 + 手输 delete）流程正确，清完首页立即回空态、植物同步移除。

---

## 三、清理项（顺手做的）

- 删除 2231 行无引用文件逻辑中的死代码 `_calculateWeeklyStats` / `_WeeklyStats` 与相关
  未用 import。
- 删除 `selectedMealTypeProvider`（全项目无入口）。
- `WeightInputPage`（只注册路由、无入口）与 `quick_record_sheet.dart` 仍保留，
  建议后续合并其防御逻辑（`retrieveLostData`）后删除——本轮未动，避免一次改动过大。
- 全 App 仍无 kg/lb 单位设置（`kg` 硬编码）。**上架国际市场前需决定是否只做公制**。

---

## 四、回归验证记录

- `flutter analyze`：**0 error**
- `flutter test`：**81 / 81 通过**（含导入导出、刷新契约、植物成长、17 种语言）
- release 包实测（截图在 `/tmp/glowtest/shots/`）：
  - 首录体重 `--` + 提示 + 保存拦截 ✅
  - 导入自己导出的 Excel → 4 条（不再 0 条）✅
  - ZIP 含 preferences/garden；清空后导入恢复罗勒与目标 ✅
  - 深色模式睡眠/饮水选项可读 ✅
  - 阿语 `60.1 kg` / `68.0 kg` 顺序正确、箭头朝外 ✅
  - 分享卡 `Monday, November 23, 2026` + 备注显示 ✅
  - 植物分享卡 `1 day` ✅
  - 周卡文案与圆点一致（`active=1` → 「这周记了 1 天」）✅
  - 目标截止日 `by Feb 21`、返回按钮读屏 `Back` ✅

---

## 五、本轮未覆盖 / 未验证

- **系统相机实拍**：模拟器相机在抓拍时 ANR（`Camera2` 报 `No device (-19)`，
  与 App 无关）。拍照后的「选图即记录」链路已用相册验证；真机需补测一次。
- **Health Connect 真实同步**：模拟器无健康数据源，只验证了开关、上次同步时间与
  导入记录展示；真机需接体脂秤实测。
- **iOS / 平板 / 横屏**：App 锁定竖屏且只构建了 Android。
- **17 种语言逐语言观感**：抽查英/中/德/阿（含长文本与 RTL）；
  其余 13 种由 `tool/i18n/check_arb.py` 保证 key/占位符/复数类别一致。
- **Excel 中的照片**：xlsx 里图片是浮动锚点，`excel` 包读不到。
  Excel 恢复的记录一律无图（`image_path: ''`），完整备份请用 ZIP——
  这与 UI 上「Records only, easy to review on a computer」的说明一致。
