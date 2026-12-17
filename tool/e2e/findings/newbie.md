# newbie 的真实使用报告

角色：45 岁普通上班族，第一次用"健康 App"，中文母语，界面默认英文，先在英文下体验，再切到简体中文继续用。

## 使用路径
- `u reset` 全新启动 → 首页（无欢迎页）→ 截图 01
- 点 `Snap to log` → 相机权限弹窗 → 相机页 → `Library` 系统相册 → 选图 → `Done` → 直接回首页，提示已记录（02–05、05b）
- 点首页香草卡片 → "Choose a windowsill herb" 面板 → `Plant Basil` → 首页出现 `Basil, 1/30`（06–07）
- 首页点 `Sleep: Yes`、`Water: Yes` → 对应行变 `On track`，出现过 toast（08–09）
- 点 `+`（More record options）→ 直接落在 `Log Weight` 表单 → 点 `+` 箭头显示 60.1 → 点数字弹输入框输入 68.5 → `Save` → 面板自动跳到 `Log Exercise` → 点 `Workout check-in` 立刻记了一笔运动（10–14）
- 记录面板点日期 → 系统日期选择器选昨天 Dec 16 → `Write it down` 输入 "beef noodles" → `Save`（中途误点进相机一次，见发现）（15–19）
- 点首页 Meals 行 → Meals 详情（含 `Previous page / Today / Next page`、`More actions` 评分/改餐别/改备注/删除）（20–22）
- 点首页已种的罗勒卡 → 面板 → `Herbarium` 链接 → 数据总览的"标本册"Tab（空）（23–26）
- 数据总览：日历视图（点 `Log this day` 弹出记录面板）、列表视图（27–30、46）
- Charts：体重趋势（7D/30D/90D/All）、目标达成（32–34b、45）
- Share 页预览与开关（35、44）
- 数据总览右上"统计分析"弹窗（47）
- Settings：整页滚动、语言列表 → 选 `简体中文` → 首页/记录面板/分享/图表/总览/设置全部在中文下复看（36–49）
- 全程未崩溃（未单独跑 crash 日志），所有记录均成功写入并回显在首页与总览。

## 发现与建议

### [P1] 首次打开没有任何引导，最显眼的位置是一整段"香草/标本册"术语墙
- 位置：首页顶部卡片（英文："Choose a windowsill herb. It joins your herbarium when it matures — then pick the next one"）
- 现象：全新打开就是这一句，占着"今天记录"上方最黄金的位置；"windowsill herb""herbarium""matures"三个词我都不懂，也不知道这跟我记录健康有什么关系。下面 "Today's log 0 / 5" 倒是直白。整个 App 没有欢迎页/一句话告诉我它是干什么的、第一步该做什么。
- 复现：`u reset` 后看首屏。
- 建议：首次安装加 1 屏极简欢迎（"拍张照就能记一顿饭，体重/睡眠/喝水一碰就记，数据只存在你手机里"+ 一个"开始"按钮）；香草卡片首句改成大白话，如"选一盆小香草陪着你——每记录一天它长一点，30 天长成后收进收藏册"，不要用 herbarium/matures；或首屏把每天 5 项清单放最前、香草弱化为下面一张小卡。
- 证据：`.screenshots/e2e/newbie/01_home_en.png`、`06_herb_en.png`

### [P1] 睡眠目标文案 "Asleep before 00:00 (after midnight)" / "00:00前睡觉 (次日凌晨)" 自相矛盾、看不懂
- 位置：首页 Sleep 行副标题、Settings → Habit goals → Sleep goal、记录面板"睡眠"Tab、Charts 的达标率标题
- 现象：英文 "Asleep before 00:00 (after midnight)"——00:00 就是午夜本身，"after midnight" 反而是次日，逻辑打架；中文 "00:00前睡觉 (次日凌晨)" 同样别扭。图表标题"00:00 (次日凌晨) 达标率"完全不知所云。普通用户想要的是"晚上12点前睡着"。
- 复现：首页看 Sleep 行；设置看睡眠目标；Charts → Goal progress 第一张图标题。
- 建议：统一改成"12 点前入睡（晚上12点前）"或直接设置页展示成"目标：23:59 前入睡"；图表标题改为"早睡达标率"；去掉 "(after midnight)" 括号。同时首页/总览命名统一（见下条）。
- 证据：`.screenshots/e2e/newbie/01_home_en.png`、`33_charts_goal.png`、`42_sheet_sleep_zh.png`、`48_settings_top_zh.png`

