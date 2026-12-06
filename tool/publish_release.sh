#!/bin/bash
# 把已经签好名的发布包上传到 GitHub Release。
#
# 为什么签名留在本机：正式证书与口令只在你的电脑上（见 BUILD.md「正式签名」），
# 绝不上传 GitHub Secrets 或 Actions。CI 只负责跑测试、验证可编译。
#
# 用法：
#   ./tool/build_release.sh                     # 先构建（使用正式证书签名）
#   ./tool/publish_release.sh v1.0.0            # 再上传到同名 tag 的 Release
#   ./tool/publish_release.sh v1.0.0 --draft    # 上传为草稿
#
# 需要：gh（GitHub CLI）已登录，且 origin 指向 GitHub 仓库。
set -euo pipefail

TAG="${1:?用法: ./tool/publish_release.sh <tag> [--draft]}"
DRAFT="${2:-}"
OUT="build/app/outputs/flutter-apk"
cd "$(dirname "$0")/.."

shopt -s nullglob
# 只取分包 release 产物（app-<abi>-release.apk）；排除 debug/profile 与通用包。
APKS=()
for f in "$OUT"/*-release.apk; do
  case "$(basename "$f")" in
    app-arm64-v8a-release.apk|app-armeabi-v7a-release.apk|app-x86_64-release.apk)
      APKS+=("$f") ;;
  esac
done
if [ ${#APKS[@]} -eq 0 ]; then
  echo "✗ 没有找到 APK。先运行 ./tool/build_release.sh" >&2
  exit 1
fi

# 上传前逐个核对签名证书：不是正式证书签的包一律不发。
# 读取同一份 key.properties 里的 SIGNING_SHA256，与 build_release.sh 口径一致。
APKSIGNER="$(ls "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)"
EXPECTED="$(sed -n 's/^SIGNING_SHA256=//p' android/key.properties 2>/dev/null | tr -d '\r' | tr -d ' :' | tr 'A-F' 'a-f')"
if [ -z "$APKSIGNER" ] || [ -z "$EXPECTED" ]; then
  echo "✗ 无法核对签名（缺 apksigner 或 key.properties 里的 SIGNING_SHA256）" >&2
  exit 1
fi
echo "▶ 核对签名"
for apk in "${APKS[@]}"; do
  ACTUAL="$("$APKSIGNER" verify --print-certs "$apk" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p' | tr -d ' :' | tr 'A-F' 'a-f')"
  if [ "$ACTUAL" != "$EXPECTED" ]; then
    echo "✗ $(basename "$apk") 不是正式证书签名，拒绝上传" >&2
    exit 1
  fi
  echo "   ✓ $(basename "$apk")"
done

echo "▶ 创建 / 更新 Release $TAG"
ARGS=()
for apk in "${APKS[@]}"; do ARGS+=("$apk"); done
if [ "$DRAFT" = "--draft" ]; then ARGS+=(--draft); fi
gh release create "$TAG" "${ARGS[@]}" --title "Glow $TAG" --generate-notes

echo "✓ 已发布：$(gh release view "$TAG" --json url -q .url)"
