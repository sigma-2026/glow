# 发布到 GitHub

本文是仓库推送到 GitHub 的操作步骤。**当前 `origin` 仍指向公司 GitLab
（`git.woa.com:sigmaliu/glow.git`），仓库里没有任何 GitHub 远程。**

## 0. 公开前的检查

```bash
# 密钥库与口令从未进过仓库（应输出为空）
git log --all --name-only --format= | grep -Ei '\.jks|key\.properties|keystore' | sort -u

# 提交作者邮箱已全部改为 GitHub noreply（应只有 @users.noreply.github.com）
git log --all --format='%ae' | sort -u

# 工作区干净
git status --short
```

- 历史里早期提交过 `android/local.properties`，只含本机 SDK 路径（用户名），
  不含密钥；如介意可在推送前用 `git filter-repo` 移除。
- `LICENSE` 是 BSL 1.1，变更日期已写为 2030-12-01；如要换协议，先改这个文件。

## 1. 在 GitHub 上建空仓库

网页端 **New repository**：

- 名字：`glow`
- 可见性：**Public 或 Private**（LICENSE 已按公开准备）
- **不要**勾选 “Add a README / .gitignore / license”（本地已有，避免首次推送冲突）

## 2. 推送（保留公司远程）

推荐新增一个叫 `github` 的远程，公司 GitLab 继续叫 `origin`，两边互不影响：

```bash
git remote add github git@github.com:<你的用户名>/glow.git
git push -u github master
```

没配置过 GitHub SSH 的话，先在 GitHub → Settings → SSH and GPG keys 里
添加本机公钥（`~/.ssh/id_ed25519.pub`；没有就 `ssh-keygen -t ed25519`）。

验证：

```bash
git remote -v               # origin=公司, github=github.com
git log --oneline -1 github/master
```

以后推送：`git push github master`。

> 也可以反过来：把 `github` 设为 `origin`、公司仓库改名 `upstream`。
> 两种都行，关键是别把公司地址当默认推送目标。

## 3. 仓库设置建议

- **About**：`个人健康记录 App · Flutter · 数据只存本机`
- **Topics**：`flutter` `health` `journal` `local-first` `privacy`
- 默认分支：`master`（与本地一致）
- 公开时建议开启 Issues；Wiki 可关

## 4. 打第一个版本标签

```bash
git tag -a v1.0.0 -m "Glow 1.0.0"
git push github v1.0.0
```

## 5. 发版（签名只在你本机）

```bash
./tool/build_release.sh            # 用正式证书签名 + 核对指纹
./tool/publish_release.sh v1.0.0   # 再次核对证书后上传 GitHub Release
```

`publish_release.sh` 依赖 `gh`（GitHub CLI）已登录：`gh auth login`。

**换机器构建的前提**：把 `android/upload-keystore.jks` 与
`android/key.properties` 从你的安全备份恢复到新机器（两者都不入库）。
不恢复的话 release 构建会直接失败，这是刻意设计。

## 6. CI

推送后 GitHub 会自动跑 `.github/workflows/ci.yml`（analyze + test +
无签名 release 编译）。首次可在 Actions 页面手动触发一次确认绿灯。

CI 不需要任何密钥；它产出的 APK 不能分发。
