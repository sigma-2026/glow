# designer 的真实使用报告

> 角色：一名目标用户兼苛刻的视觉/交互设计师。所有结论均来自在模拟器上真实操作并逐张看图；证据在 `.screenshots/e2e/designer/`。
> 说明：设备排队约 2 小时才拿到锁，实际设备使用约 15 分钟。路径：全新重置 → 首页空状态 → 相机 → 首页有数据 → 饮食页/照片查看/更多操作 → 记录面板（体重/运动/睡眠/饮水/中文）→ 日期选择器 → Charts（空/有数据/达标率）→ Overview（日历/列表）→ Share（英/中，浅/深）→ Settings（上/中/下）→ 外观 Light/Dark → 语言简体中文 → 香草园 → 首页内联体重步进。真实短板外的区域（其它语言、2× 字体、长列表、导出/导入、断食卡片）未在设备上验证，未写入发现。

## 使用路径
- `reset` 全新状态 → 首页空状态（`01_home_empty.png`）；顶部四图标 Charts / Overview / Share / Settings 只能读屏得知
- `Snap to log` → 系统相机权限 → 相机页（`02_camera.png`）→ 快门 → 首页 `1/5`（`03_after_photo_home.png`）
- 点 Meals 行 → 饮食页（`04_meal_page.png`）→ 点菜品卡 → 全屏照片查看（`05_meal_detail.png`）→ More actions 底部菜单（`06_meal_more_actions.png`）
- `+` More record options → 记录面板 Weight/Sleep/Exercise/Water（`07`–`10`）→ 点 "Yes, enough" 记饮水（`11`）
- Charts：Weight trend 空状态（`12`）、Goal progress 无数据（`13`）；Overview 日历（`14`）/列表（`15`）
- Share 页（`16`）→ 点 Hide weight（`17`）
- Settings 顶部/中部（`18`/`19`）→ Dark mode 弹窗（`20`）→ Light（`21`/`22`）→ Dark（`21_settings_dark`/`23`）
- 首页内联体重微调：展开（`24`）→ +0.5 ×2（`25`）→ Save（`26`）
- Charts 有数据：体重趋势（`27`）、达标率（`28`）；Overview 深色有数据（`29`）；Share 深色（`30`/`31`）
- 语言选择器（`32`）→ 简体中文：Settings（`33`）、首页（`34`）、香草选择面板（`35`）→ 种下罗勒（`36`）→ 记录面板中文（`37`/`38`）→ 日期选择器（`39`/`40`）→ 分享页中文（`41`）→ Settings 底部（`42`）
- 设备约 15 分钟后按协调者要求收尾并释放锁（未还原语言/深色；app 状态保持简体中文+深色+罗勒）

## 发现与建议

### [P1] 首页顶部四个功能入口只有 28px 线框图标、无文字无分组，前两个语义歧义最大
- 位置：首页 AppBar 右上 `Charts / Overview / Share / Settings`
- 现象：四个等权 `IconButton`（各 126px 命中区）挤在右侧，`insights_outlined`（柱/折线图标）和 `list_alt_outlined`（清单图标）与下方"饮食/运动/睡眠/饮水"列表行的视觉语言高度相似，新用户第一眼无法分辨哪个是图表、哪个是日历总览。没有 App 名/页标题在 AppBar 左侧，整条栏左边是空的。
- 复现：打开首页看右上角。
- 建议：① 左侧放 "Glow" 品牌字或当天日期，右侧最多保留 2 个高频入口（Settings + Share）；② Charts/Overview 改成带文字的分段或收进一个 "More" 菜单；③ 图标语义替换：Charts 用 trend 型图标而非 insights，Overview 用 calendar_month。
- 证据：`.screenshots/e2e/designer/01_home_empty.png`、`c01_top.png`

