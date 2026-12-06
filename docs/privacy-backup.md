# 隐私与备份策略

Glow 的产品承诺是：**所有数据留在本机，不上传任何服务器，用户拥有完全控制权。**
本文记录这条承诺在代码里具体是怎么兑现的，以及「换手机 / 防丢」这条连带代价。

## 数据放在哪里

| 数据 | 位置 | 说明 |
|---|---|---|
| 记录与设置 | `glow_health.db`（sqflite 私有数据库） | 体重、睡眠、饮水、饮食、运动、`user_preferences` |
| 照片 | 应用私有目录 `app_flutter/images/` | 压缩到 1920px / JPEG 85%，不写入系统相册 |
| 花园 | `user_preferences.garden_state`（JSON 字符串） | 当前植株 + 标本册 |

没有任何一张表、任何一个网络客户端：`pubspec.yaml` 里没有 HTTP 库，
`AndroidManifest.xml` 不申请 `INTERNET` 权限。

## 系统自动备份：已关闭

这是有意的取舍，不是遗漏。

**Android**：`AndroidManifest.xml` 里 `android:allowBackup="false"`，
`android:fullBackupContent="false"`，并配了
`res/xml/data_extraction_rules.xml` 把 cloud-backup 与 device-transfer
两个域都清空。关闭的理由：

- 默认行为会把数据库和照片加密上传到用户自己的 Google 账号 ——
  和「不上传任何服务器」字面冲突；
- 单个 App 的云备份上限是 25 MB，照片一多（约 50–80 张）就会整体超出，
  备份**静默失效**，用户永远不会知道。

**iOS**：`ios/Runner/AppDelegate.swift` 在启动时给 Documents 目录设置
`isExcludedFromBackup`。sqflite 数据库与照片都在 Documents 下，
所以这一个标记覆盖全部数据。iCloud 备份与 iTunes/Finder 备份都不再包含它们。

> 如果以后想允许「换机直传但不上云」，Android 侧改成
> `allowBackup="true"` + 只在 `<cloud-backup>` 里排除（保留 `<device-transfer>`），
> iOS 没有等价机制，需按机型自行评估。

## 换机与防丢：由 App 内的 ZIP 备份负责

系统备份关闭后，换机、丢机、误删 App 都意味着本机数据消失。Glow 用两条路径补偿：

1. **设置 → 导出数据 → ZIP**：包含五张记录表、`user_preferences`（含花园）
   和全部照片。这是「完整备份」，也是唯一能带到新手机的载体。
2. **设置 → 从旧手机导入**：一个说明面板 + 两个按钮
   （「从备份恢复」直接进入 ZIP 导入；「导出数据」给还没备份的人）。
   文案如实写明：数据只在这台手机上，系统备份已关。

记录攒到 3 天且从未备份过时，首页底部会出现**一次**安静的提醒卡片：

- 只有一个「导出数据」主按钮和一个「知道了」次按钮；
- 点任一按钮后永久不再出现（`user_preferences.backup_nudge_dismissed`）；
- 不弹窗、不推送、没有角标，也不在启动瞬间出现。

## 隐私说明里的对应措辞

`settingsPrivacyPoint4` 已从「卸载应用将删除所有本地数据」改成更完整的一段：
说明数据不离开本机、系统自动备份已关闭（所以数据不会经云端离开手机），
以及换机或丢机时未导出 ZIP 的记录会丢失。17 种语言同步更新。
