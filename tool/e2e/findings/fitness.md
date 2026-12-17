# fitness 的真实使用报告

> 角色：28 岁健身/减重目标导向用户（Leo，目标 72.0 kg / 期限 2027-02-17，16:8 轻断食）。全程在 Android 16 模拟器（emulator-5554）上用 `tool/e2e/u` 真机操作，release 包 `com.glow.app`，深色主题，英文界面。截图 45 张在 `.screenshots/e2e/fitness/`。

## 使用路径

- `$U reset` 全新启动 → 首页空状态（香草选择、0/5、No data yet、Just getting started）〔01〕
- Settings → Name 改名为 "Leo"（发现命名校验/输入的小坑）〔02〕
- Settings → Weight goal：填 72 kg + 目标日期 2027-02-17〔03〕→ 保存成功提示 "Weight goal set to 72.0 kg"
- Settings → Intermittent fasting：查看 12:12/14:10/16:8/18:6 预设、"Fast starts 20:00 / Fast ends Next day 12:00" 滚轮（改成 21:00 看时长联动 15h fast · 9h eat，再改回 16:8）〔04–06〕→ 打开后回到首页看断食卡片〔07〕
- 首页 Adjust 内联步进记录今日体重 78.6（试了 60.0 默认值、−0.5/±0.1 语义、长按 + 加速、点数字弹键盘输入）〔08–10〕
- 首页 Weight 卡片 → Weight 页：1 条记录的"Log one more to see your trend"空态；从该页 Log weight 面板补录 12-15 的 79.3、12-13 的 80.4（日期选择器自动回填"最近体重"并提示；试了 −0.1 快捷 chip）〔12–16〕
- Weight 页切 7D/30D/All，看统计 Avg/High/Low 与 Δ〔16–17〕
- Charts → Weight trend：看 7D/30D/90D/All 切换与 Y 轴/X 轴标签、Stats〔18–19, 44〕
- Charts → Goal progress：记录前空态〔20〕、记录全部 5 项后各环形百分比〔27–28〕
- 首页 Start fast（进食窗口期点）→ 断食进行中卡片 0m elapsed · 15h 59m to go〔21〕；Snap to log → 相机拍 Breakfast（非饮料、当天 → 自动结束断食 "Logged Breakfast · fast ended"）〔22–23〕；再拍一张 Exercise〔24–25〕
- 首页 Sleep: Yes / Water: Yes 一键打卡，看 5/5 联动〔26〕
- Overview 日历（月视图，有记录的日期带圆环）〔29〕、List view〔30〕、选中 12-15 看当日详情〔34〕、Statistics 弹窗〔33〕
- Overview → 点 Exercise 缩略图/行 → Exercise 当日页：两条 Workout check-in（1 条带照片、1 条文字）〔38–43〕；三点菜单 Edit note 补 "Morning run 5K, 32min"、Delete 菜单
- Share：Today 卡片预览 → 系统分享面板〔31–32〕
- 记录面板 `+` → 切 Exercise → Workout check-in（无输入直接落一条）〔35–37〕
- 最后再次打开 Charts 7D 截图后 `unlock fitness`

## 发现与建议

### [严重度 P1] 「天」维度指标只有 Yes/No，减重目标 62 天倒计时却没有任何"按计划推进"的速度反馈
- 位置：Settings → Sleep goal / Water goal；首页 Weight goal 卡片；Charts → Goal progress
- 现象：体重目标设 72.0 kg、期限 2027-02-17 后，首页目标区只显示当前 78.6 / 目标 72.0 / 还差 6.6 kg + "62 days left"，没有"每周需减多少""按当前速度预计何时达成"；而"目标进度"里的睡眠是 "00:00 (after midnight) completion rate"、饮水是 "1 L completion rate"，全靠 Yes/No 二元打卡（首页 "Sleep: Yes / No"、"Water: Yes / No"），我作为健身用户没法记 2.5 L 水、7 小时睡眠、体脂率——这对减重闭环是核心缺口。记录全部 5 项后 Goal progress 5 个环全部 100.0%，但那是"1 天记录的 100%"，不是"目标达成"。
- 复现：Settings 设 Weight goal=72 kg + 日期 → 回首页滚到 Weight goal 卡片（只有 3 个数字 + 进度条）→ Charts → Goal progress 观察睡眠/饮水标题为 binary completion rate。
- 建议：① 目标卡片加"速度/预计达成"一行：如 "−1.3 kg to go · 需每周 −0.9 kg 可按时达成 / 按近 7 天速度将晚到 X 天"，并用 In-range 绿/黄/红状态区分"在轨/落后/已达成"；② 睡眠/饮水允许记数值（小时/毫升，目标可调），进度环按"达成目标天数/记录天数"而非 Yes/No；③ 在 Weight 页图表上画目标线（目前 72.0 只藏在 chip 里，Y 轴 78.5–80.5 看不到目标，见图 16/17）。
- 证据：`.screenshots/e2e/fitness/03_weight_goal_dialog.png`、`10_home_after_weight.png`、`21_fasting_active_home.png`、`27_goal_progress_data.png`

