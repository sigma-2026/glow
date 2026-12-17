# busy 的真实使用报告（35 岁上班族/带娃，碎片时间，冲"底部半屏、两秒记一条"来的）

> 设备 emulator-5554，release 包 com.glow.app，深色模式，font_scale 1.0，英文界面；全程只读操作，未改任何源码。

## 使用路径
- `u reset` 全新起步 → 首页 0/5（`01_after_reset.png`）
- 点 `Snap to log` → 首次弹系统相机权限 → 允许 → 相机页 → 直接点快门 `Take a photo` → 回首页 1/5 + Snackbar `Logged Lunch / Change meal / Undo`（`02`–`04`）
- 未及时点 Undo，Snackbar 自行消失（`05`）；再拍一张后立刻点 `Undo`，回到 `Meals | Not recorded`、0/5（`06`–`08`）
- 首页 `Sleep: Yes`、`Water: Yes` 一键打卡；再点 `Sleep: No`、`Water: No` 改判（`09`、`10`）
- 点 `+`（More record options）→ 落在 `Log Weight`（`-- kg`）→ 点日期 `Dec 17, 2026` → 系统日历选 Dec 16 → `+0.5` → Save（`11`–`15`）
- 回首页核对、进 Overview 看 Dec 16 补记的体重（`16`–`19`）
- Weight 页 → 行 `More actions` → Delete → 确认弹窗 → 删除 → Snackbar `Deleted / Undo`（`20`–`23`）
- Overview 选 Dec 16 → `Log this day` → 记录面板（`Dec 16, 2026 · Lunch`）→ 切 Dinner → `Take a photo` → 相机（顶部 `Yesterday` 徽标）拍一张 → 回 Overview 出现 Snackbar（`24`–`27`）
- Meals 页 Dec 16：行 `More actions` → 健康标签 / 改备注（输入 `workout lunch` 保存）→ 删除 → 确认 → 删除（`28`–`37`）
- 回首页用内联体重步进 `+0.5` → `✓` 保存今日 60.5（`38`、`39`）
- 首页 Exercise 行连点 `Log` 两次 → 看 Exercise 页 4 条记录（`40`–`43`、`45`）
- `u stop` + `u launch` 杀进程重启 → 数据仍在（`44`）

## 发现与建议

### [P1] 首页 Exercise 的 `Log` 按钮没有防抖/去重，连点两下就多出两条重复运动记录，一次 Undo 只撤一条
- 位置：首页 Today's log → Exercise 行的 `Log`（`Workout check-in`）按钮
- 现象：点一次 `Log` 后 Exercise 从 `1 item` 变 `2 items`；紧接着再点两下（间隔约 0.8s），变成 `Exercise | 4 items`，Snackbar 仍只显示一条 `Logged Exercise | Undo`。点 `Undo` 只回退最后一条，仍剩 4 条。进 Exercise 页看到 4 张一模一样的卡片 `Workout check-in | 1:04 PM | More actions`，分不清哪条是哪条。对比：同页 Sleep/Water 有 600ms 防抖、重复点已选项是"删除"，记录面板体重 Save 有 `_busy` 锁，只有 `Log` 没有任何保护（`home_page.dart` → `exerciseNotifier.addExerciseCheckIn()` 直接追加）。
- 复现：首页 Exercise 行点 `Log` → 0.5 秒内再点一次 → 首页计数 +2 → 进 Exercise 页或看 `More actions` 列表。
- 建议：`Log` 加 600ms–1s 防抖 + 乐观锁；更符合心智的做法是像 Sleep/Water 那样"已打卡时再点=取消/改判"而不是无限追加；同一分钟内重复 check-in 合并为一条。Exercise 卡片补上可区分的时长/类型（如 "Workout check-in · 30 min"），否则 4 条同文案记录无法挑选删除。
- 证据：`.screenshots/e2e/busy/41_exercise_double_tap.png`、`42_after_one_undo.png`、`45_exercise_page.png`（dump：`[13] Exercise | 4 items`、`[09]–[12] Workout check-in | 1:04 PM | More actions`）

