# Glow 对抗复核指南（给复核 subagent）

背景：6 个角色 subagent 在正式签名的 release 包（`com.glow.app`，emulator-5554）上真实使用后，各自写了
`tool/e2e/findings/<role>.md`（role ∈ newbie / busy / a11y / privacy / fitness / designer）。
你的任务是**对抗性地复核**其中被分配的那部分发现：不要默认它们成立，逐条去伪存真、定级、去重、给出可落地的改进方案。

## 你可以用的材料
- 角色报告：`tool/e2e/findings/*.md`（JSON 形式的待复核清单在 `tool/e2e/review/input_<group>.json`，每条有 id / role / severity / title / body / evidence）。
- 角色截图：`.screenshots/e2e/<role>/`（Read 工具可直接看图；不要在报告里复制图片）。
- 产品源码：`lib/`（Flutter）；文案在 `lib/l10n/app_en.arb` 与 `app_zh.arb` 等 17 个 ARB；测试在 `test/`。
- 真机：已在跑的模拟器 `emulator-5554`（Android 16，release 包）。用 `tool/e2e/u` 操作（等价的 python 脚本是 `tool/e2e/glow_ui.py`）：
  `dump` / `tap "<label>"` / `tapxy x y` / `key back|enter|home|del` / `type "ascii"` / `swipe` / `scroll down|up [n]` / `shot <path>` / `wait "<label>" [sec]` / `reset`（清空 App 数据并重启 = 新用户）/ `launch` / `stop` / `fontscale <1.0|2.0>` / `crash` / `state`。
  截图请存到 `/tmp/glow_review_<group>/NN.png` 再用 Read 看图；**不要**往 `.screenshots/e2e/` 或 `tool/e2e/findings/` 写东西。

## 设备独占（必须遵守）
只有一台模拟器。开始操作设备的第一步：`tool/e2e/u lock review_<group>`；成功打印 `LOCK acquired`。
失败（`LOCK busy` 或超时）就重试，每次最多等 90 秒。
持有期间每条 `tool/e2e/u` 命令会自动续租；不要在持锁时长时间纯思考/写文件（>4 分钟），否则锁会被抢走。
**每条发现最多在设备上花 1–2 分钟验证**，不是每条都要上机——源码 + 已有截图能定论的就别再操作。
全部验证完立即 `tool/e2e/u unlock review_<group>`，然后再写报告文件。
测完若改过 `fontscale` 必须改回 1.0；不要卸载 App、不要 kill 模拟器、不要删 `/sdcard/Pictures`。
注意：你操作设备时其他复核者可能刚重置过 App——上机前先 `tool/e2e/u dump` 看当前状态。

## 对每条发现要给出的结论（JSON）
对输入清单里的**每一条**（按 id）输出一个对象：
- `id`: 原 id
- `verdict`: `"confirmed"`（属实，证据充分）/ `"confirmed_needs_rework"`（现象属实，但原建议方向不对/过于理想化/不切实际，需换方案）/ `"duplicate"`（与另一条发现重复或高度同源：填 `duplicate_of`）/ `"invalid"`（不成立/误读/环境噪声/非问题）
- `severity`: 你复核后认为的最终严重度 `P0|P1|P2|P3`（可维持或升降，须给理由）
- `root_cause`: 1–3 句：源码层面的根因或关键文件/函数（`path:line` 尽量准确；不确定就写 "未定位"）
- `reason`: 1–3 句：为什么确认/驳回/降级（引用你实际看到的证据：截图文件名、源码行、设备复现）
- `action`: 你建议的**具体**改法：改什么文件/组件/文案，改成什么样；若原建议太大或不现实，给出一个更小更能落地的版本。若 `invalid` 可留空。
- `effort`: `S`（<30 分钟、几行到几十行）/ `M`（半天内、单文件/单组件重构）/ `L`（跨模块、需数据层或大量新 UI）
- `risk`: 修改可能带来的风险/注意事项（一行；无则 "低"）
- `verified_by`: `"code"` / `"screenshot"` / `"device"` / `"multiple"`（你实际用了哪些证据）

## 另外请给出
- `duplicates`: 你发现的、输入清单内部的重复组（列出 id 组，说明保留哪条）——即使你没把某条判为 duplicate，也在 `notes` 里提一句同名问题。
- `notes`: 任何你认为主协调者必须知道的事（例如某条根因其实和另一条共用同一处代码、某条建议会破坏现有测试 `test/xxx`、某处代码有隐藏 bug 等）。

## 产出
把结果写到 `/Users/sigmaliu/github/glow/tool/e2e/review/<group>.json`：
```json
{ "group": "<group>", "items": [ { ... }, ... ], "duplicates": [...], "notes": "..." }
```
写完后在最终回复里给一个简短总结：确认/驳回/重复/需换方案各多少条，最重要的 5 个结论。