### [严重度 P1] 首页断食卡片标题被截断成 "Eating win..."，"in 6h 40m" 与 "Starts at 20:00" 两个时间概念容易混淆
- 位置：首页 FastingHomeCard（断食开启、进食窗口期）
- 现象：dump 原文 `15, Eating window, Starts at 20:00 · in 6h 49m | 16:8 | Eating window | 12:00–20:00 | Starts at 20:00 · in 6h 49m`；截图里标题被裁成 "Eating win..."（07 图 15% 环 + "Eating win..."），副标题 "Starts at 20:00 · in 6h 40m"。看三个时间（13:19–20:00、20:00、in 6h 40m）才知道 13:19 是"窗口已从 13:19 开始"（我 13:19 记早餐自动打断了断食）。对第一次用的人，"12:00–20:00" 和 "20:00 开始断食" 同时出现，且没有"距离开启断食还有 6h40m"与"当前可进食到 20:00"的明确区分。断食进行中卡片是 `0, Fasting, 0m elapsed · 15h 59m to go | 16:8 | Fasting | 13:18–05:18`——13:18 开始、05:18 结束，但这个"结束时间"是 16h 后的，与设置里 "Fast ends Next day 12:00" 不一样（因为我提前手动 Start fast 了），卡片上看不出"这次断食目标是从你点开始算 16 小时"还是"到次日 12:00"。
- 复现：Settings 开 16:8（默认 20:00–12:00）→ 回首页看断食卡片标题截断 → 点 Start fast → 看进行中卡片 13:18–05:18 / 0m elapsed · 15h 59m to go。
- 建议：① 把状态词放在最前，如 "Eating window · ends in 6h 40m"（用倒计时而不是 "Starts at 20:00 · in 6h 49m" 两个时间点），标题不换行不截断（缩成 "Eating" 或放到副标题）；② 进行中卡片给进度环 0%→100% 更明显（现在环里是 "0" 与 "15%"，进制不统一），并说明 "until 05:18" 是"满 16 小时后的目标时间"；③ 手动 Start fast 与计划窗口的关系给一句提示（"手动开始，目标 16h，预计 05:18 结束；也会在 12:00 计划结束时自动结算"）。
- 证据：`.screenshots/e2e/fitness/07_home_fasting_card.png`、`21_fasting_active_home.png`、`26_home_after_logs.png`

### [严重度 P2] 两张体重趋势图都看不到「目标 72.0 kg」在哪，且 Weight 页与 Charts 页同一份数据画法/标签不一致
- 位置：Weight 页趋势卡（16/17 图）与 Charts → Weight trend（18/44 图）
- 现象：设了目标 72.0 kg 后，两处趋势图的 Y 轴都只围绕数据本身自适应（3 条记录时 78.5–80.5 kg），完全没有目标线或任何"离目标还差多少"的可视提示——"目标 72.0 kg" 只在左上角一个小 chip 里（17 图里这个绿色小 chip 几乎贴到 "7D" 按钮）。同一份数据两处画法不同：Weight 页是平滑贝塞尔曲线 + 渐变填充（16/17 图，3 个点被连成 S 形曲线，视觉上像"连续变化"，但实际只有 3 次称重、中间是插值），Charts 页是直线折线（18/44 图）；Y 轴刻度 Weight 页给 78.5/80.5 两端、Charts 页给 78.5/79.0/79.5/80.0/80.5 五档。同一天在 Weight 页 X 轴标 "Today"、在 Charts 页标 "Dec 17"。此外 Charts 的 90D 范围在 Weight 页不存在（只有 7D/30D/All），范围选项集合两处不一致。
- 复现：补录 12-13、12-15 体重 → Weight 页看趋势卡 → 返回点 Charts → Weight trend 看同一组三点。
- 建议：① 两张图都画一条虚线目标线 + "Goal 72.0 kg" 标注（目标超出当前 Y 范围时把范围扩到包含目标，或在底部贴边标注 "Goal 72.0 · 还差 6.6 kg"）；② 两处共用同一个图表组件（折线即可，或保留平滑但标明是拟合；Y 轴刻度策略一致），X 轴标签统一为日期（"Today" 可保留但两处一致）；③ 范围选项统一为 7D/30D/90D/All；④ 顺便修掉顶部 "All time" + "Goal 72.0 kg" + "7D/30D/All" 三段挤在一行——17 图里 "Goal 72.0 kg" 胶囊与 "7D" 之间几乎没有间距，窄屏/大字号会更挤。
- 证据：`.screenshots/e2e/fitness/16_weight_page_3entries.png`、`17_weight_page_all.png`、`18_charts_top.png`、`44_charts_7d.png`