### [P1] Undo Snackbar 只有 6 秒，多个流程里"看到时已经没了"
- 位置：餐拍照保存后 Snackbar、Overview 补记返回后的 Snackbar、Meals 页删除 Snackbar、Weight 页删除 Snackbar（`showUndoSnackBarWithMessenger`，6s）
- 现象：`Logged Lunch / Change meal / Undo` 在 `04` 里还在；下一次 `u tap "Undo"` 已返回 `NOT FOUND: Undo`，截图 `05` 里条已消失、餐仍在（1/5）。同类情况在 `26→27`（Overview 补记晚餐的 Undo 消失）、`35→36`（Meals 删除 Undo 消失）复现；只有 `08` 那次用坐标 `tapxy 931 2014` 抢在消失前点中才成功。对"一手锅铲一手手机"的 busy 用户，6 秒内要读完 `Logged Dinner` + `Change meal` 并做出反应基本不可能，等于 Undo 形同虚设。
- 复现：`Snap to log` 拍一张，回首页后不用管，约 6 秒后 Snackbar 消失，无任何"最近删除/撤回"入口可找回。
- 建议：Undo 时长提到 10–15 秒且对餐/体重删除这类破坏性操作不自动消失（或至少 30 秒）；同时在记录列表行内提供常驻的撤销入口（如刚删的条目保留灰显 24h 可恢复），或把 Snackbar 改为可上滑固定的条。"Change meal" 与 "Undo" 两个动作并排放在 6 秒条里也过密，建议只留 Undo，改餐别走列表。
- 证据：`.screenshots/e2e/busy/04_after_shutter.png`、`05_after_undo.png`、`08_after_undo2.png`、`26_overview_after_backfill_meal.png`、`27_overview_after_undo.png`、`35_meal_after_delete.png`

### [P2] 第一次点 `Snap to log` 被系统相机权限弹窗打断，"两秒记一条"的第一印象直接破功
- 位置：首页 `Snap to log | One photo, logged in 2 seconds` → 相机页
- 现象：`u tap "Snap to log"`（t≈408.9s）后屏幕上出现的是 Android 权限框 "Allow Glow to take pictures and record video? / While using the app / Only this time / Don't allow"，而不是相机；点 `While using the app`（t≈426.6s）后才进入取景页（t≈430.8s）。从按按钮到能按快门跨了 20 多秒（含工具延时），按钮上的 "logged in 2 seconds" 与承诺不符；且按钮文案完全没提"会先要相机权限"。
- 复现：`u reset` 或首次安装后点首页 `Snap to log`。
- 建议：引导页/首次启动时前置申请相机权限并说明用途；或在 `Snap to log` 旁预留"不想给相机权限？用文字/相册记录"的降级入口（写一行也算打卡，不必被迫授权）；首次点 `Snap to log` 前加一句半屏内说明再触发系统弹窗，避免系统弹窗在无上下文时出现。
- 证据：`.screenshots/e2e/busy/02_snap_camera.png`、`03_camera_ready.png`

### [P2] 体重删除弹窗写 "This can't be undone."，删完却弹出带 `Undo` 的 `Deleted`——文案与行为自相矛盾
- 位置：Weight 页 → 行 `More actions` → `Delete` → 确认弹窗
- 现象：弹窗正文 `Delete this weight entry? / Dec 16 · 60.5 kg / This can't be undone. -> Cancel / Delete`；按下 Delete 后 Snackbar 显示 `Deleted | Undo`。我刚因为"不能撤销"而犹豫，转头它又能撤销，信任感被削弱。对比 Meals 删除弹窗写的是 `You can undo right after.`——两个模块文案不一致。
- 复现：Weight 页 → 任一行 `More actions` → `Delete` → 看弹窗 → `Delete` → 看 Snackbar。
- 建议：统一为可撤销文案（与 Meals 一致改成 "You can undo right after."），或若确实不可撤销则去掉 Snackbar 的 Undo 按钮；建议所有删除确认弹窗用同一套 `Delete this {module} entry?` + 可撤销说明。
- 证据：`.screenshots/e2e/busy/22_weight_delete_dialog.png`、`23_after_weight_delete.png`、`34_meal_delete_confirm.png`

### [P2] 补记昨天的餐，卡片上却显示"今天此刻"的时间（1:01 PM），像是昨天中午 13:01 吃的
- 位置：Meals 页 Dec 16 的餐卡；Overview Dec 16 的 Meals 条目
- 现象：从 Overview 选 Dec 16 → `Log this day` → 相机拍一张（相机顶部有 `Yesterday` 徽标），回到 Meals 页 Dec 16 显示 `Dinner | 1:01 PM | workout lunch`，Overview Dec 16 `Meals: 1 meal` + 缩略图（`26`）。1:01 PM 是我今天实际操作的时刻，被当成了昨天晚餐时间展示。目标用户补录时很常见"昨晚吃了啥"，显示成今天的时间会让回顾/分享图表时误读（`meal_provider._saveOptimistic` 里 `createdAt: now`、`date: actualDate`，卡片取 `createdAt` 显示时间）。
- 复现：Overview → 选昨天 → `Log this day` → 拍一张 → 回 Meals 页看该条时间。
- 建议：补记（date != today）的条目时间位改显示"补记 · Yesterday"（或 `Added today · for Dec 16`），不要让 `createdAt` 冒充用餐时间；若要做餐时统计，另给一个可选的"用餐时间"字段（默认留空），别用创建时间。
- 证据：`.screenshots/e2e/busy/25_camera_yesterday_badge.png`、`26_overview_after_backfill_meal.png`、`28_meal_page_dec16.png`、`33_meal_after_note_save.png`（dump：`[09] Dinner | 1:01 PM`）

