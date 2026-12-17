# privacy 的真实使用报告

（目标用户：对隐私敏感、准备换手机/重装的技术型用户）

## 使用路径
- `u reset` 全新启动 → 首页点 Water:Yes / Sleep:Yes / Workout check-in → More record options → Weight 输入 68.5 kg 保存 → Snap to log 拍照（首次弹出系统相机权限 → While using the app → Take a photo）记录午餐。
- Settings 首屏（Profile / Habit goals / Data）→ Export data 弹窗看 ZIP/Excel 说明 → 选 ZIP → 系统分享面板（Sharing 1 file… Health-backup_*.zip）→ 返回；再选 Excel → 分享面板（health-records_*.xlsx）→ 返回。
- Settings 下滑 → Record stats（1/1/1/1/1，总 5）→ Storage stats（Database 92.0 KB，Photos (1) 72.9 KB，Total 164.9 KB）。
- Settings → Import from another phone 底部面板（说明长文 + Restore from a backup + Export data）→ Restore from a backup → 系统文件选择器（Recent 为空 → Show roots → Downloads）→ 依次选择：`notglow.zip`（非 ZIP 文本）→ 错误提示；`glow_like_empty.zip`（含 data.json 的合法 ZIP）→ 错误提示；`valid_glow.zip`（手工构造的 Glow 格式 4 条记录备份）→ “Import complete / Imported 4 records”；`fake.xlsx`（损坏 xlsx）→ 错误提示。
- Settings → Clear all data → 第一次确认弹窗（清单列表 + 红色警告）→ Continue → 第二次确认（输入 delete）→ Confirm delete → Record stats / Storage stats / 首页 / Overview 核对是否清零 → 回 Settings 看名字、权限是否残留。
- Settings → Sync weight from Health Connect → 说明弹窗 → Continue → 系统 Health Connect 授权页（Weight. Read Access Off → On → Allow）→ 返回 Settings（On · Last synced Dec 17）→ 点击该行看「Turn off / Cancel / Sync now」弹窗 → Cancel。
- Settings → About → Privacy 弹窗通读文案。
- `adb dumpsys package com.glow.app` 核对权限清单与运行时授权状态（导出前后、清空数据后各一次）。
- 结束时已 `u unlock privacy`，并删除推送到 `/sdcard/Download/` 的 4 个测试文件。

## 发现与建议

### [P1] “导出”其实只是“分享到别的 App”，没有保存到本机的明确出口；取消分享也没有任何反馈
- 位置：Settings → Export data（ZIP / Excel）
- 现象：选 ZIP 或 Excel 后直接跳到系统分享面板 “Sharing 1 file / Healthy_Friend_health-backup_1797482409007.zip”，可选项只有 Quick Share、Drive、Bluetooth、Gmail、Gmail、Messages、Chat——**没有 “Save to Files / 保存到下载目录” 一类的本地出口**。对一个明确不想把健康数据交给云的用户，这个面板上的主要目标全是云/通讯 App。按返回键取消后，App 没有任何“未保存/已取消”的提示。分享文案 `exportShareText` 还是默认的 “My health records”，与备份场景不符。
- 复现：Settings → Export data → ZIP archive → 看分享面板；按返回键关闭 → 界面无任何提示。
- 建议：导出面板先提供“保存到本机（Downloads/Glow）”，用 SAF `ACTION_CREATE_DOCUMENT` 让用户选位置并给出“已保存到 …”的确认；系统分享作为第二选项，并提示“分享后文件会离开本机，请只发给你信任的人/位置”。修改分享文案为备份主题并去掉默认的 “My health records”。
- 证据：`.screenshots/e2e/privacy/04_after_tap_zip.png`、`05_share_sheet_more_targets.png`、`09_excel_share_sheet.png`