### [P1] "+ 更多记录"不弹类型菜单，直接落在"记体重"表单；五类入口藏在底部极小图标里
- 位置：首页右下 `+`（More record options / 更多记录）→ 记录面板
- 现象：一个新手点 `+` 以为是"打开记录类型列表"，结果直接看到 `Log Weight / -- kg / Save`，以为自己点进了体重页。真正的类型切换是面板最底下一排 5 个小图标，上面写着 `Log to / 记录到`——这个引导语像是"记录到哪儿"的地名，不像 Tab 标题；图标很小、未选中的很暗。种完香草后再点 `+`，因体重/运动缺失仍默认落在体重，不是固定含义。
- 复现：首页点 `+`。
- 建议：`+` 弹出 5 个清晰的图标+文字按钮（体重/饮食/运动/睡眠/饮水）先选类型再进表单，或至少把底部 Tab 放大、做成分段控件并把 "Log to" 改成"记什么 / 记录类型"；未完成的 Tab 加明显的小徽标。别让 `+` 的落点随"哪个没记"变化。
- 证据：`.screenshots/e2e/newbie/10_plus_sheet.png`、`41_sheet_zh.png`

### [P1] 体重点 Save 后面板不关、无说明地跳到 "Log Exercise"，我顺手一点 "Workout check-in" 就误记了一笔运动
- 位置：记录面板 `Save` → 自动切到下一个未记录类型；Exercise Tab 的 `Workout check-in`
- 现象：点 Save 后预期是"保存成功、面板关闭或给个明确提示"，实际画面立刻变成 `Log Exercise / Take a photo / Library / Workout check-in`。我以为体重没保存成功或点错了，为了搞清楚点了 `Workout check-in`——它一点即记、没有确认、没有撤销，首页 Exercise 直接变成 "1 item"。等于一次好奇点击产生了一条假数据。（代码佐证：`_finishNonPhotoSave` 里 `stayOpenForNext` 时 `_type = next` 自动跳到下一个未记录类型，且 `initialType` 取决于哪个缺。）
- 复现：`+` → 改体重 → `Save` → 出现 "Log Exercise" → 点 `Workout check-in`。
- 建议：保存后先显示明显的"体重已保存 ✓"并让用户主动点"再记下一个"；或者自动跳转时在面板顶部放一个黄底提示条"体重已保存，顺便记一下运动？"；`Workout check-in` 这类一点就落库的操作应支持立即 Undo（3–5 秒 toast 带撤销按钮）或在面板里二次确认。
- 证据：`.screenshots/e2e/newbie/13_weight_saved.png`、`14_workout_checkin.png`

### [P1] 首页睡眠/饮水用 "Yes / No" 两个无上下文的小按钮，点了以后没有持久可见的撤销入口
- 位置：首页 Sleep / Water 行右侧 `Yes` `No`
- 现象：中文也没变好：只是"是 / 否"，行标题旁副标题是"未记录 · 00:00 前入睡(次日凌晨)"/"未记录 · 目标 1 L"，我花了几秒才反应过来"Yes=昨晚睡得不错 / 今天水喝够了"。中文记录面板里明明有更清楚的问句"昨晚睡得怎么样？今天水喝够了吗？"，首页却没有沿用。点了以后行变"已达标"，但只有底部一条几秒就消失的 toast（英文截图 08 能看到 `Sleep logged`，5 秒后 05b 已消失），之后想改只能点 No 覆盖或去统计里找，没有"撤销"。
- 复现：首页点 `Sleep: Yes`，等 5 秒。
- 建议：首页这两行直接显示问句形式（"昨晚睡得好吗？ 是/没睡好" 或对号/叉号图标按钮），选错时 Toast 带"撤销"；或在行尾加一个小的"已记录 ✓ 可改"。
- 证据：`.screenshots/e2e/newbie/08_sleep_yes.png`、`05b_after_5s.png`、`42_sheet_sleep_zh.png`、`43_sheet_water_zh.png`