### [P1] 首页五行"今日记录"的右侧操作层级混乱：每行结尾控件样式各不相同，且有 3 种大小写/文案规则
- 位置：首页 Today's log 卡片（Weight / Meals / Exercise / Sleep / Water 行）
- 现象：Weight 右侧是浅棕胶囊 "Adjust"；Meals 是一个圆形相机图标；Exercise 是文字胶囊 "Log" + 一个相机圆钮（两个入口并排）；Sleep/Water 是两个裸圆钮 "Yes"/"No"，没有图标，文案与行标题重复（"Sleep | Sleep: Yes"）。一行里出现 4 种完全不同的末尾控件语法和 3 种高度（115/116/105px），扫视时眼睛找不到节奏。
- 复现：首页空状态与有数据状态对比。
- 建议：统一为一种语法——右端最多一个 40px 主操作按钮 + 行尾 chevron；Sleep/Water 用 ✓/✗ 图标按钮替代 "Yes/No" 文本（或改短为图标+读屏 label）；Exercise 把 "Log" 和相机合并成一个按钮（默认相机，长按/次级图标出无图打卡）；"Adjust" 在未记录时改回动词 "Log"，已记录才叫 "Adjust"。
- 证据：`.screenshots/e2e/designer/c01_rows_light_empty.png`、`c36_rows_zh_done.png`

### [P1] 首页第一屏"香草"区块占 260px 高、强视觉重量，却没有说明它和"今天记了吗"的关系；空状态文案是一句术语墙
- 位置：首页 Today's log 卡片头部
- 现象：空状态写 "Choose a windowsill herb. It joins your herbarium when it matures — then pick the next one"（30 个词，含 herbarium / matures / windowsill 三个新术语），下面是一片留白 + 小按钮 "Choose a windowsill herb"；而真正的"今日记录" 5 行被压到首屏下半；种下罗勒后头部变成 "罗勒 1/30" 一行小字，植物插画很小，视觉上撑不起它占据的高度。头号卖点"植物"在第一屏反而最不起眼。
- 复现：全新状态首页 → 种下罗勒 → 回首页对比。
- 建议：① 把主操作按钮做大（主色填充），空状态植物区缩到 120px 内并删掉副标题，只保留 "种一株香草"；② 成熟机制改为进度条+一行 tip（"记满 30 天就能收进标本册"）；③ 有植物时把它画大（占卡片 1/3 高）并显示今日是否浇水/生长的进度环，让它成为首页真正的"脸"。
- 证据：`.screenshots/e2e/designer/01_home_empty.png`、`36_home_herb_planted_zh.png`、`36a_zh_summary_zoom.png`

### [P1] 首页底部主按钮是一颗 817×152 的珊瑚色长胶囊，但最常用的 5 个 1-tap 操作都在它上面；同时二级页全部把返回键放在左下角
- 位置：首页 bottom bar；Meals/Charts/Overview/Share/Settings 左下角
- 现象：底部条左边 "Snap to log" 巨按钮 + 右边一个 `+` 圆钮；"Snap to log" 副标题 "One photo, logged in 2 seconds" 在按钮内换行到第二行变成小字，和主文案字号差太大，像贴上去的。二级页统一是左下角圆形 `arrow_back`，和 Android/Material 左上角惯例相反，单手从右往左划返回时拇指够不到；且左上角留空，右下角是主操作按钮——三处"返回/关闭/主操作"位置在每页都不一样（Charts 左下箭头、记录面板右上 X、照片查看底部中间）。
- 复现：从首页进入任一二级页看左上角。
- 建议：二级页返回统一到左上角（IconButton ← ），主页右上的 4 个入口同步保留；底部主按钮只保留主文案，副标题移到按钮上方一行小字；`+` 用描边圆形以示次级。Snap to log 的 2 秒承诺可放在打开相机时的 HUD 提示里。
- 证据：`.screenshots/e2e/designer/c01_bar.png`、`04_meal_page.png`、`12_charts_empty.png`、`05_meal_detail.png`