### [P1] “已备份”状态在文件刚生成到临时目录时就打上，取消分享/从未保存也算已备份；设置里也看不到“上次备份时间”
- 位置：ExportService.exportToZip 在 `Share.shareXFiles` 之前就调用 `PreferencesService.markBackedUp()`；BackupNudgeCard 点导出后也直接 dismiss
- 现象：导出 ZIP 后按返回取消分享，App 已把 `last_backup_at` 写库、首页一次性备份提醒从此永久消失；Settings 里任何位置都不显示“上次备份：…”（`getLastBackupAt()` 只用于隐藏提醒，没有展示）。用户没有任何办法确认自己手里到底有没有一份可用的备份、上一次是什么时候。
- 复现：导出 ZIP → 在分享面板按返回 → 再进 Settings 找“上次备份”，不存在；首页备份提醒不会再出现（代码逻辑；本次仅 1 天数据，首页提醒未触发）。
- 建议：只有用户实际完成保存（SAF 保存成功 / 分享目标返回结果）才更新 `last_backup_at`；Settings 的 Export data 行副标题显示 “Last backup: Dec 17, 14:02 · 14 records, 1 photo”，并在备份过期（如 >30 天或新增记录后）时给温和提示；取消分享时不改状态。
- 证据：`.screenshots/e2e/privacy/04_after_tap_zip.png`、`02_settings_data_section.png`（设置页无上次备份信息）；代码 `lib/core/services/export_service.dart` L897-900、`lib/features/home/presentation/widgets/backup_nudge_card.dart` L142-159

### [P1] “Clear all data” 不彻底：名字/偏好设置保留，系统权限（相机、Health Connect 读取）也保持已授权
- 位置：Settings → Clear all data（两次确认后的执行逻辑）
- 现象：确认弹窗逐条列出将删除 “All weight/sleep/water/meal/exercise records、Windowsill herb garden、Intermittent fasting”，并说 “This will permanently delete all of the following”。清空后 Record stats 全 0、首页 0/5、Overview “No records yet”，这些都对；但：① 设置 → Profile 的 Name 仍是导入来的 “Restored User”（`user_preferences` 未清）；② `dumpsys package com.glow.app` 显示 `android.permission.CAMERA: granted=true`、`android.permission.health.READ_WEIGHT: granted=true` 清空后依然为 true——Health Connect 授权没有随“清空”收回，App 里也没有任何提示告知用户去哪里撤销。对隐私敏感用户来说，“清空全部数据”后仍保留写入的名字和健康数据读权限，是明显的信任缺口。
- 复现：记一条数据 → Clear all data → 输入 delete 确认 → 回 Settings 看 Name（仍为旧值）；adb dumpsys 看 runtime permissions。
- 建议：清空弹窗明确区分“会删除的记录”与“会保留的本机设置（名称、目标、外观、语言）”，并提供“同时恢复默认设置”选项；执行后如已授予 Health Connect 权限，在成功 Snackbar 里说明“Glow 已关闭同步；系统 Health Connect 授权未收回，可在 Health Connect 设置中撤销”（或调用撤销接口），并附“去 Health Connect 设置”入口。
- 证据：`.screenshots/e2e/privacy/17_clear_all_first_confirm.png`、`23_username_left_after_clear.png`、`26_health_connect_enabled.png`；dumpsys 输出（清理后）：`CAMERA: granted=true`、`health.READ_WEIGHT: granted=true`

### [P1] 备份 ZIP 是明文（data.json 含全部健康记录 + 原始照片），面板把文件递给 Drive/Gmail 时没有任何“未加密”提示
- 位置：Export data → ZIP；Privacy 说明
- 现象：导出的 `*_health-backup_*.zip` 是普通 ZIP：`data.json` 明文 JSON 加 `images/*.jpg`，没有密码或加密。App 直接把它交给系统分享面板，而模拟器上最显眼的分享目标就是 Google Drive / Gmail。“敏感健康数据+明文文件+一键进云”的组合，恰恰是隐私用户可以反感的路径；Privacy 弹窗也只字未提备份文件不加密。
- 复现：Export data → ZIP archive → 分享面板可见 Drive/Gmail；ZIP 格式由 `_encodeZipInIsolate` 直接打包 JSON（代码佐证）。
- 建议：至少在导出格式弹窗里写一句 “Backup files aren't encrypted — keep them somewhere only you can access”；可选提供加密导出（用户密码，AES），或在导入时提示“此备份未加密”。同时把系统分享面板放在“保存到本机”之后（见第一条）。
- 证据：`.screenshots/e2e/privacy/03_export_format_dialog.png`、`04_after_tap_zip.png`