### [严重度 P2] 点 "Workout check-in" 没有任何输入步骤就直接落库一条无内容运动记录，卡片上只有标题+大片空白相册区
- 位置：记录面板 → Exercise → Workout check-in〔36–37〕、Exercise 页〔38、40〕
- 现象：我在记录面板点 "Workout check-in" 后没有出现任何输入框/提交步骤，面板直接关闭回到首页，Meals/Exercise 行变成 "Exercise | 2 items · with photo"。Overview 当日详情 "Exercise: 2 times"，进入 Exercise 页后两张卡都叫 "Workout check-in"：一条 1:23 PM 带三点菜单，一条 1:19 PM 无照片却占着约 683px 高的空白卡区（40 图），两条在没加 note 前完全无法区分、也没有任何运动类型/时长/强度信息。Edit note 可以补文字（我补了 "Morning run 5K, 32min"），但流程是"先无内容落库、再去三点菜单补"，且补完笔记只是附在标题 "Workout check-in" 下的一行小字。
- 复现：记录面板 + → Exercise → Workout check-in（不输入任何内容）→ 回首页 → Overview → 点 Exercise「2 times」→ 看到两条无区分的 check-in，其中一条是空白卡。
- 建议：① "Workout check-in" 改为先弹轻量输入（快捷 chip：跑步/力量/瑜伽/走路 + 时长），或至少要求一句备注才保存；② 卡片标题用用户填的内容/类型图标，而不是千篇一律的 "Workout check-in"；③ 文字 check-in 不要保留空白照片区域；④ 同日多条运动合并为一张卡或显示总时长。
- 证据：`.screenshots/e2e/fitness/36_record_panel_exercise.png`、`37_exercise_text_dialog.png`、`38_overview_two_exercise.png`、`40_exercise_detail.png`、`43_exercise_with_note.png`

### [严重度 P2] 断食快速结束时进度显示 "0 days reached"、无任何解释——「断食达标」没进 Goal progress 的达标率体系
- 位置：Charts → Goal progress 底部 "Intermittent Fasting · 30 days" 卡片〔28〕
- 现象：13:18 点 Start fast，13:19 拍 Breakfast 触发 "Logged Breakfast · fast ended"（见上一条）。之后 Charts → Goal progress 的断食卡显示 `0, Intermittent Fasting · 30 days | 0 days reached`，没有任何"不足 1 小时的断食不计入"之类的说明（代码里 endFastNow 仅在 elapsed ≥ 60 分钟时记历史，属设计而非崩溃）；同时断食这一项只有一张文字小卡，没有与其它 4 项相同的环形百分比，也不在"Goal completion"总览里，对把断食当核心达标维度的用户来说"我开始了、结束了，进度却是 0"很不解。
- 复现：Settings 开断食 → 首页 Start fast → 立刻拍一餐（非饮料）→ Charts → Goal progress 滚到底看 "0 days reached"。
- 建议：① 断食卡做成与其它 4 项同样的环（"达成天数 / 记录天数"），并注明"断食满 X 小时才算达成"；② 不足 60 分钟的断食也给反馈（"本次 1 分钟，未达 16h 目标，不计入达成天数"），而不是静默不记；③ 把"断食达标"纳入 30 天总览。
- 证据：`.screenshots/e2e/fitness/21_fasting_active_home.png`、`23_after_photo_meal.png`、`28_goal_progress_bottom.png`