### [P1] 分享卡的"四个指标格子"和"体重"卡片上下关系倒置；未记录项在分享图上显示为灰色 "Not recorded / Early sleep" 两行，发给朋友像失败截图
- 位置：Share 分享卡
- 现象：分享卡顶部 "GLOW / Today's check-in / Thursday, December 17, 2026"，但没有用户身份或"今天完成了几项"的总览（3/5 只在首页有）。体重占最大面积（"Weight 61.0 kg"）是主角，这点对；但下面 4 格（Early sleep / Water / Meals / Exercise）是：**数值/状态在上一行、类别名在下一行**（"Not recorded / Early sleep"），且 4 格里有 2 格是空态 "Not recorded" 仍占满格，稀释了信息密度，也让"发出去给别人看"显得像未完成的截图。字号上 "Not recorded" 比类别名更大更深，视觉重心落在"没记"上而不是"记了什么"。中文版同类问题：`未记录 / 早睡`、`未记录 / 运动` 同样两行。
- 复现：Share 页（有 1 条饮食 + 1 条饮水时）看预览卡；Settings 语言切简体中文再看。
- 建议：① 4 格改为"图标 + 类别名（小字）+ 状态（大字）"，未记录合并为一行 "未记录：早睡 · 运动" 或直接省略空格；② 分享卡头部加一句总览（"今日 2/5 · 饮食 / 饮水"）；③ 加一个可隐藏的"今日小记"字段和默认心情语，让图片像"我的一天"而不是数据库导出；④ 深色模式下预览外面是深底、卡内是浅奶油底，断层明显，建议预览外框加暖灰描边/阴影过渡。
- 备注：验证了 "Hide weight" 开关是生效的——打开后体重块从卡中移除、版面仍完整（见 `17`），功能正确。
- 证据：`16_share.png`、`17_share_hide_weight.png`、`30_share_dark.png`、`31_share_dark_bottom.png`、`c16_tiles3.png`、`c16_header2.png`、`c16_share_bottom.png`、`41_share_zh_dark.png`

### [P1] 深色模式没有真正的"暖调暗色"层级：卡片/背景/文字挤在同一亮度区间，分享页在白卡与深底间割裂
- 位置：首页 / Overview / Share 全页；Settings → Dark mode
- 现象：切到 Dark 后，首页背景变成纯近黑（#121212 左右），卡片仍是深灰圆角矩形，没有暖色层级；可对比：顶部 "Good afternoon" 灰字、大标题白字、卡片内 "Not recorded" 灰字——都挤在同一亮度区间。更明显的问题：分享卡在深色界面中预览是一张纯白卡（`30_share_dark.png`），周围深底+珊瑚色 "Share" 按钮红色偏暗（`c30_share_top.png`），红底白字对比不够。Charts 的 "Goal progress" 卡片在深色下空状态和图例灰字发闷。Light 模式下卡片是纯白 + 奶油底（#FFFBF6），层次比 Dark 清楚得多。
- 复现：Settings → Dark → 首页 / Share / Charts。
- 建议：Dark 下卡片用 `#1E1B19` 暖深灰 + 细描边 `#2C2825`，页面底 `#141210`；正文主色用 `#F2ECE6`，次级 `#A79F98`；珊瑚主按钮在深色下加深填充（coralDeep）配白字；分享卡外框在深色下加 0.5px 白色 12% 描边 + 投影。
- 证据：`23_home_dark.png`、`23a_home_dark_top.png`、`23b_home_dark_rows.png`、`23c_home_dark_bottom.png`、`30_share_dark.png`、`c30_share_top.png`、`21_settings_dark.png`

### [P1] 中文环境下多处文案不自然 + 半角标点混入中文
- 位置：中文首页、记录面板、香草面板、无障碍标签
- 现象：① 首页香草空状态 "选一株窗台香草. 长成后会收进标本册，再选下一株" —— 半角句号 `. ` 接中文；② 香草面板的遮罩无障碍名是 "纱罩"（Scrim 的机器直译，中文读屏用户会懵）；③ 首页记录行 "睡眠 | 未记录 · 00:00前睡觉 (次日凌晨)" 用半角括号，且"次日凌晨"含义不清；④ "饮食: 拍张照" 行内重复 "饮食"；⑤ 记录面板底部 "记录到" 下的 5 个 tab "饮食, 完成" 是读屏分词而非视觉标签，但无障碍标签中"完成"状态混入到主名里；⑥ Settings 里 "启动即进拍照 | 打开应用直接进入取景，拍完即记" 很自然，说明文案质量参差不齐。
- 复现：切换 简体中文 看首页和香草面板。
- 建议：全量跑一遍 zh-CN 文案 lint（全角标点、"纱罩"→"遮罩"、一致性检查），把 "次日凌晨" 改成 "前一天 24:00 前入睡"之类直白说法；tab 的完成态改为单独 `selected` 语义不在 label 里。
- 证据：`34_home_zh_dark.png`、`34a_zh_top.png`、`35_garden_sheet_zh.png`、`37_record_sheet_zh.png`、`33_settings_zh_dark.png`

