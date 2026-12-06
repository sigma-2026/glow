#!/bin/bash
# 测试辅助脚本：截图 + 读语义树
# 用法：./tool/t.sh shot <名字>      截图
#       ./tool/t.sh ui               打印当前界面所有可点/有文字的元素
#       ./tool/t.sh tap <x> <y>      点击
#       ./tool/t.sh back             返回
#       ./tool/t.sh swipe <x1> <y1> <x2> <y2>

ADB=/usr/local/share/android-commandlinetools/platform-tools/adb
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="$ROOT/.screenshots/test"
mkdir -p "$DIR"

case "$1" in
  shot)
    $ADB -s emulator-5554 exec-out screencap -p > "$DIR/$2.png"
    echo "$DIR/$2.png"
    ;;
  ui)
    $ADB -s emulator-5554 shell uiautomator dump /sdcard/t.xml >/dev/null 2>&1
    $ADB -s emulator-5554 pull /sdcard/t.xml /tmp/t.xml >/dev/null 2>&1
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
    print(f'{click} ({(x1+x2)//2},{(y1+y2)//2})  {label[:52]}')
"
    ;;
  tap)
    $ADB -s emulator-5554 shell input tap "$2" "$3"
    ;;
  back)
    $ADB -s emulator-5554 shell input keyevent 4
    ;;
  swipe)
    $ADB -s emulator-5554 shell input swipe "$2" "$3" "$4" "$5" 300
    ;;
  *)
    echo "unknown cmd"
    ;;
esac