### [严重度 P2] 进食窗口期一拍餐就"自动结束断食"，snackbar 只说 "Logged Breakfast · fast ended"，没有 Undo 断食、也没有解释哪条规则触发
- 位置：首页 拍照记餐后的 snackbar〔23〕
- 现象：snackbar 快捷键只有 "Change meal" 和 "Undo"（Undo 撤的是这餐，不是断食），同时断食卡片从 "Fasting 13:18–05:18 · 0m elapsed" 变成 "Eating window · 13:19–20:00 · Starts at 20:00 · in 6h 40m"。我刚点 Start fast 又改了主意，是自动帮我结束的，但 snackbar 没说"非饮料餐食会自动结束当前断食"；如果用户是误点/误选餐别（如把饮料拍成 Snack），想回到断食态只能重新 Start fast（本次就会以 1 分钟被丢弃）。
- 复现：Start fast → 进食窗口期拍一餐 → 看 snackbar 与断食卡片变化。
- 建议：① snackbar 文案补充规则："Logged Breakfast · ended your fast (meals end fasting)"，提供 "Keep fasting" 撤销动作；② 断食进行中拍非饮料餐前先弹确认（"End fast now? / Log as eating-window meal"）；③ 饮料拍照不结束断食的规则也应在卡片/设置里说明。
- 证据：`.screenshots/e2e/fitness/23_after_photo_meal.png`、`26_home_after_logs.png`

### [严重度 P2] Name 编辑：点字段后光标停在文本中段、删除从中间挖字，直接输入把 "Leo" 变成 "LeoFriend"
- 位置：Settings → Profile → Name 弹窗
- 现象：默认值 "Healthy Friend"；点字段后连按 3 次删除得到 "HealtFriend"（光标在文本中段而非末尾或全选），再删 12 次剩 "Friend"，此时输入 "Leo" 得到 "LeoFriend"，保存提示 "Name saved"，设置行显示 "Name | LeoFriend"。第一次使用的人想整体替换名字很容易存错，且保存后 toast 不回显最终名字。
- 复现：Settings → 点 Name → 直接键入新名字 → Save。
- 建议：进入编辑时全选已有文本（或光标置末），并加清空按钮（×）；保存后 toast 显示最终名字（"Saved: Leo"）。
- 证据：`.screenshots/e2e/fitness/02_settings_top.png`（dump 文本）

### [严重度 P2] 首页 Weight 卡片目标区右上角的胶囊标签几乎读不出字（浅粉底 + 浅珊瑚字），只剩一个空的粉色药丸
- 位置：首页 WeightOverviewCard 目标区右上角 `_goalChip`（"62 days left"）
- 现象：深色主题下截到该胶囊区域 16513 个像素里 11484 个是底色 (255,179,177)（亮粉），文字用主色浅珊瑚（对比度极低），在 11 图和 21 图里肉眼只看到一条实心粉色圆角条，读不出 "62 days left"；而 `$U dump` 的无障碍文本里有 "62 days left"，说明字存在但不可见。同一个 `_goalChip` 的绿/红状态色（"Achieved"/"Expired"）在小字下也需复核。
- 复现：设 Weight goal → 首页滚到 Weight 卡片 → 看 "Weight goal" 行右侧胶囊。
- 建议：深色模式下胶囊用"深色底 + 高对比彩色字"或直接用浅色底+深色字，保证 12px 小字满足 4.5:1；顺带核对该组件在浅色/深色两种模式下三种状态（Days left / Achieved / Expired）的可读性。
- 证据：`.screenshots/e2e/fitness/11_home_scrolled_goal.png`、`21_fasting_active_home.png`

### [严重度 P3] 首次记录体重前 Adjust 的默认值是 60.0 kg，且没有"上一次体重/常用范围"提示
- 位置：首页 Today's log → Weight → Adjust 内联步进
- 现象：第一次点 Adjust 出现 `60.0 kg`；对 78 kg 的人要按 +0.5 三十多次（长按 1.5s 从 78.6 直接跳到 81.2，再回调），长按加速只有一档、松手即过冲。数值输入要"点数字"才知道可以敲键盘，界面上没有键盘/输入图标提示。好在 Log Weight 面板（从 Weight 页进入）有 −0.5/−0.1/+0.1/+0.5 快捷 chip，但首页 Adjust 面板没有这些。
- 复现：全新用户首页点 Weight 行 Adjust。
- 建议：首次记录默认用上一次（或 0.0 提示先输入）；步进根据当前值粗/细调节，长按松手不越过太多；在数字旁加"tap to type"小提示（或直接默认弹键盘）。
- 证据：`.screenshots/e2e/fitness/08_weight_log_sheet.png`、`09_weight_edit_dialog.png`