### [P2] 记录面板还是"点一行即提交"：Sleep/Water 点卡片会立刻记录并关面板，没有二次确认也没有可见的"已选"状态
- 位置：记录面板 Sleep / Water 两个大卡片
- 现象：点 "Slept well..." 或 "Yes, enough" 后，面板直接关闭回到首页，仅卡片上的 `1/5` 数字 +1，用户没有机会纠正；同屏又没有"这项已记录过"的视觉提示。下方灰色小字 "One tap is all it takes — no confirmation needed" 是产品在解释设计，而不是 UI 自己在说话。
- 复现：首页 `+` → Sleep → 点第一项 → 立刻回首页。
- 建议：卡片右侧加勾选/选中态（若今天已记录显示"今日已记 · 早睡 ✓"并允许反选），或改为点选后出现底部"保存"主按钮；删除那行解释性灰字。
- 证据：`08_record_sleep.png`、`10_record_water.png`、`11_home_after_water.png`

### [P2] 记录面板默认落在 Exercise 而不是 Weight（点 `+` 进入时），类型 tab 的"已完成"只有一个 5px 小圆点
- 位置：记录面板底部 tab 行
- 现象：空状态首次打开默认是 `Log Weight`（OK），但记录一次后再次打开会停在 Exercise（状态记忆）。底部 tab 的 "已完成" 状态只是一个极小圆点，几乎看不见（圆点位于图标下方 4px 处），和主选中态（粉色胶囊）视觉权重量级差很多，用户需要仔细找才看得出哪几项做过。
- 复现：首次打开 `+`（Weight）→ 关闭 → 再次打开看到 Exercise。
- 建议：tab 上做过项的图标改实心 + 小勾角标；保持首次默认落在 Weight（最高频手动项）或上次位置但加明显记忆提示。
- 证据：`07_record_sheet.png`、`37_record_sheet_zh.png`

### [P2] 记录面板的日期选择器是 Material 默认样式，和品牌视觉割裂；"只读到今天" 的下个月按钮是禁用灰但没有说明
- 位置：面板日期 → 日期选择弹窗
- 现象：弹窗是标准 Material DatePicker：圆角、字体、主色都是默认紫蓝的替代品（实际是品牌色但排版是默认样式），日期圆点 126px，标题 "选择日期 | 12月17日周四"，右上切换输入模式图标，和产品其他页面的暖奶油体系气质不一致。不能选未来日期是对的，但"下个月"灰掉没解释。
- 复现：`+` → 点顶部日期。
- 建议：替换为自绘月历卡（沿用产品 20px 圆角、Inter Tight 标题、珊瑚选中圆），或直接复用数据总览里的自定义日历组件；禁用未来日期时在副标题加一句 "不能记录未来"。
- 证据：`39_date_picker.png`、`40_sheet_date_changed.png`

