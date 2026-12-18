#!/bin/bash
# 生成多语言代码（gen-l10n）。
#
# ARB 是唯一事实来源，app_localizations*.dart 是生成物、已加入 .gitignore。
# 所以「构建 / 测试 / analyze」之前都必须先生成一次。
#
# 谁在调用：
#   - tool/build_release.sh 在构建前调用
#   - .github/workflows 或其他 CI 在 test/analyze 前调用
#   - 开发者本地改了 ARB 之后手动调用
#
# 注意：`flutter pub get` 在检测到 l10n.yaml 时也会触发一次生成，
# 但 `flutter test` / `flutter analyze` 不会。别依赖它。

set -euo pipefail

# 优先用显式传入的 $FLUTTER，其次 PATH 里的 flutter（CI / 常规本地环境），
# 最后才回退到旧版写死的本地 SDK 路径。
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
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT"

# 先校验所有 ARB 与英文模板一致：缺 key / 占位符不一致时
# gen-l10n 会静默回退英文，界面上就是中英混排，很难在生产中发现。
if command -v python3 >/dev/null 2>&1; then
  python3 -I tool/i18n/check_arb.py
else
  echo "⚠️  未找到 python3，跳过 ARB 一致性校验（仅生成）"
fi

echo "▶ 生成多语言代码"
"$FLUTTER" gen-l10n

# 生成失败时 gen-l10n 的退出码可能被上层吞掉，这里再确认产物存在。
missing=0
for f in lib/l10n/app_localizations.dart; do
  [ -f "$f" ] || { echo "✗ 缺少生成物：$f"; missing=1; }
done
if [ "$missing" -ne 0 ]; then
  echo "多语言代码生成失败。检查 l10n.yaml 与 lib/l10n/app_*.arb。"
  exit 1
fi

echo "✓ 多语言代码已生成"