### [P2] 拍照/文字记餐一律自动标成 "Okay" 健康度、自动用当前时间，用户没选过也改不了时间
- 位置：Meals 详情页与 `More actions`
- 现象：我用相册选了张照片，回首页已是 "Meals | 1 item · with photo"，点进去显示 `Okay | Lunch | 11:49 AM`——"Okay"（还行）不是我选的；补记昨天写的 "beef noodles" 卡片是 `Lunch | 11:54 AM | Okay`，时间取的是此刻手机时间而不是昨天那顿的时间，且界面里找不到改时间的入口。新用户会误以为自己给它打了分，或以为补记的时间错了。
- 复现：记录面板切到昨天 → Write it down → 输入 → Save → 点 Meals 行。
- 建议：未评分时不显示 "Okay"（显示"未评分"或留空），或首次解释"这一餐吃得怎么样？好/一般/差，可跳过"；补记时允许调整用餐时间（至少早餐/午餐/晚餐分段选择），不要默默写当前时刻。
- 证据：`.screenshots/e2e/newbie/20_meals_detail.png`、`21_meal_actions.png`、`22_yesterday_meal_detail.png`

### [P2] 输入体重的主要方式是 ±0.1 / ±0.5 步进按钮，直接输入藏在"点数字"里
- 位置：记录面板 Weight Tab
- 现象：`-- kg` 状态下点一次 `+0.5` 变成 60.1（不是 60.5），要输 68.5 得点几十下；只有碰巧点了中间的数字才弹出可直接输入的对话框（并且是预填 60.1 的表单）。初次看到 "No weight on record yet — tap an arrow to set your weight"，会老老实实一直点箭头。
- 复现：`+` → 点 `+0.5` → 点数字 60.1。
- 建议：把"点击数字可直接输入（或滑尺/数字键盘常驻）"的提示写进文案，例如 "Tap the number to type your weight"；`--` 时任意箭头应先给出合理默认并允许长按加速（已有 hold），但更建议首次直接弹数字键盘。
- 证据：`.screenshots/e2e/newbie/11_weight_plus.png`、`12_weight_edit.png`

### [P2] 香草进度 "1/30"、时间轴 0/3/10/19/30 都没有单位和解释；标本册里说"还没有标本"
- 位置：首页香草卡片、种香草面板、数据总览 → 标本册
- 现象：种下罗勒后卡片只写 `Basil, 1/30`（我猜是第 1 天/共 30 天，但 1/30 也像"1 月 30 日"），时间轴只有数字 `0 3 10 19 30` 没有"天"和阶段名称，也没说我今天记 5/5 它会涨多少。然后我走到 数据总览 → 标本册，那里却写 `No specimens yet. Grow your first herb and it will live here.`——我明明已经种了一盆正在长的罗勒。中文里 "标本册" 让普通人想到昆虫标本，不亲切。
- 复现：首页种罗勒 → 数据总览右上推入标本册 Tab。
- 建议：进度写 "第 1 天 / 30 天" 或 "已长 1/30 天"，时间轴标上"天"和阶段（发芽/长叶/开花…）；标本册空态区分"正在窗台生长中"与"尚未成熟收藏"，并加一个回到窗台的入口；"标本册/Herbarium" 改叫"香草收藏/小花园"之类。
- 证据：`.screenshots/e2e/newbie/07_after_plant.png`、`24_basil_card_herbarium.png`、`26_herbarium_choose.png`

### [P2] 顶部四个入口只有图标没有文字，前两个（Charts/Overview）新用户猜不出
- 位置：主页右上角 4 个图标
- 现象：折线图、网格、分享、齿轮四个纯图标，"图表"勉强能猜，"网格/总览"完全猜不出，点进去叫"数据总览"而里面还有"统计分析"弹窗（中文里 数据图表 / 数据总览 / 数据统计 三个名字高度相似，容易混）。
- 复现：首屏看右上角。
- 建议：首次进入时给新功能加一次性文字标签（如头像下方小字"看图表""看日历"），或把它们收进底部导航；"统计分析"弹窗改叫"我的统计"，避免三个"数据X"。
- 证据：`.screenshots/e2e/newbie/01_home_en.png`、`47_stats_zh.png`