### [P2] Charts 的 "Goal progress" 页信息密度过高、术语拗口且空数据时显得像"考卷"
- 位置：Charts → Goal progress
- 现象：顶部 "Goal completion over the last 30 days"，下面每个指标是一张卡：标题 "00:00 (after midnight) completion rate" / "1 L completion rate" / "Snack control"，再下面是 "100.0% | Based on 1 day with records | 29 other days not logged | On track: 1 day | Off track: 0 days"——五段英文用竖线串在一起，信息密度大、排版挤、还带 "100.0%" 的小数点后精度。有数据的 28 图里 "1 L" 为 100.0%，但 "00:00 (after midnight)" 完全无记录时写 "No records in these 30 days yet"，与旁边 100% 并置，"没记也是 100%" 的读法很困惑。
- 复现：Charts → Goal progress（有 1 条饮水记录时）。
- 建议：每个指标改为"标题 + 一个环形/条形 + 一句自然语言"（如 "过去 30 天你有 1 天饮水达标，0 天未达标"）；未记录的天数用虚线/灰区表达不参与计算；百分比去掉 ".0"；"00:00 (after midnight)" 文案和首页统一为 "早睡"。
- 证据：`13_charts_goal_nodata.png`、`28_charts_goal.png`

### [P2] 体重趋势图只有一个点时仍显示"统计卡"，Low/Avg/High 三个数字重复同一个 61.0 kg
- 位置：Charts → Weight trend（1 条记录）
- 现象：单点日 "Dec 17" 的折线图没有"线"，看图几乎只有坐标轴 + 一个圆点（`27_charts_weight.png`），下方 "Low / Avg / High 都是 61.0 kg" 重复三次同一个数字，"Change over period —" 四个字重复显示无意义。Y 轴 59–63 kg 刻度只有 5 个整数包住单点，图面大半是空的。
- 复现：只记一条体重 → Charts。
- 建议：单点数据时显示一句 "再记一次就能看到趋势 →" + 引导按钮；统计区在数据 < 2 条时折叠（或 Low/Avg/High 合并成一个值）；"—" 旁加解释文字 "再记一次后计算"。
- 证据：`27_charts_weight.png`

### [P2] Overview 列表视图 5 行指标全部挤在一行小字，无层级
- 位置：Overview → List view
- 现象：读取到整行合成一个语义节点：`Today | Thursday | Weight | Not recorded | Early sleep | Water | Lunch 1`。视觉上是 6 列小字横排，"Weight / Water / Early sleep" 和 "Not recorded" 无色彩区分，和日历视图里带小圆点/勾选的呈现不一致（列表视图没有颜色编码）。另外列表视图只列出了 2 个有记录的项（Water/Meals），没有把 Weight/Sleep/Exercise 的空行显示出来，与"Today's log 0/5"心智不符。
- 复现：Overview → 切 List view（空和有数据都试过）。
- 建议：列表视图每行改为"左侧色点 + 模块名 + 右侧状态胶囊"，与首页 5 行对齐；未记录项保留一行灰色 "—"。
- 证据：`15_overview_list.png`、`29_overview_dark.png`

### [P2] Overview 日历：日历区域只有 2 周可见，顶部 "December 2026" 与 "Week" 按钮关系不明，日期格子只有 6 行就截断
- 位置：Overview → Calendar view
- 现象：标题 "December 2026" 后面紧跟一个 "Week" 悬 pill（实际是周/月切换），没有图标，看上去像一个标签；下面是固定 2 周的日期网格（Dec 6–19），屏幕下方一半被 Today 区块占满，整个月完全不可见。选中态为空状态的 Today 行只显示 "Log this day"。
- 复现：Overview 默认日历视图。
- 建议："Week" 改为两个分段控件（周/月），日历默认可完整显示 5–6 周，选中日下方用细分割线分隔 Today 详情；空状态在选中日下加一句友好的 "这一天还没有记录，+"。
- 证据：`14_overview_empty.png`、`c14_cal.png`

### [P2] Meals 页摄影图和照片查看页的卡片/尺寸/返回逻辑不一致
- 位置：Meals 详情页 / 照片查看
- 现象：Meals 页内容是一张大卡 "Okay | Lunch | 1:27 PM"（带照片），底部有三按钮：粉描边 `Back` 圆钮、`Library`、`Take a photo`（超大珊瑚按钮）；照片查看页却是纯图全屏，没有任何顶部返回，只有 "Close" 读屏（无视觉返回，只能点屏）；关闭后回到 Meals 页。3 个操作按钮的主次关系混乱：Back 作为"返回"跟 Library 并排放在底部，而真正的"返回上一页"在左上角缺位。
- 复现：Meals → 点卡片 → 查看照片 → 点屏幕关闭。
- 建议：查看页顶部加带描边的关闭按钮和日期/餐别浮层（现在只有点击屏幕任意处才关，无任何可见控件）；Meals 页底部按钮改为 "Back 在左上角，Library 和 Take a photo 做双按钮"，主操作只有 Take a photo。
- 证据：`04_meal_page.png`、`05_meal_detail.png`