### [严重度 P3] 从记录面板补录历史日期时，体重自动回填"最新体重"而不是同级日期（提示文字说 "the latest weight is filled in"），语义可再明确
- 位置：Log Weight 面板 → 日期选择 12-15 / 12-13
- 现象：选择 12-15 后 `78.6 kg`（最新今天的值）被填入，下方小字 "No entry for this day, so the latest weight is filled in. Adjust it freely."；我实际是 79.3，需要手动改。提示是英文且小字（dump 在 1806 位置，显示为一行 89px 高）。回填"最近一次体重"比回填 0.0 合理，但健身用户更可能"比昨天涨/跌 0.2"，建议给"沿用今天 78.6 / 沿用上次 79.3"或 ±0.1 快捷。
- 复现：Weight 页 Log weight → 点日期选 12-15 → 看体重值与提示。
- 建议：回填最近一次（按时间而非"最新"），提示本地化且突出为"Used latest weight 78.6 kg — tap to change"；把 −0.5/−0.1/+0.1/+0.5 快捷键的语义说明（是相对当前值）显式化。
- 证据：`.screenshots/e2e/fitness/14_backfill_date_picker.png`、`13_log_weight_sheet.png`

### [严重度 P3] Charts → Weight trend 的 7D/30D/90D/All 切换后页面文本/图完全不变（Stats 仍是同一组），也没有范围说明
- 位置：Charts → Weight trend 顶部 segment
- 现象：先后点 7D、90D、All，`$U dump` 文本没有任何变化（`~Weight trend | 78.5 kg | ... | Dec 13 | Dec 15 | Dec 17` 与 Stats 行逐字相同），截图 18 与 19 大小逐字节相同（120360 bytes，仅状态栏时间不同）：标题下没有 "Last 7 days" 之类的范围副标题，Stats 的 Low/Avg/High/Change 也没注明是哪段范围；而 Weight 页同一数据有 "7D −1.8 kg vs. first entry in range / Last 7 days" 的说明。用户没法确认切换是否生效（我只有 3 个点都在 7 天内所以数据相同，但界面上没有任何"已切到 90D / 区间内无更多数据"的提示）。
- 复现：Charts → Weight trend → 分别点 7D、90D、All 并对比 dump。
- 建议：切换后在 "Weight trend" 标题旁或 Stats 标题显示当前范围（"Last 7 days · 3 entries"），并在无更多数据时提示 "No data before Dec 13"；选中的 segment 高亮更明显。
- 证据：`.screenshots/e2e/fitness/18_charts_top.png`、`19_charts_7d.png`、`44_charts_7d.png`（三张 dump 文本一致、文件同为 120360/121341 bytes 量级、图面相同）

### [严重度 P3] Overview List view 里 12-15、12-13 只显示体重，但同一天 Sleep/Water 未记录的图标（空心）也画出来，看起来像"记录过但未达成"
- 位置：Overview → List view 的 Dec 15 / Dec 13 卡片〔30〕
- 现象：Dec 13/15 只有体重，但卡片上仍显示 "Early sleep" 月亮空心图标与 "Water" 水滴空心图标；日历视图里 12-15 的圆环也只显示体重标记，但详情区 "Log this day" 与 "Weight: 79.3 kg" 之间大量空白（34 图）。用户（我）会困惑：那两天我到底打卡了没有？空心图标在 Today 卡与 Dec 15 卡里的含义不同（Today 的睡眠/饮水是实心绿勾，Dec 15 空心是没记录）。
- 复现：补录 12-15 体重 → Overview → List view → 看 Dec 15 卡片。
- 建议：未记录项直接隐藏或显示灰色 "Not logged" 文案而非图标占位；卡片右侧加"仅记录体重"标签；详情区空白可放"补记睡眠/饮水"快捷入口。
- 证据：`.screenshots/e2e/fitness/30_overview_list.png`、`34_overview_dec15.png`