### [P2] 数据总览里 "Log this day/补记这一天" 的大卡片整块可点，点了却进的是 Meals 详情页而不是记录面板
- 位置：数据总览 → 日历视图 → 下方 "今天 | 星期四 | 补记这一天"
- 现象：卡片视觉上就是那个大按钮，第一次我点卡片中心（`tap "Log this day"` 命中了整卡的无障碍节点），结果跳进了 "Meals → Today's log" 一栏；第二次精确点小按钮才弹出记录面板。
- 复现：日历视图点"今天"大卡空白处 vs 点"补记这一天"按钮。
- 建议：整卡去掉点击，或整卡都触发"补记"；卡片内各项（体重/早睡/饮水/饮食/运动）做成分项可点进入对应详情，"补记这一天"只负责打开记录面板。
- 证据：`.screenshots/e2e/newbie/27_overview_calendar.png`、`28_overview_log_day.png`、`29_log_this_day.png`

### [P2] 详情页/图表/分享/设置 的返回键都在左下角圆形按钮，不是常见的左上角
- 位置：Meals/Exercise 详情、Charts、Share、Settings、数据总览的全部子页
- 现象：系统手势返回可用，但页面上唯一的返回入口在屏幕左下角（"Back/返回" 147×147 圆钮），与全行业左上角返回不一致；同时右上角留了 `More actions` 等按钮，左上角是空的。
- 建议：返回箭头上移到左上角标题栏，底部按钮位省出来给主要动作。
- 证据：`.screenshots/e2e/newbie/20_meals_detail.png`、`32_charts.png`、`44_share_zh.png`

### [P2] Meals 详情页顶部 "Previous page / Today / Next page"，日期只能点 "Today" 才会弹日历，看不出可点
- 位置：Meals 详情页标题行
- 现象：`Today` 是一个没有箭头/下划线的纯文字，dump 里出现两次（同一个节点），点击才弹日期选择器；左右箭头是无文字的 `Previous page / Next page`，第一天还能点进空白，无提示。新用户不知道能在这里切日期。
- 建议：日期文字后加下拉小箭头（如 "今天 ▾"），左右箭头加"前一天/后一天"文字或工具提示。
- 证据：`.screenshots/e2e/newbie/20_meals_detail.png`、`22_yesterday_meal_detail.png`

### [P2] 运动只能"一点即记"，记完只有 "1 item / 1 time"，不能写项目、时长
- 位置：首页 Exercise 行 `Workout check-in`、记录面板 Exercise Tab
- 现象：我点 `Workout check-in` 后详情里是一条 `Workout check-in | 11:52 AM`。想记"散步 30 分钟"的人既没有类型可选也没有时长/备注输入；而首页同一行还有 `Log` 与 `Workout check-in` 两个无障碍名，实为一个按钮，新手会犹豫选哪个。
- 建议：运动也提供一个轻量的"做了什么（散步/跑步/健身…）+ 大致时长（10/30/60 分钟）"可选快选，允许跳过；统一叫"记运动"。
- 证据：`.screenshots/e2e/newbie/14_workout_checkin.png`、`28_overview_log_day.png`

### [P2] 同一个睡眠项在首页叫 Sleep、"数据总览"里叫 Early sleep / 早睡；记录动作一会儿 Log 一会儿 Check-in
- 位置：首页 Sleep 行 vs 数据总览日历详情/列表 `Early sleep: On track ✓`；英文 `Workout check-in` vs `Log`
- 现象：同一条数据两处名称不同，新手会以为是两个不同项目（"我记了睡眠，怎么总览里写着早睡？"）。
- 建议：全 App 统一术语：Sleep / 早睡 二选一（建议"睡眠"），运动统一"记运动"。
- 证据：`.screenshots/e2e/newbie/27_overview_calendar.png`、`46_overview_zh.png`

### [P2] 目标达成页：没记录过的"零食控制 / 饮料控制"也显示 100%，像在夸我
- 位置：Charts → Goal progress / 目标达成
- 现象：我从未记过零食、饮料，页面照样给出 `Snack control 100% (None: 2 days)`、`Beverage control 100%`、`Meals 100%`；"100.0% | Based on 1 day with records | 29 other days not logged" 对新用户既乐观又难懂。英文里 `00:00 (after midnight) completion rate`、`1 L completion rate` 标题也很生硬。中文"达标率 / 控制率"堆在一起。
- 建议：数据不足的项目显示"还没有记录，记几天就能看到趋势"而不是 100%；把 "Based on 1 day / 29 other days not logged" 改成"已记录 1 天，还有 29 天没记"；图表标题改成人话（"早睡达标率""喝水达标率""少喝饮料天数"）。
- 证据：`.screenshots/e2e/newbie/33_charts_goal.png`、`34_charts_goal_scroll.png`、`34b_charts_goal_bottom.png`

