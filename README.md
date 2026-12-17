# Glow

**把每天过成什么样子，记下来就够了。**

Glow 是一个 Flutter 写的个人健康记录 App。一餐就是一张照片，睡眠和饮水是「是/否」的两个大卡片，体重用两侧箭头调一下。所有记录都在底部半屏完成，拍照是主路径，平均两秒记一条。

数据只留在手机上：没有账号、没有网络请求、不申请 `INTERNET` 权限。

<p align="center">
  <img src="docs/home.png" width="300" alt="Glow 首页">
</p>

## 特点

- **轻记录**：饮食只记「照片 + 餐别」，不记热量、食物和份量；睡眠与饮水一键即完成。
- **底部半屏**：所有记录面板从屏幕底部升起，主按钮落在拇指区。
- **不催促**：窗台香草园按「累计记录天数」生长（不连续、不枯萎、不做货币与签到），首页只回答「今天记了吗」。
- **数据在本机**：全部落在应用私有目录；Android 与 iOS 的系统自动备份同样关闭（见 [docs/privacy-backup.md](docs/privacy-backup.md)）。
- **完全掌控**：ZIP 完整备份（记录 + 设置 + 花园 + 照片）、Excel 导出、一键清库。
- **17 种语言**，含阿拉伯语 RTL 与 2.5× 大字号适配。
- **Android 桌面小组件**：五种尺寸，以植物为主角。

## 功能

| 模块 | 记录方式 | 查看 |
|---|---|---|
| 体重 | 箭头微调 / 文字补录，只存到 0.1 kg | 趋势图、范围切换、减重目标 |
| 饮食 | 拍照（主路径）/ 相册 / 文字补录，早午晚餐 + 零食 + 饮料 | 按日浏览、健康标签 |
| 运动 | 拍照 / 文字补录 | 按日浏览、备注 |
| 睡眠 | 「1 点前睡了吗」两张大卡片 | 达标率 |
| 饮水 | 「喝够 1 升了吗」两张大卡片 | 达标率 |
| 总览 | — | 日历 / 列表、周统计 |
| 图表 | — | 体重趋势、五项达标率 |
| 花园 | 有记录就算一天，累计 30 天长成 | 标本册、换株 |

## 技术栈

- Flutter 3.50 / Dart 3.14，`flutter_riverpod` 状态管理
- `sqflite` 本地数据库；照片经 `flutter_image_compress` 压缩后存私有目录
- `fl_chart` 图表、`table_calendar` 日历、`flutter_animate` 动效
- 官方 gen-l10n 多语言，`excel` + `syncfusion_flutter_xlsio` 导出表格
- 原生 Android 桌面小组件（RemoteViews，直接读同一个 SQLite）

## 快速开始

```bash
# 需要 Flutter 3.50（项目锁定此版本，见 BUILD.md）
flutter pub get
flutter gen-l10n          # 或 ./tool/i18n/gen.sh（带 ARB 一致性校验）
flutter run
```

Android release 需要正式签名密钥库（不入库），完整说明见 [BUILD.md](BUILD.md)。

## 目录结构

```
lib/
  core/          主题 token、路由、数据库、导出/备份、服务
  data/          模型与仓储
  features/
    home/        首页（植物 + 今日记录 + 体重）
    quick_record/底部半屏记录面板
    meal/ exercise/ sleep/ water/ weight/   五个模块
    data_overview/ charts/ share/ garden/   总览、图表、分享卡、花园
    settings/    设置与数据管理
  l10n/          17 个 ARB（app_localizations*.dart 为生成物，不入库）
android/         Kotlin 桌面小组件、签名配置、备份规则
ios/             Runner 工程与备份排除
tool/            构建、多语言、植物资源生成脚本
docs/            设计文档、测试报告、隐私与备份策略
test/            88 个单元测试
```

## 测试

```bash
./tool/i18n/gen.sh   # 生成物不入库，test/analyze 前必须先生成
flutter analyze
flutter test
```

CI（`.github/workflows/ci.yml`）在每次 push / PR 上跑同样的检查，并验证 release 能编译；**发布包在本机签名**，密钥库与口令永远不进仓库和 CI。

## 发版

APK：`./tool/build_release.sh` 按 ABI 分包、核对证书后输出到 `build/app/outputs/flutter-apk/`。
GitHub Release 用 `./tool/publish_release.sh <tag>` 上传已构建好的包（见 BUILD.md）。

## 开源协议

本项目基于 **MIT 协议** 开源，详见 [LICENSE](LICENSE)。

以下内容**属于声明，非附加条款**，不构成对 MIT 协议的修改或额外限制：

- **署名**：复用、修改或二次分发本项目代码时，请保留原作者署名（`sigmaliu`）及版权与许可声明。
- **来源标注**：引用、衍生或二次发布时，建议注明项目来源仓库地址：<https://github.com/sigma-2026/glow>。
- **免责**：本项目按「现状（AS IS）」提供，不对适用性、准确性、健康记录结果或特定用途作任何明示或暗示的担保；使用、修改、构建或部署本项目所产生的任何风险与损失均由使用者自行承担。

> 注意：`syncfusion_flutter_xlsio` 是 Syncfusion 的商业授权组件，使用者需自行确认授权。