### [P1] “Import from another phone → Restore from a backup” 没有任何确认/预览，直接合并并覆盖已有偏好
- 位置：Settings → Import from another phone 底部面板 → Restore from a backup
- 现象：该入口（`_importData(skipConfirm: true)`）故意跳过确认弹窗，注释说面板长文已经解释过；但面板只解释了“数据只在本地、系统备份已关、建议先导出 ZIP”，**没有说明导入会与现有记录合并、同日冲突时导入数据覆盖本机**（这句只在另一个 “Import data” 入口的确认框里出现）。实测选 `valid_glow.zip` 后直接出现 “Import complete / Imported 4 records”，没有预览备份时间/记录数/来源名字，而且 Profile 的 Name 被备份里的 “Restored User” 静默替换。换机用户最依赖的正是这条路径，却没有“我要导入的是什么、会改动什么”的确认。
- 复现：Settings → Import from another phone → Restore from a backup → 文件选择器选一个 Glow ZIP → 直接弹出完成结果。
- 建议：导入前弹一个“备份预览”确认：文件名、导出时间、包含的记录数/照片数、本机现有数据量，以及“合并，同日冲突以备份为准，个人名称/目标等设置会被备份覆盖”的明确提示；让两个入口行为一致。
- 证据：`.screenshots/e2e/privacy/10_move_to_new_phone_sheet.png`、`15_import_valid_result.png`

### [P2] 清空后 Storage stats 的 Database 仍是 92.0 KB（0 条记录、0 张照片），像是“没清干净”
- 位置：Settings → Storage stats（清空后）
- 现象：清空前 Database 92.0 KB、Photos (1) 72.9 KB、Total 164.9 KB；清空后 Record stats 全 0、Photos (0) 0 B，但 Database 仍显示 92.0 KB、Total used 92.0 KB。这是 SQLite 文件未 VACUUM 的物理大小，却在“Clear all data → All data cleared”之后给出“还占 92 KB”的矛盾信号。
- 复现：有数据时 Clear all data → Storage stats 对比。
- 建议：清空时执行 `VACUUM`（并在成功后重算大小），或把这一行标注为“Database file size (space may not shrink immediately)”，不要写“Total used”绝对值。
- 证据：`.screenshots/e2e/privacy/08_storage_stats.png`、`21_storage_stats_after_clear.png`

### [P2] 含 data.json 但不是 Glow 结构的 ZIP，错误提示说“data.json is missing”
- 位置：导入 ZIP 的错误文案 `exportInvalidZipNoData`
- 现象：选了 `glow_like_empty.zip`（合法 ZIP、带 `data.json`，但内容是 `{"version":"1.0.0","appName":"glow_app","data":{}}` 这类非 Glow 备份结构），Snackbar 显示 “Import ZIP backup failed / Invalid backup file: data.json is missing”。文件里明明有 data.json，提示与事实相反，用户会以为文件传坏了。对照 `notglow.zip`（文本文件伪装 .zip）给出的是 “This backup file is damaged or isn't a Glow backup.”，基本合理。
- 复现：把任意含 data.json 的非 Glow ZIP 放进 Downloads → Import from another phone → Restore from a backup → 选它。
- 建议：区分“不是 ZIP/损坏”“是 ZIP 但没有 data.json”“有 data.json 但不是 Glow 备份/版本不支持”等错误，并统一用当前语言给出；第二条的文案应是 “This backup wasn't created by Glow” 或 “Unsupported backup version”。
- 证据：`.screenshots/e2e/privacy/14_import_glow_like_empty.png`