### [P2] 分享页"隐藏体重 / 隐藏备注"开关状态含义不清：高亮着粉色，但预览里体重照常显示
- 位置：Share 页顶部两个 chip（英文 `Hide weight` `Hide notes`，中文 `隐藏体重` `隐藏备注`）
- 现象：两个 chip 默认都是粉色描边+浅底（看起来像"已选中/已开启"），但下方预览卡片明明显示着 `68.5 kg`。到底是"已隐藏"还是"隐藏按钮就长这样"，看不出。对 45 岁不太玩 App 的人，"Hide weight" 这种动词型功能名也比"显示体重"难。
- 建议：改为带勾选框的"显示体重 ☑ / 显示备注 ☐"（预览实时反应），或者开关开启时预览立即打码/隐藏，让状态一眼可验证。
- 证据：`.screenshots/e2e/newbie/35_share.png`、`44_share_zh.png`

### [P2] 设置里默认用户名"健康达人/Healthy Friend"、还有"减重目标""从旧手机导入"的密集说明文案
- 位置：Settings 页
- 现象：(1) 个人信息默认叫"健康达人 / Healthy Friend"，分享卡/导出也会带着它，不像我的名字，像预置评论；(2) "减重目标"——我只是想记录体重，没有说要减重，叫"体重目标"更中性；(3) "从旧手机导入 | 数据不上传任何服务器，系统备份已关闭 —— 换机前先导一份备份" 两行小字挤在一起，中文里出现长破折号，英文更是 "Nothing is uploaded to a server, so system backup is off — copy your data first" 一整串，新用户读不完；(4) "导出数据 | 备份数据为 ZIP 或 Excel 文件" 动宾略生硬。
- 建议：首次进设置或首次分享时提示"给自己起个名字"；"减重目标"改"体重目标 / 目标体重"；导入行副标题精简为"换手机前先导出备份（数据只存在本机）"；导出改"把全部记录备份成 ZIP 或 Excel"。
- 证据：`.screenshots/e2e/newbie/36_settings.png`、`48_settings_top_zh.png`

### [P2] 中文文案标点和单位细节
- 位置：记录面板睡眠/饮水 Tab、Settings 饮水目标
- 现象："睡得不错. 00:00 (次日凌晨) 前入睡"、"喝够了. 1L 以上" 用了英文句点而不是逗号/中间点；"1L" 前后无空格，而设置里写作"每天喝1L水"、英文是 "1 L"。中文里"次日凌晨"对 00:00 这个点本身也不准确（是午夜）。另外"睡得不错"后面应是原因说明，用逗号更自然。
- 建议：改成"睡得不错 · 0 点前入睡" / "喝够了 · 每天 1 升以上"，全 App 统一"1 L"（或统一"1升"）。
- 证据：`.screenshots/e2e/newbie/42_sheet_sleep_zh.png`、`43_sheet_water_zh.png`、`48_settings_top_zh.png`

### [P2] 统计弹窗的打卡单位不一致；"1/1 天"不直观
- 位置：数据总览右上 → "数据统计" 弹窗
- 现象：早睡打卡 `1/1 天`、饮水打卡 `1/1 天`，运动打卡却是 `1 天`；"1/1 天"分母是"应打卡天数"还是"总天数"没说明，才用第一天会误以为"100% 完美"。
- 建议：统一成"已打卡 1 天"；或写明"达标 1 天 / 记录 1 天"。
- 证据：`.screenshots/e2e/newbie/47_stats_zh.png`

### [P2] 删除/撤销入口太深：记录错了一时找不到地方改
- 位置：Meals 详情 → `More actions` → `Delete`；toast 的 Undo 几秒消失
- 现象：我误记的运动/想改的餐，只能先点首页对应行 → 进详情 → 点 `More actions` → 再点 `Delete`；首页行本身没有长按/滑动删除，toast 的 Undo 消失后没有别的快速撤销。新手容易留下无法收拾的"脏数据"而干脆放弃。
- 建议：首页各已完成行支持长按删除或"编辑"；toast 上的"撤销"延长到 8–10 秒；休息页数据卡加"删除这条记录"的直接入口。
- 证据：`.screenshots/e2e/newbie/21_meal_actions.png`、`05b_after_5s.png`

