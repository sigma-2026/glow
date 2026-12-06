# 窗台香草园 · 实现说明

> 状态：**已实现并跑通**（2026-11-22）。
> 定位：给「轻记录」补一层情绪价值，且不引入任何义务感。
>
> 5 版设计在 Ardot 画布完成，最终定稿 = V4 窗台情绪 + V2 小尺寸辨识度
> + V5 标本册/分享卡；资源为参数化生成的 15 张 SVG
> （`tool/plants/gen_plants.py`，3 物种 × 5 阶段）。

---

## 0. 一句话

**每轮免费种下一株香草，靠「累计记录天数」慢慢长大；长成后自动收进标本册，可以分享植物卡。**

三条不可动摇的前提：

1. **生长看累计，不看连续。** 断签只是不长，永不枯萎、永不倒退。
2. **同时只养一株。** 首页主视觉仍然是数据，植物是配角。
3. **没有任何催办。** 无货币、无稀有度、无限时活动、无浇水、无推送。

---

## 1. 核心循环

```
首页点植物 → 选一株香草 → 种下（记录起始日）
        ↓
   每天第一次记录 → 生长天数 +1 → 植物换阶段
        ↓
      累计满 30 天 → 长成 → 收进标本册 → 选下一株
```

用户主动做的动作只有两个：**选一株**、**记录**。其余全部自动。

---

## 2. 物种

首发的三株（P0）：

| id | 中文 | 英文 | 气质 |
|---|---|---|---|
| `basil` | 罗勒 | Basil | 最家常，长得快，绿色浓 |
| `mint` | 薄荷 | Mint | 轻盈，叶形有辨识度 |
| `rosemary` | 迷迭香 | Rosemary | 细长、木质、耐看 |

后续可加：`tomato` 小番茄、`olive` 橄榄、`wheat` 小麦。

**为什么是香草而不是观赏植物**：和饮食记录天然呼应（你记餐，它长的是能吃的东西），名字有家常气，与现有暖调奶油底 + 珊瑚色是同一个厨房气质。龟背竹、仙人掌会把 App 往「室内设计」推。

**没有稀有度、没有解锁条件、没有获取难度。** 三株从第一天起全部可选。

---

## 3. 生长模型

### 3.1 公式

```dart
// D = 本轮内「有任意模块记录」的日期集合
// 同一天记 5 次也只算 1 天；日期 > 今天的不计
final D = summaries
    .where((s) => s.hasAnyRecord)
    .map((s) => s.date)
    .where((d) => d >= roundStart && d <= today)
    .toSet();

// 高水位：防止删记录导致植物倒退
grownDays = max(storedHighWater, D.length);
```

**为什么用 `max` 高水位**：用户删掉某天的全部记录后，按记录重算天数会变少，植物会「缩回去」——这直接违反「永不倒退」。存一个高水位，只增不减。

**为什么按「有任意模块记录」而不是「五项全达标」**：

- 五项全达标太苛刻，多数人做不到，植物会长期停在幼苗，反而挫败。
- 体重从 Health Connect 同步来的也算。理由：植物是数据的镜像，不是「打开 App 的奖励」。
  这跟首页现有 streak 的口径一致（`allDailySummariesProvider` 不区分 source），不会出现两处数字打架。

### 3.2 阶段阈值

30 天一轮，五阶段：

| 阶段 | 起始天数 | 形态 |
|---|---|---|
| 1 | 0 | 土里一颗芽 / 极小的双叶 |
| 2 | 3 | 幼苗，3–4 片叶 |
| 3 | 10 | 半高，枝叶成型 |
| 4 | 19 | 接近成株，出现花苞/新芽 |
| 5 | 30 | 成株，压成标本 |

第一次形态变化在第 3 天——这是刻意的，前三天必须有可见反馈，否则前两周全靠信念。

阈值放在 `PlantSpecies.stageThresholds` 常量里，方便后期调。

### 3.3 节奏参考

- 每天记：约一个月长成，期间 4 次形态变化。
- 每周记两次：约 3.5 个月长成，每两周有一次变化。
- 完全不记：不动，但也不会坏。

---

## 4. 数据模型

### 4.1 存储位置：复用 `user_preferences`，**不新增数据库表、不升 DB 版本**

`DatabaseService` 当前是 v3，加表要写迁移。而植物状态只有一个对象、几百字节，塞进 `PreferencesService` 的 key-value 里最省事。