### [P2] 损坏的 .xlsx 直接把英文开发异常吐给用户且被截断
- 位置：导入损坏 Excel 的 Snackbar
- 现象：`fake.xlsx`（错误内容）→ “Import Excel spreadsheet failed / Couldn't parse Excel: Unsupported operation: Excel format unsupported. Only .xlsx file …”（被 `maxLines: 2` 截断）。原始异常文本对用户没有意义。
- 复现：Downloads 放入损坏 xlsx → Import from another phone → Restore from a backup → 选它。
- 建议：对 `excelParseFailed` 给出用户向文案（如 “This Excel file couldn't be read. Make sure it's a .xlsx exported by Glow and wasn't edited.”），把原始 detail 只写日志、或放在“详情”折叠里。
- 证据：`.screenshots/e2e/privacy/16_import_fake_xlsx_result.png`

### [P2] 首次打开相机时没有任何 App 内的权限说明；系统弹窗直接问“拍照和录制视频”
- 位置：首页 Snap to log → 系统相机权限弹窗
- 现象：点 Snap to log 立即弹系统框 “Allow Glow to take pictures and record video? / While using the app / Only this time / Don't allow”。App 在弹窗前没有任何解释：为什么需要相机、照片只存在应用私有目录、不会进系统相册、不录像。系统文案中的 “record video” 会让隐私用户疑惑（应用只拍照，且 Manifest 显式移除了 RECORD_AUDIO）。
- 复现：新装后首次点 Snap to log，截图即可。
- 建议：首次进入内置相机前展示一行/一页简短说明（“Glow 用相机拍餐食照片，照片只保存在 App 私有目录，不上传、不写入系统相册，只拍照不录像”），再请求权限；拒绝后保留 Library 入口与清晰的“去系统设置开启”引导。
- 证据：`.screenshots/e2e/privacy/01_camera_permission_prompt.png`

### [P2] “Import from another phone” 说明文案的关键句有歧义
- 位置：Settings → Import from another phone 底部面板正文
- 现象：原文 “Your system backup is turned off, so moving to a new phone or losing this one means the data goes with it.” —— “the data goes with it” 既可理解为“数据会跟着旧手机一起消失”（本意），也可读成“数据会跟着你走/一起过去”（相反意思）。对“换机流程是否说得清”很关键的一段话反而让人拿不准。
- 复现：打开该面板看正文。
- 建议：改成无歧义说法，例如 “System backup is off: if you lose this phone or move to a new one, records that aren't in an exported ZIP are gone. Export a ZIP backup first, then use Restore from a backup on the new phone.”
- 证据：`.screenshots/e2e/privacy/10_move_to_new_phone_sheet.png`

### [P2] 有两个导入入口、行为不一致（一个要确认，一个直接导入）
- 位置：Settings → Data 区块：Export data / Import from another phone / Import data（下方，带确认框）
- 现象：同一屏里既有 “Import from another phone”（→ Restore from a backup，跳过确认）又有 “Import data | Detects ZIP or Excel files automatically”（弹确认框说明合并规则）。前者是换机用户第一眼看到的入口反而是无确认版本；两者文案也未说明区别（ZIP 完整备份 vs Excel 只含记录）。
- 复现：在 Settings 的 Data 区块上下浏览两处入口，分别点开对比。
- 建议：合并为一个 “Import / Restore” 入口，或把 “Import data” 的说明改为 “Import an Excel file (records only, no settings/photos)”，ZIP 恢复统一走带预览确认的流程。
- 证据：`.screenshots/e2e/privacy/10_move_to_new_phone_sheet.png`、`02_settings_data_section.png`