### [P2] "More actions" 底部菜单样式（深色下）：图标/文字对齐差异、红色 Delete 无分隔
- 位置：Meals 行 → 更多操作
- 现象：菜单为 Material bottom sheet 默认样式（深底、左对齐 24px 图标 + 文字），Health 一行右侧三个圆形图标 36px，没有文字标签 "Good/Okay/Poor"（视觉用户看到 ✓ ○ ✗ 猜），且 "Good" 默认高亮圈只有描边，与 "Okay" 空圆的区别很细微。Delete 用红色，但在深色下红字对比偏低，且与上面两项没有分隔线，容易误触。
- 复现：Meals 页 → 卡片右上 "More actions"。
- 建议：三个健康度按钮加下方文字标签（Good/Okay/Poor），选中态用实心填充；Delete 单独分组加细分割线，并做二次确认；面板圆角/标题样式对齐品牌（GlowRadius.sheet）。
- 证据：`06_meal_more_actions.png`、`c06_sheet.png`

### [P2] Settings 信息架构：说明性文案太长、行高不一致，且"深色模式 | 深色模式"重复
- 位置：Settings（中/深色）
- 现象：进入 Settings 中部看到 "深色模式 | 深色模式"（label 和 value 相同，同一行重复两次）；"数据管理" 分组的标题贴在第一行 "从健康平台同步体重" 上方，副标题 "已关闭" 只有一行的高度，和相邻行（210–231px 高）节奏不一。
- 复现：Settings → 滚动 → 看 "从健康平台同步体重" 行和 "深色模式" 行。
- 建议：value 等于 label 时只显示一次（"深色模式" 行右侧值改 "深色" 或显示 "跟随系统/浅色/深色"）；统一每个设置行的副标题行数（最多 1 行，超出截断）；把 "Nothing is uploaded to a server..." 这种合规文案移到 About 页。
- 证据：`33_settings_zh_dark.png`、`19_settings_mid.png`、`18_settings_top.png`

### [P2] Settings 底部 "About" 卡片：App 图标是文字块 "Glow" 和 "您的个人健康记录助手 | 数据隐私是第一要务" 竖线分词，缺版本号旁更新入口
- 位置：Settings → 滚动到底
- 现象：底部卡片大字 "Glow"，下面 "您的个人健康记录助手 | 数据隐私是第一要务" 用竖线把两句不同性质的话并列（一句定位、一句卖点），读感像读屏标签漏进了 UI；无 App icon 图片、无反馈/评价入口、版本 "1.0.0" 单独一行没有含义（用户不知道这是最新版还是能点）。
- 复现：Settings 滚到底。
- 建议：加 App icon 图标 + 居中名字 + 版本号做成 "版本 1.0.0" 带可点状态（检查更新）；两句文案拆成主/副两行；加 "发送反馈/评分" 入口。
- 证据：`42_settings_bottom_zh.png`

### [P2] 主题切换无过渡动效（瞬间闪变），且切回首页时首页入场动画（淡入+上滑，320ms）每次都重播
- 位置：Settings → Dark mode → 选 Light/Dark → 返回首页
- 现象：切换主题时整屏瞬间闪变、没有过渡；返回首页时首页卡片再次淡入+上滑（HomePage 每次 initState 都 `_entranceController.forward()`，属代码佐证），每次从设置回去都重复看一遍入场动画，显得多余。
- 复现：Settings → Dark mode → Dark → 点返回。
- 建议：主题切换用 `AnimatedTheme` 约 200ms 淡入；首页入场动画用 static flag 保证只在冷启动播一次。
- 证据：`23_home_dark.png` vs `22_home_light.png`