### [P2] 相机里误触"Write it down"前文字会保留，但"拍张照 / 相册 / 文字补记"三块面积悬殊、主次不清
- 位置：记录面板 Meals Tab（中文 41_sheet_zh.png）
- 现象：红色大按钮"拍张照"，下面灰底两个小按钮"相册/文字补记"。我点 `Write it down` 输入文字后，误点了"拍张照"进了相机，关闭后又回到面板、文字还在，这一点体验不错；但拍照是唯一大红按钮，想"文字补记/相册"的人可能以为只能拍。另外"文字补记"对今天来说也叫"补记"略怪（英文是 Write it down）。
- 建议：把"拍照 / 相册 / 写下来"做成三个同等重量的选择（分别图标+短句），或主按钮文案统一为"拍照记一餐"，副按钮"从相册选 / 打字记"；"文字补记"改"打字记"。
- 证据：`.screenshots/e2e/newbie/16_yesterday_meals.png`、`41_sheet_zh.png`、`18b_after_close_camera.png`

### [P3] 中文无障碍文案把 "Scrim" 译成"纱罩"；面板的关闭按钮和 Dismiss 无障碍名都叫"关闭"
- 位置：记录面板（中文）无障碍树；英文里是 "Dismiss"/"Close" 都叫 Close
- 现象：`[18] 纱罩 @ (540,467)`；顶部 `[00] 关闭` 与右上 `[03] 关闭` 同名，读屏用户分不清。英文同样有 `Dismiss` 与 `Close` 两个 Close。
- 建议："Scrim" 译"遮罩"并标为装饰不可读；右上按钮无障碍名改为"关闭面板"、下拉层为"收起"。
- 证据：`.screenshots/e2e/newbie/41_sheet_zh.png`（文案来自 dump 原文）

### [P3] 底部记录类型 Tab 的"已完成"状态只有一个极小圆点，视觉上几乎不可见
- 位置：记录面板底部 5 个 Tab
- 现象：无障碍名里睡眠/饮水带 ", Done"，但画面上图标角落的小点非常小（10_plus_sheet 中要仔细看），新手不知道我今天是否已经记过。
- 建议：已完成的 Tab 图标加浅色填充/对勾角标，或在标题下写"今天已记 ✓"。
- 证据：`.screenshots/e2e/newbie/10_plus_sheet.png`、`41_sheet_zh.png`

### [P3] 首页看不到 App 名字；分享卡上才第一次出现 "GLOW"
- 位置：首页顶部
- 现象：首页只有问候语和日期，"Glow" 只在分享卡/关于里出现。刚安装的人被问"这是什么 App"说不出来。
- 建议：首页问候语上方加一行小字品牌名 "Glow · 你的健康小记"（或副标题"数据只存在本机"），顺带说明本地保存这个卖点。
- 证据：`.screenshots/e2e/newbie/01_home_en.png`、`35_share.png`

## 亮点（值得保留的）
- "拍照记录"主流程极顺：从 `Snap to log` 到选图 `Done` 回首页不到 5 步，立即出现"已记录"和 `Undo`，首页对应行变 `1 笔 · 有照片`，中文按钮文案"拍张照 / 拍完就记好，不用再点保存 / 一张照片，2 秒记完"非常接地气。
- 简体中文整体质量高且自然："今天记录""补记这一天""文字补记""昨晚睡得怎么样""睡得不错/睡得不好""这周记了 2 天""微调"等都像人话；语言切换即时全局生效。
- 首页"今天记录 x/5"+ 每周打卡点条把进度可视化得很好；体重大数字卡片（68.5 kg）一眼能读。
- 分享卡设计漂亮，中文日期"2026年12月17日星期四"、餐图、体重、四项打卡一眼清楚。
- 空状态引导（`No data yet · Log first weight`、"No specimens yet"）和记录面板里的"点一下就好，不需要再确认""No weight on record yet — tap an arrow to set your weight"都减少了新手疑虑。
- 补记昨天时面板标题明确显示 `Dec 16, 2026 · Lunch`，且回首页打卡条正确多亮一天（"这周记了 2 天"），让人信任数据写对了。

## 一句话总评
拍照记录和中文文案是这个 App 最大的亮点，但"第一次打开"这一关没守住：香草/标本册术语、睡眠目标怪文案、`+` 落点随缺项乱跳、保存体重后无提示跳到运动且一点即记，都会让不懂健康 App 的普通人当场犯懵甚至记进假数据；把这些导览与命名问题理顺后，会是一款很好上手的轻量工具。