### [P2] Health Connect：授权后系统权限在“Turn off”与“Clear all data”后都不收回，且 App 无撤销指引；Privacy 页也完全没提 Health Connect
- 位置：Settings → Sync weight from Health Connect（开启/关闭弹窗）、Settings → Privacy
- 现象：开启流程本身做得不错：说明弹窗写明“只在本机读取、不覆盖自己记的、只读最近 30 天、Continue?”，系统授权页只有 Weight Read，开启后行副标题 “On · Last synced Dec 17”，再次点开有 “Glow only reads. It never writes weight back to Health Connect.” + Turn off / Sync now。但：① Turn off 只关 App 开关，Android 的 `health.READ_WEIGHT` 仍 `granted=true`（清空数据后同样仍为 true），用户以为“关掉/清掉”就收回了；② 只有拒绝时文案才提到 Health Connect settings，关闭时没有说明“系统授权仍在，可去 Health Connect 撤销”；③ 授权后立刻显示 “Last synced Dec 17”，即使没有导入任何记录（无 “Already up to date / Imported 0” 的常驻显示），容易误以为已同步到数据；④ Privacy 弹窗 4 条承诺里没有一句提到 Health Connect 读取这一“从系统健康库读数据”的能力。
- 复现：开启 HC 同步并 Allow → 看 Settings 行；Turn off；adb dumpsys 查 READ_WEIGHT 仍 granted；打开 Privacy 弹窗。
- 建议：Turn off 的 Snackbar 写明“App 内同步已关闭；已授予 Health Connect 的读取权限请在 Health Connect → Glow 中撤销”并提供跳转；Privacy 弹窗增加第 5 条“Health Connect：只读取体重，只读不写，只在本机，可随时撤销”。上次同步副标题区分“Synced, no new records”与“Imported N”。
- 证据：`.screenshots/e2e/privacy/24_health_connect_dialog.png`、`25_health_connect_permission_page.png`、`26_health_connect_enabled.png`、`27_health_connect_on_dialog.png`、`28_privacy_dialog.png`

### [P2] Privacy 说明页是一段静态宣言：缺少权限清单、完整政策入口、加密/分享提醒，且有重复
- 位置：Settings → About → Privacy 弹窗
- 现象：文案 4 条：数据只在设备、照片只在私有目录不进系统相册、随时可导出完整备份、系统备份已关/丢机灭失风险；底部 “You have full control over your data.” 优点是把“系统备份关掉”的代价讲清楚了（这点值得肯定）。不足：① 没有列出实际权限用途（相机、Health Connect 只读、照片选择器）；② 没有指向完整隐私政策/数据存放位置（数据库路径、照片目录）的入口；③ “never uploads (point 1 和 point 4 各说一遍)” 重复；④ 没有提到导出备份未加密、分享后文件会离开本机；⑤ 是对话框而非可滚动的独立页面，长文在更大字体下可能溢出（本次窄屏正常）。
- 复现：Settings 下滑到底 → Privacy。
- 建议：改为独立页面，分组呈现：数据在哪（本机数据库/私有图片目录）、我们用了哪些权限及用途、导出/备份怎么工作（加密与否、建议保存位置）、如何彻底删除（清空数据会删什么/留什么、如何撤销系统权限）、完整隐私政策链接/版本日期。
- 证据：`.screenshots/e2e/privacy/28_privacy_dialog.png`

### [P2] Manifest 申请了 `READ_MEDIA_IMAGES`，但产品承诺“走系统照片选择器、不申请存储权限”
- 位置：AndroidManifest 权限清单
- 现象：`dumpsys package com.glow.app` 的 requested permissions 为：`READ_MEDIA_VISUAL_USER_SELECTED`、`READ_MEDIA_IMAGES`、`CAMERA`、`health.READ_WEIGHT`（`READ_MEDIA_IMAGES` 当前 granted=false，因为用系统 Photo Picker 选择照片时并不需要该权限）。Manifest 注释也写着“照片只写入应用私有目录……由 image_picker 走 Photo Picker 兼容层，同样不申请存储权限”，却仍声明了 `READ_MEDIA_IMAGES`。对会给用户看“权限清单”的技术型用户，申请了却没用到的媒体权限是不必要的攻击面和信任扣分项。
- 复现：`adb shell dumpsys package com.glow.app | grep -A6 "requested permissions"`。
- 建议：移除 `READ_MEDIA_IMAGES`、`READ_MEDIA_VISUAL_USER_SELECTED`（确认 Photo Picker 路径无需它们），使实际权限清单与隐私文案一致，并在 Privacy 页列出最终清单。
- 证据：`.screenshots/e2e/privacy/01_camera_permission_prompt.png`（权限弹窗）；dumpsys 输出