### [严重度 P3] Goal progress 的达标率用"有记录的天数"作分母，表面 100% 会误导；记录前后切换有 "29 other days not logged"
- 位置：Charts → Goal progress（睡眠/饮水环与 Snack/Beverage 卡）
- 现象：空态（20 图）四个卡片都是 "No records in these 30 days yet"，但一旦今天打了 1 天卡，睡眠/饮水/零食/饮料全部 100.0%，副文案才写 "Based on 1 day with records · 29 other days not logged · On track: 1 day"；Snack/Beverage 是 "Control rate across 1 recorded days"。之后我在 12-13/12-15 只补录了体重，睡眠/饮水仍显示空态，但 Meal / Exercise 环变成 "33.3% · Based on 3 days with records"（3 天含只有体重的天），分母口径与睡眠/饮水（"Based on 1 day with records"=只有当天记了该项）不一致：一个按"有任意记录的天"、一个按"有该项记录的天"。同一页里 100% 与 33.3% 两个数字读者没法横向比较。
- 复现：先看 Goal progress 空态，记录 1 天全部项后看 100%，再对比 "Logging days" 的 33.3%。
- 建议：① 每个环显示双重信息 "今天/目标天数" 如 "1 / 30 days · 3%"，避免 100% 误导；② 统一分母口径并显示公式 tooltip（"达标率 = 达标天数 ÷ 已记录天数"）；③ 空态可给"开始记录"CTA。
- 证据：`.screenshots/e2e/fitness/20_charts_goal_progress.png`、`27_goal_progress_data.png`、`28_goal_progress_bottom.png`

### [严重度 P3] Share 分享卡的默认文案 "My health check-ins #Glow" 与卡片内容（体重、达标率）不匹配，且无"遮住体重"以外的细粒度隐私控制
- 位置：Share 页预览与系统分享面板〔31–32〕
- 现象：Share 预览卡包含 78.6 kg 体重与 On track ×4、1 meal、1 time，顶部有 "Hide weight / Hide notes" 开关（好的），点击 Share 后系统面板显示 "Sharing image" + "My health check-ins #Glow"，Share 按钮文字也是 "Share"（重复）。健身用户分享"减重打卡"最想突出的是"−1.8 kg / 62 days left / 目标 72 kg"，分享卡首页只给体重数字，目标进度与趋势曲线没上卡。
- 复现：Share → Today → Share → 看系统面板文字。
- 建议：分享卡默认主题增加"减重目标进度"版式（当前/目标/已减/剩余天数+趋势线）；分享文案可定制并带入关键数字（"−1.8 kg this week"）；Hide weight 改为"隐藏体重/隐藏饮食照片/隐藏备注"。
- 证据：`.screenshots/e2e/fitness/31_share_page.png`、`32_share_sheet.png`

### [严重度 P3] 断食设置弹窗：时长联动是对的，但时间轴看不出哪段是断食/进食，"跨天"只靠 "Next day 12:00" 文字
- 位置：Settings → Intermittent fasting 弹窗 / 时间滚轮〔04–06〕
- 现象：弹窗里 4 个预设（12:12/14:10/16:8/18:6）+ 起止时间滚轮 + 24h 刻度条。我把 start 从 20:00 调到 21:00，底部立刻联动 "15h fast · 9h eat"（好）；但 16:8 被选中时 24h 刻度条（只有 00/06/12/18/24 五个数字）上看不出哪段是 fast 哪段 eat，也看不出"20:00→次日 12:00"跨越了整天；"Next day" 仅出现在 "Fast ends: Next day 12:00" 这几个字里。开启后首页卡片（07 图）显示 "12:00–20:00"（进食窗口），与设置里的 "Fast starts 20:00 / Fast ends Next day 12:00" 一个用窗口、一个用断食区间，对应关系要脑补。
- 复现：Settings → Intermittent fasting → 点 16:8 → 点 Fast starts 滚轮改 21:00 → Done。
- 建议：时间轴用主色填充 fast 区间并标 eat 区间，跨天用箭头/虚线跨越 24 处；首页卡片与设置统一用同一组词（都用 Eating window 12:00–20:00 或都用 Fast 20:00→12:00）。
- 证据：`.screenshots/e2e/fitness/04_fasting_sheet.png`、`05_fasting_start_picker.png`、`06_fasting_on.png`

