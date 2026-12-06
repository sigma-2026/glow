#!/bin/bash
# 多语言验收辅助脚本。
#
# 用法：
#   ./tool/i18n/locale.sh set <lang>   切到该语言并重启 App（如 en / zh / zh_Hant / ar / de）
#   ./tool/i18n/locale.sh system    恢复「跟随系统」（删除 app_locale）
#   ./tool/i18n/locale.sh shot <名>   截图到 .screenshots/i18n/<名>.png
#   ./tool/i18n/locale.sh tap <x> <y>
#   ./tool/i18n/locale.sh swipe <x1> <y1> <x2> <y2>
#   ./tool/i18n/locale.sh back
#   ./tool/i18n/locale.sh ui          打印当前可点/有文字的语义节点
#   ./tool/i18n/locale.sh overflow    打印本轮 logcat 里的溢出/异常
#   ./tool/i18n/locale.sh clear-logcat
#
# 直接写数据库里的 app_locale 键，绕过设置页点击：
# 设备是 userdebug，且已 adb root。

set -uo pipefail

ADB=/usr/local/share/android-commandlinetools/platform-tools/adb
DEVICE=emulator-5554
PKG=com.glow.app
DB=/data/data/$PKG/databases/glow_health.db
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DIR="$ROOT/.screenshots/i18n"
mkdir -p "$DIR"

app_stop() { $ADB -s $DEVICE shell am force-stop $PKG; }
app_start() { $ADB -s $DEVICE shell am start -n $PKG/.MainActivity >/dev/null 2>&1; }

case "${1:-}" in
  set)
    lang="${2:?need lang}"
    $ADB -s $DEVICE root >/dev/null 2>&1
    app_stop
    # 语言代码写库前先确认格式：zh_Hant 这类脚本写法与 PreferencesService 一致
    $ADB -s $DEVICE shell "sqlite3 $DB \"INSERT OR REPLACE INTO user_preferences(key,value,updated_at) VALUES('app_locale','$lang',datetime('now'));\""
    app_start
    sleep 4
    ;;
  system)
    app_stop
    $ADB -s $DEVICE shell "sqlite3 $DB \"DELETE FROM user_preferences WHERE key='app_locale';\""
    app_start
    sleep 4
    ;;
  shot)
    $ADB -s $DEVICE exec-out screencap -p > "$DIR/${2:?need name}.png"
    echo "$DIR/${2}.png"
    ;;
  tap)   $ADB -s $DEVICE shell input tap "$2" "$3" ;;
  swipe) $ADB -s $DEVICE shell input swipe "$2" "$3" "$4" "$5" 300 ;;
  back)  $ADB -s $DEVICE shell input keyevent 4 ;;
  ui)
    $ADB -s $DEVICE shell uiautomator dump /sdcard/t.xml >/dev/null 2>&1
    $ADB -s $DEVICE pull /sdcard/t.xml /tmp/t.xml >/dev/null 2>&1
    python3 -I -c "
import xml.etree.ElementTree as ET, re
t=ET.parse('/tmp/t.xml').getroot()
for n in t.iter('node'):
    cd=(n.get('content-desc') or '').strip()
    tx=(n.get('text') or '').strip()
    label = cd if cd else tx
    if not label: continue
    b=n.get('bounds')
    x1,y1,x2,y2=[int(v) for v in re.findall(r'\d+',b)]
    click='●' if n.get('clickable')=='true' else ' '
    print(f'{click} ({(x1+x2)//2},{(y1+y2)//2})  {label[:60]}')
"
    ;;
  overflow)
    $ADB -s $DEVICE logcat -d 2>/dev/null \
      | grep -E "RenderFlex overflowed|A RenderFlex overflowed|EXCEPTION CAUGHT|Failed assertion|Unable to load asset|No MaterialLocalizations|RangeError|Null check operator" \
      | sed 's/^.*Flutter : //' | tail -40
    ;;
  clear-logcat) $ADB -s $DEVICE logcat -c ;;
  *) echo "unknown cmd; see header of this script" ;;
esac