### [P3] 导入结果只报“Imported 4 records”，没有冲突/覆盖说明，也不显示备份来源信息
- 位置：Import complete 弹窗
- 现象：结果弹窗只按类型列出条数（Weight/Sleep/Water/Meal/Exercise/Photos）和 “Imported 4 records”，未说明“其中多少条新增、多少条覆盖了同日旧记录”，也未显示导入的备份导出时间（`version` 字段明明读到了但界面不展示）。
- 复现：导入任意 ZIP 后看结果弹窗。
- 建议：增加一行 “Backup from Dec 16 · added X, replaced Y”，把覆盖数量明示出来；覆盖前预览里也显示。
- 证据：`.screenshots/e2e/privacy/15_import_valid_result.png`

### [P3] 备份文件名用毫秒时间戳且带用户名，不好辨认、改真名后外泄
- 位置：导出文件名 `{username}_health-backup_{timestamp}.zip` / `{username}_health-records_{timestamp}.xlsx`
- 现象：分享面板中显示 `Healthy_Friend_health-backup_1797482409007.zip`；时间戳是 epoch 毫秒，无法一眼看出哪天/几点备的份；文件名里带用户昵称（默认 “Healthy Friend”，用户改成真名后，发给任何人的文件名都会带上真名）。
- 复现：Export data → ZIP/Excel → 看分享面板文件名。
- 建议：改为 `Glow-backup-2026-12-17-1450.zip` 这种可读时间格式；默认不含昵称或放在 ZIP 内 metadata 里。
- 证据：`.screenshots/e2e/privacy/04_after_tap_zip.png`、`09_excel_share_sheet.png`

### [P3] 清空数据的第一次确认框说“Consider exporting a backup first”，却没有导出按钮
- 位置：Clear all data 第一次确认弹窗
- 现象：弹窗底部红色提示 “This can't be undone! Consider exporting a backup first.”，但操作按钮只有 Cancel / Continue；此时要导出得先取消、滚回 Data 区块再点 Export data。用户已经把数据删干净前最容易冲动点 Continue。
- 复现：Settings → Clear all data → 看弹窗。
- 建议：在红色警告旁加一个 “Export backup first” 文字按钮（直接走导出→保存到本机）；或至少在 Continue 前给“导出并继续”路径。
- 证据：`.screenshots/e2e/privacy/17_clear_all_first_confirm.png`

## 亮点（值得保留的）
- 清空数据有真正两层保护：第一层逐条列出将删除项 + 红色 “This can't be undone!”；第二层要求键入 “delete”，按钮在校验通过前置灰，键盘弹出时对话框可滚不溢出（`18_clear_all_second_confirm.png`）。清空后首页 0/5、Overview “No records yet”、Record stats 全 0、Photos 0 B，数据确实清掉了（除上面 P1 的偏好/权限残留）。
- Health Connect 首次开启先弹 App 内说明（只读、不覆盖手记、最近 30 天、Continue?），系统授权页只出现 Weight 读取，确实是只读不写；开关态弹窗再次强调 “Glow only reads. It never writes weight back to Health Connect.”，并有 Turn off / Sync now。
- AndroidManifest 确实没有 INTERNET、没有位置/存储写权限，allowBackup=false + data_extraction_rules 清空 cloud-backup 与 device-transfer，和 Privacy 页“系统备份已关”的说法一致，diff 可验证。
- `PhotoPicker` 不走系统相册读权限，导入/导出错误处理大部分有本地化文案（如 “This backup file is damaged or isn't a Glow backup.”），且导入是后台任务+全局 Snackbar，离开设置页也能完成。
- Record stats / Storage stats 单位清楚、合计相加正确（92.0 KB + 72.9 KB = 164.9 KB）。

## 一句话总评
“本地优先”在权限清单和清空确认上做得比大多数健康 App 认真，但导出只是“递给分享面板”、备份状态在未真正保存时就打勾、“清空”留下名字与系统权限、备份明文且无加密提示——这几处恰好是隐私敏感换机用户最会让它失分的信任缺口。