### [严重度 P3] 拍照记餐/运动没有"确认/类别"反馈，直接回首页；两秒内的照片无法补备注，只能去详情页三点菜单
- 位置：相机页 → Take a photo〔22–25〕；首页 snackbar〔23、25〕
- 现象：拍完直接回首页，snackbar "Logged Breakfast · fast ended"（餐）/"Logged Exercise"（运动），没有缩略图/餐名/备注入口；运动照片无类型。之后才能到 Overview → Exercise → 三点 → Edit note（3 步）补 "Morning run 5K"。对健身用户，运动照片最需要的是类型和时长，拍一张只有图片的 "Workout check-in" 没有训练量信息。
- 复现：首页 Snap to log → Take a photo → 看 snackbar；然后 Overview → Exercise → More actions → Edit note。
- 建议：拍照后 snackbar 直接给 "Add note" 快捷动作（单行内联输入），或拍照页在快门旁放"运动类型"chips；运动记录支持时长/距离/强度字段。
- 证据：`.screenshots/e2e/fitness/22_camera_meal.png`、`24_camera_exercise.png`、`25_after_photo_exercise.png`、`43_exercise_with_note.png`

### [严重度 P3] Overview 日历点击已过去日期 12-15，选中态/详情切换可见但 12-13 与 12-15 的圆环只有"体重"一种标记，日历上无法看出哪天记了哪几项
- 位置：Overview 日历视图〔29、34〕
- 现象：Dec 15 选中后详情显示 `Weight: 79.3 kg`，但日历格上 12-13/12-15 的圆环与 12-17 的圆环样式相同？截图中 12-17 有彩色环（体重+睡眠+水+餐+运动），12-15 也有环但看不出区别；没有图例说明环颜色/数量代表什么。
- 复现：Overview → 日历视图 → 对比 12-13、12-15、Today 的日期格。
- 建议：日期格用 5 个小点/小图标颜色编码（体重=红点、餐=橙、运动=绿...）或环的分段数表示记录项数；加一行图例；点击过去日期后 "Log this day" 按钮文案改为 "Add to this day"。
- 证据：`.screenshots/e2e/fitness/29_overview_calendar.png`、`34_overview_dec15.png`

## 亮点（值得保留的）

- **体重补录体验**：日期选择器自动回填最近体重并给解释（"No entry for this day, so the latest weight is filled in. Adjust it freely."），未来日期置灰不可选；Weight 页即时刷新 30D 对比（"−0.7 kg vs. first entry in range"）与 Avg/High/Low 统计。
- **一键打卡**：首页 Sleep / Water 的 Yes/No 与 Weight Adjust 内联步进非常快，5/5 计数器、本周打卡点（Mon–Sun 圆点）实时联动。
- **断食时长联动**：改起始时间即时显示 "15h fast · 9h eat"，预设 12:12/14:10/16:8/18:6 清晰；Start fast 的 Undo snackbar 和自动结算（拍照记餐结束断食）是很好的闭环尝试。
- **图表可读性与空态**：Weight trend 的 Y 轴刻度、Stats（Low/Avg/High/Change over period）与 Goal progress 的空态文案（"No meal records in the last 30 days. Once you log meals, Snack intake will show here."）都写得很清楚。
- **记录后跨页一致**：一次体重记录同时出现在首页卡片 / Weight 页 / Charts / Overview 日历+列表 / Statistics（3 days, 3 weight entries, 1/1 days）；拍餐后 Meals 行 "1 item · with photo" 与断食卡同步变化。
- **拍照即记**：快门 → 直接回首页并落库，snackbar 提供 Change meal / Undo，无多余确认步骤；Exercise 的三点菜单支持 Edit note / Delete。
- **训练相关**：Overview 进入 Exercise 当日页有 "Today" 快捷跳转与前后翻页、底部 "Pick from library / Take a photo" 快捷记录。

## 一句话总评

Glow 的"拍照 2 秒记一笔"和补录/统计联动做得很顺，目标与断食的闭环框架也在，但目前更像"记录工具"而非"减重教练"：目标进度只有天数与差值，没有速度/预计达成与目标线；断食状态卡标题被截断、规则（自动结束/不满 1 小时不计入）靠猜；「达标率」是二元打钩且分母口径不一，容易给出 100% 的虚假满足感；运动记录则几乎无内容可记。把"目标—进度—预测—反馈"这条主线做透，才能真正留住目标导向的健身用户。
