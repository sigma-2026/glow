<div align="center">

<img src="docs/hero-banner.png" alt="Glow — 纯本地个人健康记录 App" width="100%">

<br><br>

**把每天过成什么样子，记下来就够了。**<br>
一餐就是一张照片，睡眠和饮水是「是/否」两张大卡片，体重轻点箭头微调，平均两秒记一条。

[English](README.md) · [简体中文](README.zh-CN.md)

**MIT 协议** · **Flutter 3.50** · **17 种语言** · **零 `INTERNET` 权限** · **[下载 APK](#下载安装android-apk)**

</div>

<br>

## 为什么做 Glow？

大多数健康 App 把好好生活变成填表：扫条形码、算克数、催连续打卡、再把身体数据传上别人的云端。

Glow 反其道而行：

- **两秒记完，拇指优先**：所有记录都在底部半屏完成，拍照是主路径，不算热量、不填冗长表单。
- **不催促、不制造焦虑**：窗台香草按「累计记录天数」生长。忙了一周没记？不会枯萎、不会清零、没有金币惩罚。
- **架构级隐私保护**：Android 端**不申请 `INTERNET` 权限**。无账号、无统计、无云同步，记录和压缩照片永远只留在手机里。

## 动态演示

<p align="center">
  <img src="docs/demo.gif" alt="Glow 产品交互演示动图" width="92%">
</p>

## 界面预览

<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/home-light.png" alt="首页 — 浅色模式" width="100%"><br>
      <sub><b>首页 · 浅色</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/home-dark.png" alt="首页 — 暗黑模式" width="100%"><br>
      <sub><b>首页 · 暗黑</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/record-sheet.png" alt="底部半屏记录面板" width="100%"><br>
      <sub><b>底部快捷记录</b></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/charts-dark.png" alt="体重趋势图" width="100%"><br>
      <sub><b>趋势与统计</b></sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/home-zh-dark.png" alt="中文暗黑模式首页（已种罗勒）" width="24%">
  &nbsp;&nbsp;
  <img src="docs/screenshots/garden-picker.png" alt="窗台香草园选种" width="24%">
</p>

## 窗台香草园

今天记下*任何一项*（一餐、一杯水、一次体重），窗台上的香草就会悄悄长大一步。**累计 30 天**长成后收进标本册，再选下一株。

<p align="center">
  <img src="assets/plants/basil_0.svg" width="76" alt="第 0 天">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_1.svg" width="76" alt="第 3 天">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_2.svg" width="76" alt="第 10 天">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_3.svg" width="76" alt="第 19 天">&nbsp;&nbsp;&nbsp;
  <img src="assets/plants/basil_4.svg" width="76" alt="第 30 天">
  <br>
  <sub><b>罗勒</b>（0 → 3 → 10 → 19 → 30 天） · 另有<b>薄荷</b> <img src="assets/plants/mint_4.svg" width="22" align="absmiddle"> 与<b>迷迭香</b> <img src="assets/plants/rosemary_4.svg" width="22" align="absmiddle"></sub>
</p>

## 功能一览

| 模块 | 一键记录 | 查看与延伸 |
| --- | --- | --- |
| **体重** | 箭头微调 / 数字输入（0.1 kg 精度） | 趋势图、区间切换、目标进度 |
| **饮食** | 拍照（主路径）/ 相册 / 文字，5 种餐别 | 按日浏览、健康标签 |
| **运动** | 拍照 / 一键打卡可选补备注 / 纯文字 | 按日浏览、点击编辑备注 |
| **睡眠** | 「目标时间前睡了吗」两张大卡片 | 达标率、历史打卡格 |
| **饮水** | 「喝够目标量了吗」两张大卡片 | 达标率、历史打卡格 |
| **轻断食** | 自定义窗口 + 手动开始/结束 | 实时状态、历史记录、记今日饮食自动收尾 |
| **总览与分享** | — | 日历/列表切换、隐藏体重/备注分享卡 |
| **小组件与备份** | 5 种尺寸 Android 桌面小组件 | 完整 ZIP 备份、Excel 导出、一键清库 |

## 默认隐私承诺

| 问题 | Glow |
| --- | --- |
| 需要注册账号或登录吗？ | **不需要** |
| 申请 Android `INTERNET` 权限吗？ | **不申请** |
| 会上传数据或接入统计 SDK 吗？ | **不会** |
| 开启 Android / iOS 系统云自动备份吗？ | **已关闭**（[详见说明](docs/privacy-backup.md)） |
| 能随时完整导出并清空数据吗？ | **可以**（ZIP 含照片 + Excel） |

## 下载安装（Android APK）

前往仓库的 **Releases** 页面下载正式签名安装包：

- **`arm64-v8a`**：绝大多数现代安卓手机首选（体积最小）
- **`armeabi-v7a`**：较老的 32 位安卓设备
- **`x86_64`**：模拟器或 x86 平板
- **`universal`**：不确定架构时直接下这个

每个版本均附带 `SHA256SUMS.txt` 用于校验文件完整性。

## 从源码构建

```bash
# 需要 Flutter 3.50（详见 BUILD.md）
flutter pub get
./tool/i18n/gen.sh          # 生成 app_localizations*.dart 并校验 17 份 ARB
flutter run
```

运行检查与测试：

```bash
flutter analyze --no-fatal-infos
flutter test                # 114 个单元与契约测试
```

<details>
<summary><b>目录结构与技术栈</b></summary>

<br>

- **Flutter 3.50 / Dart 3.13+**、`flutter_riverpod`、`sqflite`、`flutter_image_compress`
- `fl_chart`、`table_calendar`、`flutter_animate`、`excel`、`syncfusion_flutter_xlsio`
- 原生 Kotlin Android 桌面小组件（`RemoteViews` 直读同一个 SQLite）
- 官方 `gen-l10n` 支持 **17 种语言**（含阿拉伯语 RTL 与 2.5× 大字号适配）

```text
lib/
  core/            主题 token、路由、共享 Provider、底层服务、公共组件
  data/            核心数据模型与 Repository
  features/
    home/          首页（香草园 + 今日记录 + 体重卡片）
    quick_record/  底部半屏记录面板与快捷相机
    meal/ exercise/ sleep/ water/ weight/ fasting/
    data_overview/ charts/ share/ garden/ settings/
  l10n/            17 个 ARB 源文件（生成物不入库）
android/           Kotlin 小组件、签名配置、备份规则
ios/               Runner 工程与备份排除配置
tool/              发版、多语言、资源脚本
docs/              设计文档、隐私与备份策略、发布说明
test/              114 个单元与契约测试
```

</details>

<details>
<summary><b>发版流程（维护者）</b></summary>

<br>

- **GitHub Actions 自动发版**：推送 `v*` 标签触发 [`.github/workflows/release.yml`](.github/workflows/release.yml)，自动构建分 ABI + 通用 APK、生成 `SHA256SUMS.txt` 并发布 Release（需配置签名 Secrets）。
- **本机离线签名发版**：执行 `./tool/build_release.sh` 后运行 `./tool/publish_release.sh <tag>`（见 [docs/github-publish.md](docs/github-publish.md)）。

</details>

## 参与贡献、安全与协议

- 欢迎提 Issue、PR 或校对 17 种语言翻译，详见 [CONTRIBUTING.md](CONTRIBUTING.md)。
- 如发现安全或数据完整性问题，请按 [SECURITY.md](SECURITY.md) 私密反馈。
- 本项目基于 **[MIT 协议](LICENSE)** 开源（复用请保留 `sigmaliu` / `sigma-2026/glow` 署名，按「现状」提供，无任何担保）。

> **第三方许可提示**：`syncfusion_flutter_xlsio` 使用 Syncfusion 商业授权组件，下游分发者需自行确认授权资格。
