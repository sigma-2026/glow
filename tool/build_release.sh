#!/bin/bash
# Glow 发布构建脚本
#
# 为什么必须按架构分包：
# Flutter 为每个 ABI 各编一份 libflutter.so + libapp.so。
# 通用包（不传 --split-per-abi）会把三种架构全打进去，约 60MB，
# 而用户设备只用到其中一份 —— 约 2/3 的体积是纯浪费。
#
# 分包后：
#   arm64-v8a    ≈ 22MB   绝大多数现代安卓机
#   armeabi-v7a  ≈ 20MB   老机器（32 位）
#   x86_64       ≈ 23MB   模拟器 / 少数 x86 平板
#
# 分发时按设备架构给对应的包。若上架应用商店，改用 AAB：
#   flutter build appbundle --release
# 商店会自动按设备下发，无需手动挑包。

set -euo pipefail

# 优先用显式传入的 $FLUTTER，其次 PATH 里的 flutter，最后回退到本地 SDK 路径。
if [ -z "${FLUTTER:-}" ]; then
  if command -v flutter >/dev/null 2>&1; then
    FLUTTER="$(command -v flutter)"
  elif [ -x "$HOME/development/flutter-sdk-3.50.0/flutter/bin/flutter" ]; then
    FLUTTER="$HOME/development/flutter-sdk-3.50.0/flutter/bin/flutter"
  else
    echo "✗ 找不到 flutter，请把它加入 PATH 或通过 FLUTTER=/path/to/flutter 指定" >&2
    exit 1
  fi
fi
OUT="build/app/outputs/flutter-apk"
cd "$(dirname "$0")/.."

# 正式签名预检查。release 包必须用 upload-keystore.jks 签名：
# Android 以签名证书识别「同一个应用」，带 debug 签名的包装到用户手机上后，
# 之后的正式包无法覆盖安装，只能卸载重装（会清掉本机数据）。
if [ ! -f android/key.properties ]; then
  echo "✗ 缺少 android/key.properties，release 包没有正式签名可用。" >&2
  echo "  配置方法见 BUILD.md「正式签名」。本地调试请用：flutter run 或 flutter build apk --debug" >&2
  exit 1
fi
STORE_FILE="$(sed -n 's/^storeFile=//p' android/key.properties | tr -d '\r')"
if [ -z "$STORE_FILE" ] || [ ! -f "android/$STORE_FILE" ]; then
  echo "✗ android/key.properties 指向的密钥库文件不存在：android/$STORE_FILE" >&2
  echo "  密钥库不随仓库分发，换机器时要从你的安全备份里恢复。" >&2
  exit 1
fi

echo "▶ 生成多语言代码"
# app_localizations*.dart 是生成物、不入库；构建必须显式先生成。
# （flutter build 本身会生成，但显式调用能先跑 ARB 一致性校验，
#   缺翻译/占位符不一致时在这里就失败，而不是打出一个中英混排的包。）
FLUTTER="$FLUTTER" "$(dirname "$0")/i18n/gen.sh"

echo "▶ 清理旧产物"
rm -f "$OUT"/*.apk

echo "▶ 构建分包 release APK"
"$FLUTTER" build apk --release --split-per-abi

echo
echo "▶ 签名检查"
# 确认产物确实是正式证书签的，而不是 debug 证书。
APKSIGNER="$(ls "$ANDROID_HOME"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)"
if [ -z "$APKSIGNER" ]; then
  echo "✗ 找不到 apksigner（需要 Android SDK build-tools），无法确认签名" >&2
  exit 1
fi
# 指纹按十六进制比对，统一转小写（apksigner 输出小写，key.properties 里可能是大写）。
EXPECTED="$(sed -n 's/^SIGNING_SHA256=//p' android/key.properties | tr -d '\r' | tr -d ' :' | tr 'A-F' 'a-f')"
if [ -z "$EXPECTED" ]; then
  echo "  （key.properties 里没有 SIGNING_SHA256，跳过证书比对）"
else
  checked=0
  for f in "$OUT"/*.apk; do
    # build-tools 36 及更早输出 `Signer #1 certificate SHA-256 digest: ...`，
    # 37 起改为 `V2 Signer: certificate SHA-256 digest: ...`；两种行都认。
    ACTUAL="$("$APKSIGNER" verify --print-certs "$f" | grep -E 'SHA-256 digest:' | head -1 | sed -E 's/^.*SHA-256 digest: //' | tr -d ' :' | tr 'A-F' 'a-f')"
    if [ -z "$ACTUAL" ]; then
      echo "✗ 读不到 $(basename "$f") 的签名证书" >&2
      exit 1
    fi
    if [ "$ACTUAL" != "$EXPECTED" ]; then
      echo "✗ $(basename "$f") 的签名证书不是预期的正式证书" >&2
      echo "    实际: $ACTUAL" >&2
      echo "    预期: $EXPECTED" >&2
      exit 1
    fi
    echo "   ✓ $(basename "$f")"
    checked=$((checked + 1))
  done
  if [ "$checked" -eq 0 ]; then
    echo "✗ 没有找到任何 APK 产物，签名检查没有执行" >&2
    exit 1
  fi
fi

echo
echo "▶ 产物："
ls -lh "$OUT"/*.apk | awk '{print "   " $5 "\t" $9}'

# 包体守卫：任何单包超过 30MB 就提示，避免悄悄回归成通用包
for f in "$OUT"/*.apk; do
  size_mb=$(( $(stat -f%z "$f") / 1024 / 1024 ))
  if [ "$size_mb" -gt 30 ]; then
    echo
    echo "⚠️  $(basename "$f") 达到 ${size_mb}MB，远超预期（21-24MB）。"
    echo "    很可能不小心打成了通用包，或引入了新的原生依赖。"
    exit 1
  fi
done

echo
echo "✓ 完成"
