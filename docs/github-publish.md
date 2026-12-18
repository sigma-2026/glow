# 发布到 GitHub

本文记录 Glow 在 GitHub 上公开与发版的步骤。当前 `origin` 已指向 GitHub 仓库（`sigma-2026/glow`）。

## 0. 公开前检查

```bash
# 密钥库与口令从未进过仓库（应输出为空）
git log --all --name-only --format= | grep -Ei '\.jks|key\.properties|keystore|local\.properties' | sort -u

# 检查提交作者邮箱（公开前可决定是否改为 GitHub noreply）
git log --all --format='%ae' | sort -u

# 工作区状态
git status --short
```

- `LICENSE` 为 MIT 协议。
- 公开前可按需审阅 `docs/audit-2026-11-29/`、`docs/e2e-review-2026-12-17.md`、`TEST_REPORT.md`、`release_test_report.md` 是否保留在公开仓库中。

## 1. GitHub 仓库设置建议

- **About**：`A calm, offline-first personal health journal built with Flutter (no account, no INTERNET permission)`
- **Topics**：`flutter` `health` `journal` `local-first` `privacy` `android-widget`
- **默认分支**：`master`
- **功能开关**：开启 Issues 与 Releases；Wiki 可关
- **安全**：在 `Security` → `Advisories` 开启 Private vulnerability reporting（对应 `SECURITY.md`）

## 2. 发版方式（二选一）

### 方式 A：GitHub Actions 自动签名并发布 APK（推荐）

在仓库 **Settings → Secrets and variables → Actions** 配置以下 4 个 Secret：

- `ANDROID_KEYSTORE_BASE64`：`base64 -i android/upload-keystore.jks | tr -d '\n'`
- `ANDROID_KEYSTORE_PASSWORD`：keystore 密码
- `ANDROID_KEY_ALIAS`：key alias
- `ANDROID_KEY_PASSWORD`：key 密码

配置完成后，推送版本标签即可自动构建 **分 ABI + universal APK**、生成 `SHA256SUMS.txt` 并发布 Release：

```bash
git tag -a v1.0.1 -m "Glow 1.0.1"
git push origin v1.0.1
```

对应工作流：[`.github/workflows/release.yml`](../.github/workflows/release.yml)。

### 方式 B：本机离线签名发版

如果你希望私钥永不进入 CI：

```bash
./tool/build_release.sh            # 用本机正式证书签名并核对指纹
./tool/publish_release.sh v1.0.1   # 上传至 GitHub Release（需先 gh auth login）
```

## 3. CI 检查

每次 push / PR 会自动运行 [`.github/workflows/ci.yml`](../.github/workflows/ci.yml)：

- 对齐 Flutter `3.50.3`
- 自动跑 `./tool/i18n/gen.sh`
- `flutter analyze --no-fatal-infos`（0 error / 0 warning 门禁）
- `flutter test`（114 项单元与契约测试）
- 无签名 release 编译验证（`GLOW_CI_SKIP_SIGNING: '1'`）