### [P2] 份量、时间、微小数字的 NumberFormatted 精度问题
- 位置：体重 61.0 kg、达标率 100.0%、分享 "1 L" 和 "1 meal"
- 现象：体重 61.0 kg 保留一位小数合理；但达标率显示 "100.0%" 保留小数位不必要，且 1 L vs "1 meal" 数字与单位间的空格/量词不统一（中文里 "1 L" 没有量词，英文 "1 meal" 有）。"1 L" 在 4 条 "Early sleep / 1 L / Snack control" 里与中文 "饮水" 混排。
- 复现：Charts Goal progress / 首页水行。
- 建议：百分比整数化；中文水量用 "1 升" 或 "1L" 无空格；建立统一量词表。
- 证据：`28_charts_goal.png`、`c16_tiles3.png`

### [P2] 首页体重概览卡（空数据）"No data yet | Log first weight" 占 312px 大卡，信息量不足以配得上这个体量
- 位置：首页中下部
- 现象：空状态下在 5 行记录之后还有一张 "Weight | No data yet | Log first weight" 的空卡 + "Just getting started this week" 周小结卡（7 个圆点都是空），两块空白占掉了首屏下方 600px，滚动到下面更多是空白。有数据后 "61.0 kg 最近记录：今天" + "这周记了 1 天" 信息密度又很低。
- 复现：首页空状态下滑 vs 有数据下滑。
- 建议：空数据时把体重卡折叠成一行 CTA 或与"今日记录"的 Weight 行合并（避免同一信息重复两处）；"本周小结" 空状态隐藏或做成一句话进度（"本周已记 1/7 天"）。
- 证据：`c01_lower.png`、`c01_cards.png`

### [P2] 记录面板 Exercise 的相册/打卡双按钮并排，但被偷懒做成等宽 472/471："Library" 是个空心图标按钮，"Workout check-in" 是文字，视觉上像两个同等重要的操作，主次混乱
- 位置：记录面板 → Exercise
- 现象：两个并排圆角矩形：左 "Library"（图标+文字）和右 "Workout check-in"。同一层级两个主操作，用户犹豫点哪个；"Workout check-in" 文案太长（4 个词），又是中文版 "运动打卡" 很短——中英文长度差异导致布局松紧不一。
- 复现：`+` → Exercise tab。
- 建议：主卡片只有一个 "打卡" 主按钮，相册/拍照作为次要图标放在卡片角上；或做成两个大卡："拍照打卡"（相机图标）+ "无图打卡"（勾选图标）。
- 证据：`09_record_exercise.png`、`37_record_sheet_zh.png`

### [P2] 空状态缺少"下一步该做什么"的明确 CTA，多页只有说明文字
- 位置：Charts Weight trend（空）、Overview 列表（空）、Share（空）等
- 现象：Charts 空状态文案 "No weight data yet | Log your weight to see the trend" + 下面 "Log first weight" 按钮是好的范例；但 Overview 列表在无数据时只显示一行 "Log this day" 文本（视觉上不像按钮，`14` 里的 "Log this day" 288×94 小字）；Share 页在无数据时直接是空白预览卡，没有引导。
- 复现：新用户分别进 Charts/Overview/Share。
- 建议：统一空状态三件套——插画/图标 + 一句话 + 一个主色按钮；Share 空状态加 "今天还没有记录，去记一笔 →" 按钮跳回首页。
- 证据：`12_charts_empty.png`、`14_overview_empty.png`、`16_share.png`

### [P3] 语言选择器是标准 Material ListTile 弹窗，选中态用 radio 边框过细，且可见的 10 余种语言一屏排不开、无搜索/无常用置顶
- 位置：Settings → App language
- 现象：弹窗标题 "Choose a language" 居中，选项 "Follow system | English" 两行（bold 主行 + 灰子行），每行 147px；勾选态是左侧圆形 checkbox，在深色下对比低；语言列表无分组、无搜索框。
- 复现：Settings → App language。
- 建议：改成底部 sheet + 搜索框；"Follow system" 置顶用不同样式，常用语言（中文/English）前置箭头 "最近使用" 分组；选中态用品牌色填充圆点。
- 证据：`32_language_picker.png`