### [P2] 记录面板保存体重后不停留，自动跳到下一个未记类型 `Log Exercise`，且面板内保存没有任何 Undo
- 位置：`+` → 记录面板 → Weight → Save
- 现象：我只想补记昨天（Dec 16）的体重：点 `+0.5` → `60.5 kg` → `Save`。面板没有关闭，而是原地刷新成 `Log Exercise`（日期仍是 `Dec 16, 2026`，`Take a photo` / `Workout check-in` 大按钮已在眼下，`15_after_weight_save.png`），只给一条 2 秒的 toast `Weight logged`，**没有 Undo**。手一滑就会点到 `Workout check-in` 立刻多一笔昨天并不存在的运动（Exercise 在 sheet 里没有确认步）。`stayOpenForNext` 对"只补一项就回去带娃"的 busy 用户是反效率的强制连记。
- 复现：`+` → Weight → 调值 → Save → 观察面板自动切到 Exercise。
- 建议：保存后默认收起面板并回首页（带与餐一致的 Snackbar + `Undo` + `Change ...`）；若保留连记，把自动跳转改为可选（Save 后显示 "Weight logged · 再记一项？" 两个按钮），并在面板内 toast 加 `Undo`；至少不要跳到带一键即记按钮的 Exercise，避免误记。
- 证据：`.screenshots/e2e/busy/14_weight_set_yesterday.png`、`15_after_weight_save.png`

### [P2] 补录入口藏在 `+` 里的日期文字上，且要过四级；首页没有任何"昨天/补记"的可见入口
- 位置：首页底部 `+`（More record options）→ sheet 顶栏日期 `Dec 17, 2026` → 系统日期选择器
- 现象：想补昨天的卡，首页 4 个入口（Charts/Overview/Share/Settings）和底栏 `Snap to log`/`+` 文案都没有"昨天/补记"字样，`+` 的可访问名只是 `More record options`。实际路径：`+` → 发现顶栏有行不起眼的 `Dec 17, 2026`（`11`）→ 点开是整屏 Material 日历（`12`）→ 手点 16 号 → `OK`（4 次点击）→ 再选类型。或绕道 Overview → 点 16 号 → `Log this day`（`17`→`18`→`24`）同样 3–4 步。日期选择器没有 `Yesterday / 前天` 快捷 chip，且标题 `Dec 16, 2026 · Lunch` 里的餐别下拉和日期是两个不同的点击区域，容易点错。另：`+` 首次落点是 `Log Weight` 而不是刚被相机拍过/最常记的餐，`_firstUnrecordedType()` 对 fresh user 落点不稳定。
- 复现：`u reset` → 首页 → 找补记昨天的入口。
- 建议：首页 Today's log 卡片右上或日期副标题加 `Yesterday` 切换/`补记昨天` 小入口，一点直达 `showGlowRecordSheet(initialDate: yesterday, initialType: meal)`；日期行改成可点左右箭头的 `‹ Dec 17 ›`（单击前后天，长按/点日期才开日历），并加 `Yesterday / 前天` 快捷 chip；`+` 的 label 与按钮加副文案 `More record options · 补记`。
- 证据：`.screenshots/e2e/busy/11_record_sheet.png`、`12_date_picker.png`、`13_sheet_yesterday.png`、`17_overview.png`、`18_overview_dec16.png`、`24_sheet_from_overview_backfill.png`

### [P2] 睡眠未记录时的提示 `Asleep before 00:00 (after midnight)` 语义自相矛盾，busy 用户看不懂"要几点前睡"
- 位置：首页 Today's log → Sleep 行未记录态
- 现象：dump 原文 `[17] Sleep | Not recorded · Asleep before 00:00 (after midnight)`。`before 00:00` 和 `(after midnight)` 放在一起互相打架；且"00:00 前睡着"是把目标时间（默认 sleepHour=0.0 即午夜）直接拼进文案，用户无法从这句话读出"今晚几点前睡算达标"。对比同页 Water 行提示是清楚的 `Not recorded`。
- 复现：首页未记睡眠时看 Sleep 行的灰色小字。
- 建议：改成目标导向的人话：`Target: asleep by 12:00 AM` / 或按已设目标动态显示 `Target 11:00 PM`；目标为 0:00 时写 `Sleep before midnight`，不要出现 `00:00 … (after midnight)` 这种拼接；未设置目标时就不显示目标文案。
- 证据：`.screenshots/e2e/busy/01_after_reset.png`、`16_home_after_yesterday_weight.png`（dump 原文见上）