新增一个 key：

```dart
// preferences_service.dart
static const String keyGarden = 'garden_state';
```

值是一个 JSON 字符串：

```json
{
  "planted": {
    "speciesId": "basil",
    "roundStart": "2026-11-22",
    "highWater": 12
  },
  "specimens": [
    { "speciesId": "mint", "start": "2026-09-01", "end": "2026-10-24", "days": 30 }
  ]
}
```

- `planted` 为 `null` = 当前没有在养的植物（首次安装 / 刚从标本册回来）。
- `highWater` 只增不减，每次计算后回写。
- `specimens` 只追加，不改序（按收进时间排列）。

### 4.2 接口

```dart
class PreferencesService {
  GardenState getGardenState();          // 解析失败时返回空状态
  Future<void> setGardenState(GardenState state);
  Future<void> resetGarden();            // 清空植物与标本册
}
```

模型放 `lib/features/garden/models/garden_state.dart`（不可变，`copyWith`）。

### 4.3 Provider

```dart
// lib/features/garden/providers/garden_provider.dart

/// 从 allDailySummariesProvider 派生，不额外查库
final gardenProvider = Provider<GardenView>((ref) { ... });

class GardenView {
  final PlantSpecies? species;   // null = 未种植
  final int grownDays;
  final int stage;               // 1..5
  final bool isMature;
  final int roundTarget;         // 30
  final List<Specimen> specimens;
}
```

`allDailySummariesProvider` 首页本来就在用，植物不引入任何新查询。

（注意：目前连续天数有两份实现——`today_summary_card.dart` 内联一份、`quick_record_sheet.dart` 的 `checkInStreakProvider` 一份。这次不动它们，但植物自己只留一套计算。）

---

## 5. 界面

### 5.1 首页（唯一常驻位置）

改 `today_summary_card.dart` 里那一行：

```
[植物 48px]  罗勒                       ( 3/5 )
             第 12/30 天
```

- 左侧新增 48px 植物图，其余结构不变（左侧文字列 + Spacer + 完成环）。
- 文案从「已连续记录 N 天」改为「第 N/30 天」——**这是刻意的**：连续天数是最强的焦虑源，而植物按累计长，两者并排会出现「连续 3 天，但第 12 天」的认知冲突。改用本轮进度。
- 未种植时：灰色空花盆剪影 + 「选一株」，点击打开选择面板。
- 长成未收：显示成株 + 「已长成」，不弹窗、不拦截。

植物点到 → 打开半屏面板（遵守 `glow-record-ux-principles`：记录相关一律底部半屏）。

### 5.2 植物面板（底部半屏）

`lib/features/garden/presentation/garden_sheet.dart`，沿用 `showGlowRecordSheet` 的呈现方式。

两种形态：

**选择态**（未种植 / 已长成 / 中途换株）

- 标题「选一株窗台香草」
- 三张卡片横向排列，每张：该物种**成株形态** + 名字
- 点卡片展开五阶段预览（让用户知道它会长成什么样，避免中途换株）
- 底部主按钮「种下」

**成长态**

- 大图（约占面板上半部分）
- 物种名 + 「第 12/30 天」+ 一条细进度条
- 一行统计：本轮记录了 12 天 · 最常记的是饮食
- 次按钮「分享植物卡」，链接到 `ShareImageService`
- 文字按钮「换一株」（见 5.5）

### 5.3 标本册

挂在 `data_overview_page.dart` 的 `ViewMode` 上，加第三个值：

```dart
enum ViewMode { list, calendar, herbarium }
```

- 不加导航入口、不加新页面框架。
- 网格布局，每张标本卡：植物剪影（去色/压平质感）+ 物种名 + 日期区间 + 记录天数。
- 空态：「还没有标本。长成第一株，它会出现在这里。」
- 点标本 → 大图 + 分享。

AppBar 现在的双图标切换在三种模式下来回循环会难用，改成 `PopupMenuButton` 或分段控件（实现时二选一，倾向分段控件，更直白）。

### 5.4 分享

**独立竖版模板 `PlantShareCard`，不改现有 `ShareCard`。**

`share_card.dart` 已经承载体重/饮食/习惯/进度条，再塞植物会挤。植物卡单独一份：