### [P3] 深色模式弹窗："Choose a theme" 用的是 3 个等宽 ListTile，缺少对当前选中的清晰指示
- 位置：Settings → Dark mode
- 现象：弹窗 "Choose a theme" → Follow system / Light / Dark，三项无选中标记（截图上是纯文字行），用户不知道当前是 Follow system 还是 Light 还是 Dark。需要靠关闭后回到 "Dark mode | 当前值" 行才知道。
- 复现：`20_dark_mode_dialog.png`。
- 建议：每项右侧加 radio 选中态 + 选中行底色；如能加缩略图预览（三个小卡片分别显示浅/深/自动）更佳，利于用户选择。
- 证据：`20_dark_mode_dialog.png`

### [P3] 香草选择面板的刻度 0/3/10/19/30 没有任何单位或图例，且"它会这样长大 · 罗勒"下面没有说明
- 位置：香草选择面板
- 现象：底部 5 个数字刻度只有小圆点和数字，没说是"天"；"它会这样长大 · 罗勒" 灰字下面 0–30 一排点没有标注单位"天"。面板顶部 "窗台香草园 / 选一株窗台香草" 标题双层，close 按钮 115px 位于右上偏中（1287），略低于标题中线（1247）不齐。
- 复现：首页点香草 → 面板。
- 建议：刻度末尾加 "天" 单位；标题改单层；close 按钮与标题同基线；罗勒/薄荷/迷迭香的卡片顶部加一句话"这株适合新手"等定位标签。
- 证据：`35_garden_sheet_zh.png`、`c35_garden.png`

### [P3] 记录面板日期字体（中文 285px 宽）与标题 "记体重"（151px）同一行左边齐但高度差明显；日期可点但无 chevron/下划线提示
- 位置：记录面板头部 "记体重 / 2026年12月17日"
- 现象：日期是 126px 高的可点区域却没有下拉箭头或日历图标，用户不知道可以切换记录日期；英文 "Dec 17, 2026" 同位置看起来更像副标题而非可交互控件。
- 复现：`+` → 点日期变日期选择器（验证可点，但 UI 上无提示）。
- 建议：日期后加 `chevron_down` 小图标；tap 打开日期选择器。
- 证据：`07_record_sheet.png`、`38_record_weight_zh.png`

## 亮点（值得保留的）
- 首页"今日记录"用 1-tap 的 Yes/No 与内联步进，比传统表单快非常多；体重步进的 "按住连续调整" 是聪明的交互。
- 空状态文案在 Charts 用图标 + 标题 + 一句解释 + 主按钮四件套，做得比其它页好。
- 分享卡烘焙为固定浅色卡 + 独立"隐藏体重/隐藏备注"开关，品牌感强，浅色下相当好看；"GLOW" 小标 + 衬线展示字体有记忆点。
- 深色模式不是简单反色，色温偏暖、珊瑚主色有克制，方向对。
- 首页提示"只在攒够记录且从未备份时出现一次"的备份 nudge，很体贴；无强推。
- 中文 "记录到" tab 用词简洁，"拍张照 | 运动打卡，一张照片就够" 等句子自然。
- 分享页 Hide weight 之后预览确实隐藏了体重块（`17`），功能正确（但排版需要补位）。
- 相机页布局清晰：顶部 3 个工具、中间取景、底部 mode + 餐别 + 快门/Library/Write it down 的层次分明。

## 一句话总评
产品的骨架和卖点（1-tap 记录、会生长的香草、好看的分享卡）都在，但视觉语言里的"主角"不明：首页顶部没有品牌，第一屏被香草空状态吃掉，五行操作控件四种语法混用，二级页返回键位置反直觉，中文文案和深色模式还有粗糙边角——把首页重排 + 统一控件语法 + 修中文文案/深色色阶，是一款相当有质感的作品。