### [P2] 总览里改/删一条补记记录要跨 4 个页面层级；Overview 日详情本身没有任何编辑/删除动作
- 位置：Overview → 选 Dec 16 → 点 `Weight: 60.5 kg` 或 `Meals` 条目 → 模块页 → 行 `More actions` → 菜单 → `Delete` → 确认弹窗
- 现象：Overview 的日详情只是只读列表，点 `Weight: 60.5 kg` 被带去 Weight 页（`19`），要删得再点行 `More actions`（`20`）→ `Delete` → 弹窗（`22`）→ `Delete`；餐则要走 Meals 页 → `More actions`（`29`）→ `Delete` → 弹窗（`34`）。我在 Overview 已经明确看到"这条补记错了"，却要离开 Overview 绕一大圈，且从 Weight 页返回后 Overview 选中日期是否保留需要重新点。删除体重后 Overview Dec 16 显示 `Nothing logged this day`（`37`），证明数据是对的，但操作成本太高。
- 复现：Overview → 选昨天 → 点 `Weight: 60.5 kg` → `More actions` → `Delete` → `Delete`。
- 建议：Overview 日详情每条记录行尾加 `More actions`（编辑/删除）直接操作，不必跳模块页；或支持左滑删除 + Undo；删除统一走一个 `Delete N items?` 轻确认，不要在 4 层之后再弹确认弹窗。
- 证据：`.screenshots/e2e/busy/18_overview_dec16.png`、`19_weight_page.png`、`20_weight_row_menu.png`、`29_meal_row_menu.png`、`34_meal_delete_confirm.png`、`37_overview_after_meal_undo.png`

### [P3] 首页 Today's log 卡片第一行是"Choose a windowsill herb"（香草/标本册）——对忙碌用户是噪音
- 位置：首页 `Today's log` 卡片顶部（`01` 空态、`44` 满 5/5 后仍在）
- 现象：满 5/5 时卡片第一行仍占着 `Choose a windowsill herb. It joins your herbarium when it matures — then pick the next one`，两个语义节点；`herbarium / windowsill herb / matures` 词汇与"记一笔"毫无关系，忙碌用户第一眼会问"这是干嘛的"。核心 5 项记录反被压到屏幕中下部。
- 复现：`u reset` → 首页。
- 建议：香草卡收成 Today's log 卡片底部一行小入口（"🌱 今日小植物 · 已种 1/30"）或仅在 5/5 全满后展示作为奖励；文案换成动词 "Plant today's herb"，去掉 `herbarium/matures` 术语直出。
- 证据：`.screenshots/e2e/busy/01_after_reset.png`、`44_after_relaunch.png`

### [P3] 首页内联体重步进默认 60.0 kg 占位，不动箭头就无法保存（真实体重 60.0 的用户存不进去）
- 位置：首页 Weight 行 `Adjust` → 展开内联步进 `−0.5 − 60.0 kg + +0.5 ✓`
- 现象：`38_inline_weight_stepper.png` 里无体重历史时显示 `60.0 kg`，但要先点任意箭头才会激活保存，不点就点 ✓ 会 toast `Adjust the weight first`（`recordWeightAdjustFirst`）。若用户恰好 60.0 kg，被迫先 +0.5 再 −0.5 才能存；对想"两秒随手记"的人是额外三下。另外 `60.0` 作为全新账户的默认值很"假"，容易在没看数字的情况下直接把 60 存成第一条体重。
- 复现：首页 Weight 行 `Adjust` → 直接点 `✓` → 读 toast。
- 建议：全新用户默认显示 `-- kg` + `Tap to enter` 直接拉起数字键盘或滚轮，不预填 60.0；若必须用步进，把当前显示值视为有效值（直接点 ✓ 存 60.0），或把首条体重引导到 `+` 面板的大数字编辑器。
- 证据：`.screenshots/e2e/busy/38_inline_weight_stepper.png`、`39_home_weight_saved.png`

