#!/bin/bash
# 单语言关键页人工核验：首页 → 图表 → 总览 → 分享 → 设置 → 记录面板，
# 每页截图 + 检查 logcat 溢出。用于 sweep.py 卡住时兜底。
# 用法：./tool/i18n/check_lang.sh <lang> [rtl]
set -uo pipefail

ADB=/usr/local/share/android-commandlinetools/platform-tools/adb
DEV=emulator-5554
PKG=com.glow.app
DB=/data/data/$PKG/databases/glow_health.db
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$ROOT/.screenshots/i18n"
LANG_CODE="${1:?usage: check_lang.sh <lang> [rtl]}"
RTL="${2:-ltr}"
mkdir -p "$OUT"

sh_() { timeout 40 $ADB -s $DEV shell "$@"; }
shot() { $ADB -s $DEV exec-out screencap -p > "$OUT/$LANG_CODE-$1.png"; }

sh_ am force-stop $PKG
for _ in $(seq 1 20); do sh_ pidof $PKG >/dev/null 2>&1 || break; sleep 0.5; done
sh_ "sqlite3 $DB \"UPDATE user_preferences SET value='$LANG_CODE' WHERE key='app_locale';\"" >/dev/null 2>&1
sh_ "sqlite3 $DB \"INSERT OR REPLACE INTO user_preferences(key,value,updated_at) VALUES('app_locale','$LANG_CODE',datetime('now'));\"" >/dev/null 2>&1
$ADB -s $DEV logcat -c
sh_ am start -n $PKG/.MainActivity >/dev/null 2>&1
sleep 8

# 工具栏按钮坐标（LTR / RTL 镜像）
if [ "$RTL" = rtl ]; then XS=(441 315 189 63); else XS=(639 765 891 1017); fi

echo "== $LANG_CODE: home"; shot home
sh_ input tap "${XS[0]}" 202; sleep 3; echo "== charts"; shot charts
sh_ input keyevent 4; sleep 1.5
sh_ input tap "${XS[1]}" 202; sleep 3; echo "== overview"; shot overview
sh_ input keyevent 4; sleep 1.5
sh_ input tap "${XS[2]}" 202; sleep 4; echo "== share"; shot share
sh_ input keyevent 4; sleep 1.5
sh_ input tap "${XS[3]}" 202; sleep 3; echo "== settings"
sh_ input swipe 540 1800 540 700 300; sleep 0.8
sh_ input swipe 540 1800 540 700 300; sleep 0.8
shot settings
sh_ input keyevent 4; sleep 1.5
echo "== record sheet"
sh_ input tap 540 2166; sleep 3; shot record

echo "== overflow / errors =="
$ADB -s $DEV logcat -d 2>/dev/null \
  | grep -E "overflowed by|RenderFlex|EXCEPTION CAUGHT|Failed assertion|Unable to load asset" \
  | sed 's/^.*flutter : //' | sort -u | head -20
echo "== done $LANG_CODE =="