```
┌─────────────────────┐
│ GLOW                │  ← 同一枚品牌小标
│                     │
│    [成株大图]        │  ← 约占 60% 高度
│                     │
│ 罗勒                 │
│ 9月1日 – 10月24日     │
│ 记录了 30 天          │
│ ───────────────────  │
│ Glow                │  ← 页脚字标
└─────────────────────┘
```

沿用 `share_card.dart` 的两条硬约束（见 [[glow-share-card-design]]）：

1. **hairline 边框界定轮廓，不用投影**（`RepaintBoundary` 导出会裁掉边界外阴影）。
2. 画布用 `GlowColors.canvas → #FDF3E9` 极浅暖渐变，不用纯色。

字体：标题与数字 `GlowFonts.display`，正文 `GlowFonts.body`。色板只用现有 token。

**入口**：从植物面板 / 标本册直接进入，复用 `ShareImageService.instance.captureAndShare(key)`。
**不改 `share_page.dart`**——那个页面的日期范围选择逻辑对植物卡不适用，硬接进去只会互相污染。

### 5.5 换一株

允许，任何阶段都可以，但**进度归零**。

- 点击后展示一句中性事实：「换一株会重新开始，当前 12 天的生长会清空。」+ 确认按钮。
- 用语必须中性，不能用红色警告、不能写「确定要放弃吗」。
- 选择面板里展示五阶段预览，是把换株率压到最低的主要手段——用户种下前就知道它长什么样。

替代方案（**未采用**）：进度跟着槽位走、换物种不损失。那样「选什么」就没有分量了，而这份分量正是情绪价值的来源。**如果你更看重「绝不损失」，这条可以改，但要知道代价。**

---

## 6. 边界情况

| 场景 | 行为 |
|---|---|
| 同一天记多次 | 只算 1 天 |
| 记录日期在未来 | 不计入 |
| 用户删掉某天的全部记录 | 高水位挡住，植物不倒退 |
| 用户改系统时间往回拨 | 同上，高水位挡住 |
| 补录很久以前的日期（早于 `roundStart`） | 不计入本轮 |
| 补录本轮区间内空的日期 | 计入，植物前进一步（合理） |
| 长成后一直不选下一株 | 保持成株，首页一行「已长成」，不提示、不弹窗 |
| 设置里「清除所有数据」 | **同时清空植物与标本册**（记录没了，植物不该还在）。在 `settings_page.dart` 的 `_clearAllData` 里紧跟 `refreshAllModules` 之后调用 `resetGarden()` |
| ZIP 备份 / 恢复 | 植物状态加进导出载荷 `data.garden`；恢复时**仅当本地无植物时写入**，避免覆盖用户正在养的苗。旧备份没有该字段 → 跳过，不影响导入 |
| 卸载重装 | 全丢（与其他数据一致），靠备份 |
| Web | 与其他偏好一致：内存态，刷新即失。不特殊处理 |

---

## 7. 明确不做

写下来是为了以后不被慢慢加上去：

- ❌ 浇水 / 施肥 / 除虫等任何操作
- ❌ 枯萎、掉叶、变黄等任何负向视觉
- ❌ 货币、商店、稀有度、限时活动、签到奖励
- ❌ 推送通知（尤其「你的植物在等你」）
- ❌ 同时养多株 / 植物墙
- ❌ 给植物起名、头像、表情、对话
- ❌ 排行榜、好友互看
- ❌ 补签、复活卡

有名字有脸就会有人跟它说话，产品就得一直回话——那就不是轻记录了。

---

## 8. 落地顺序

### P0 · 能独立发布的最小闭环

| # | 内容 | 文件 |
|---|---|---|
| 1 | 物种枚举 + 阶段阈值 | `lib/features/garden/models/plant.dart` |
| 2 | 花园状态模型（不可变） | `lib/features/garden/models/garden_state.dart` |
| 3 | 持久化（读写 `garden_state`） | `lib/core/services/preferences_service.dart` |
| 4 | 派生 provider（天数 / 阶段 / 高水位回写） | `lib/features/garden/providers/garden_provider.dart` |
| 5 | 植物渲染组件（按 物种×阶段 取资源） | `lib/features/garden/presentation/widgets/plant_view.dart` |
| 6 | 选择 + 成长面板（底部半屏） | `lib/features/garden/presentation/garden_sheet.dart` |
| 7 | 首页那一行接入 | `lib/features/home/presentation/widgets/today_summary_card.dart` |
| 8 | 清库联动 `resetGarden()` | `lib/features/settings/presentation/pages/settings_page.dart` |
| 9 | 资源声明 | `pubspec.yaml` + `assets/plants/` |