### [P3] 记录面板底部 5 个类型 Tab 的顺序与首页、常见使用频率不一致；`Done` 只有小圆点
- 位置：记录面板底部 `Log to`：`Meals / Weight / Exercise / Sleep / Water`
- 现象：首页 Today's log 顺序是 `Weight / Meals / Exercise / Sleep / Water`，面板是 `Meals / Weight / ...`（enum 顺序），两处不一致；且已记过的 Tab 只靠一个极小的圆点和 a11y 的 `, Done` 后缀区分，`13_sheet_yesterday.png` 切到 Dec 16 后圆点全部正确消失——逻辑对了，但视觉太弱，busy 用户一眼看不出"昨天还没记"。
- 复现：`+` 打开面板 → 看底部 `Log to` 行 → 点日期切到 Dec 16 → 圆点变化。
- 建议：统一顺序（按首页或使用频率），已记过的 Tab 用对勾角标/浅填充 + 文字 `Done`，未记过的用空心圆点；切日期后加一行 `Dec 16 · 0 of 5 logged` 汇总。
- 证据：`.screenshots/e2e/busy/11_record_sheet.png`、`13_sheet_yesterday.png`

### [P3] 编辑备注对话框里键盘弹出后仍显示 IME 工具栏，`Save` 是否可点要碰运气
- 位置：Meals 页 → `More actions` → `Edit note` → 输入
- 现象：`u type "workout lunch"` 后 `u key back` 没能收起键盘（`32_edit_note_after_keyboardback.png` 仍可见键盘区域），Save 靠坐标/语义才点到；对话框在小屏 + 键盘下被压得只剩半截。
- 复现：Meals 页 → `More actions` → `Edit note` → 输入文字。
- 建议：对话框改为 `SingleChildScrollView` + 键盘动作键 `done` 收起键盘；备注支持多行与字数上限提示（当前无）。
- 证据：`.screenshots/e2e/busy/30_edit_note_dialog.png`、`31_edit_note_typed.png`、`32_edit_note_after_keyboardback.png`、`33_meal_after_note_save.png`

## 亮点（值得保留的）
- **主路径真的快**：首页点 `Snap to log` → 相机快门 → 自动回首页，不用点"保存"、不用确认；相机页底部大字提示 `Shoot and it's logged — no extra save`、`One tap is all it takes — no confirmation needed` 减少犹豫。从点快门到 Snackbar `Logged Lunch` 只要几秒（首次权限弹窗除外）。
- **一键打卡 + 撤销成对出现**：Sleep/Water 的 Yes/No 分段点一下即变 `On track/Off track`，重复点已选项=取消并带 Undo（`09`、`10`），600ms 防抖没造成重复；餐拍照、体重删除、餐删除都有 `Undo` Snackbar（问题只在 6 秒太短，见 P1）。
- **补记日期的正确性细节做得好**：记录面板切到 Dec 16 后底部 Tab 的 `Done` 标记全部清空；相机页顶部显示 `Yesterday` 徽标（`25`）；补记昨天的体重不计入今天的 `Today's log`（仍 3/5，`Weight | Not recorded`），首页体重卡显示 `Last record: Yesterday`（`16`）；Overview 的 18–31 号未来日期在日期选择器与日历上都置灰（`12`、`17`）。
- **Overview 日详情与模块页联动准确**：Overview 选 Dec 16 正确显示 `Weight: 60.5 kg`、`Meals: 1 meal` + 缩略图（`18`、`26`）；删除后变 `Nothing logged this day`（`37`）。
- **餐卡 `More actions` 完整**：`Good ✓ / Okay ○ / Poor ✗` 健康标签、`Change meal type`、`Edit note`、`Delete` 齐全，改完备注卡片立刻显示 `Okay | Dinner | 1:01 PM | workout lunch`（`33`）。
- **杀进程重启数据完整**：`u stop` + `u launch` 后首页依然是 `5 / 5`、`Weight | 60.5 kg`、`Meals | 1 item · with photo`、`Exercise | 4 items`、`Sleep/Water | Off track`（`44`），本地 SQLite 持久化可靠。
- **空状态与人话文案**：体重页无记录时 `No weight entries yet` + `Current weight --`（`23`）；记录面板 `No weight on record yet — tap an arrow to set your weight`、`Take a photo · Shoot and it's logged` 等都很友好。

## 一句话总评
"拍照即记 + 一键打卡 + 截图级快的首页"确实对得起"两秒记一条"，补日期的正确性也靠得住；但 Exercise `Log` 连点会翻倍记假数据、Undo 只有 6 秒基本摸不到、补记入口藏在 `+` 的日历里、体重保存后强制跳 Exercise 且无 Undo——把这几处"手滑成本"堵上，忙人才能真敢单手用。