### P1 · 情绪兑现

| # | 内容 |
|---|---|
| 10 | 长成时自动归档 + 一句轻提示（不弹窗） |
| 11 | 标本册第三个视图 | `lib/features/data_overview/presentation/pages/data_overview_page.dart` |
| 12 | 植物分享卡 + 接入 `ShareImageService` | `lib/features/garden/presentation/widgets/plant_share_card.dart` |

### P2 · 质感

| # | 内容 |
|---|---|
| 13 | 保存记录后植物的小幅生长动画（叶片轻摆 / 换阶段时更明显）+ 一次 `HapticFeedback` |
| 14 | 备份载荷加 `garden` |
| 15 | 追加番茄 / 橄榄 / 小麦 |

> 13 是「保存回执」这条线落地的位置：用户拍完照弹回首页，植物就在眼前动一下——记录动作和情绪反馈在同一个屏幕上完成，不新增任何界面。

---

## 8.5 实现记录（落地后补充）

### 落地时改了方案的地方

| 方案 | 实现 | 原因 |
|---|---|---|
| 资源手绘 15 张 SVG | **参数化生成**（`tool/plants/gen_plants.py`） | 手绘必然出现「第 3 阶段的盆比第 4 阶段宽」这类漂移；生成器保证同物种共用盆/茎/叶比例 |
| 每个阶段独立算画布 | **同物种共用 viewBox** | 逐阶段按内容裁剪会把幼苗放大到和成株一样大，「长大」这件事实质上消失了 |
| 长成后用户点按钮收进册子 | **长成即自动归档** | 要求一次点击就多了一个必须记住的动作，植物反而变成任务 |
| 换株清空进度 | 同（实现为 `clearPlanted`），且**不归档**未长成的植株 | 未长成也入册等于给「换株」一条获取路径，标本册会变成进度条 |
| 首页「已连续记录 N 天」 | 换成植物行 +「第 N/30 天」 | 连续天数是最强断签焦虑源；与累计生长并排会出现认知冲突 |

### 实现中修掉的真实缺陷

1. **冷启动不结算**：`gardenSettlementProvider` 只 watch 记录，而
   `PreferencesService` 是异步加载的 —— 第一次结算拿到空花园直接 return，
   之后不再重跑，高水位永远停在 0（UI 看着正常，因为它是实时算的）。
   修法：同时 watch `gardenNotifierProvider`，等 `planted != null` 再结算。

2. **`check_arb.py` 丢占位符**：`strip_plural_constructs` 把整个复数体
   替换成 `{count}`，导致复数分支里的 `{days}` 不被计入模板占位符，
   非复数语言的翻译被误报为不一致。同时它对 `=1{...}` 的数值选择器
   处理错误，把德/意语里作为**正文**的 `Neuester` 当成占位符。
   修法：分支标签（关键字与 `=N`）只剥标签、保留正文，且括号配对跳过嵌套。

### 验证过的路径（Android 模拟器 + 真实数据库）

- 首页植物行 → 选择面板（三株 / 五阶段预览 / 主按钮在拇指区）
- 种下 → 首页显示 1/30、阶段 0
- 成长面板：窗台场景、天数、进度条、下一阶段、统计三格
- 写入 30 天记录 → 重启后自动产出标本、`planted` 清空
- 标本册第三个视图：网格、区间 `10.24 – 11.22`、30 天
- 分享卡：GLOW 小标、窗台大图、物种名、区间、天数
- 阶段对比：第 1 天是一棵芽，第 29 天是饱满成株（共用 viewBox 后成立）

## 8.6 动效体系

新增 `lib/features/garden/presentation/widgets/plant_motion.dart`。
设计原则：**只动 Transform / Opacity，幅度小到「察觉不到在动，停下来觉得僵」**。

| 位置 | 动效 | 作用 |
|---|---|---|
| 首页植物牌 / 面板大图 | 静息呼吸：摆动 0.6° + 缩放 1.2%，周期 5.6s，支点在盆底 | 让植物「活着」，否则一眼看出是图标 |
| 阶段变化 | 交叉溶解 + 从下 10% 上顶 + `easeOutBack` 过冲 | 读作「长出来」，而不是「换了一张图」 |
| 天数读数 | 逐位滚动（`RollingNumber`），位数越多越慢 | 唯一在增长的量化指标，值得给重量 |
| 长成时刻 | 一圈暖光从盆底扩散 + 植株先压 4% 再弹性回弹 + `heavyImpact` | 这套功能里唯一配得上 heavy 反馈的时刻 |
| 成长面板 | 光柱先亮 → 台面后出 → 植物升起 → 文字最后，分段进场 | 有观看顺序，一次性全淡入显得廉价 |
| 选择面板 | 三株卡分开进场；五阶段从左到右依次「长出来」 | 种下前唯一能看到生长顺序的地方 |
| 标本册 | 网格错峰入场（每张 45ms，前 12 张） | 一册几十枚时也能读 |
| 分享卡 | 抬起 28px + 从 -1.2° 回正 + 缩放 | 像被「放」在桌上 |

**无障碍**：全部动效尊重系统「减少动态效果」（`MediaQuery.disableAnimations`），
关闭后直接呈现终态，不播运动。

### 动效实现中踩的三个真坑（都会导致「看不见」）

1. **`AnimatedBuilder` 的插值必须在 builder 内部计算。**
   放在 `build()` 顶部只在首帧求值一次，闭包会一直捕获首批（全 0）的值 ——
   动画跑完了，植物却永远不可见。日志里表现为 `SCENE_BUILD v=0.0` 只打印一次。

2. **`easeOutBack` / `elasticOut` 起步会返回负值。**
   直接喂给 `Opacity` 会让整棵子树不绘制。透明度必须用单调曲线
   （`easeOutCubic`），位移和缩放才用回弹曲线。

3. **`initState` 里不能调 `MediaQuery.of`。**
   会抛异常并中断后续代码（`forward()` 根本没执行）。
   改用 `getInheritedWidgetOfExactType<MediaQuery>()`，它不注册依赖、
   在 `initState` 与 `build` 里都可用。

## 9. 美术清单

已交付 **3 物种 × 5 阶段 = 15 张 SVG**，共约 19 KB。

- 生成器：`python3 -I tool/plants/gen_plants.py`
- `flutter_svg` 已验证可在当前锁定的 SDK 组合下解析（纯 Dart，
  只额外引入 `vector_graphics*`，不动 `win32`）。
- 画风：扁平 + 少量笔触，只用现有暖调色板，不用饱和新色。
- 窗台、光柱、影子**不在 SVG 里**，由 `WindowsillScene` 在 Flutter 里合成：
  深色模式才能跟着主题走，不用出第二套图。
- 同物种五个阶段**共用 viewBox**（按整组并集计算），
  这是阶段递进可见的前提，不要改成逐阶段裁剪。

## 10. 文案清单（17 种语言）

新增 key 约 14 个：

```
gardenChooseTitle      选一株窗台香草
gardenPlantAction      种下
gardenDayProgress      第 {day}/{total} 天
gardenMature           已长成
gardenSwitchAction     换一株
gardenSwitchConfirm    换一株会重新开始
gardenHerbariumTitle   标本册
gardenHerbariumEmpty   还没有标本
gardenSpecimenDays     记录了 {count} 天
gardenTopModule        最常记的是{module}
gardenShareAction      分享植物卡
gardenShareTitle       我的{species}
speciesBasil / Mint / Rosemary
```

三株植物名是真实植物名，**必须逐语言翻译**，不能直接复用英文。

流程按 [[glow-i18n-architecture]]：先改 `app_en.arb`（模板），再写脚本批量补 16 个语言，最后跑 `tool/i18n/gen.sh`（内含 `check_arb.py` 校验复数类别与占位符）。

---

## 11. 待你拍板的三处

1. **首页文案**：把「已连续记录 N 天」换成「第 N/30 天」——连带 streak 这个概念从首页消失。同意的话顺手把 `homeStreak` 的调用点去掉（key 保留）。这也是在拔掉最强的断签焦虑源。
2. **换株代价**：进度归零（推荐，保住「选择有分量」），还是进度随物种槽位保留（绝不损失，但选择变轻）。
3. **一轮多长**：30 天（推荐，一个月，和「月度」直觉对齐），还是 21 天（三周，更快看到结果）。
