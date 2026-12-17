#!/usr/bin/env python3
"""Glow 端到端操作小工具：通过 adb + uiautomator 按无障碍标签点按。

用法（默认设备取 GLOW_SERIAL 环境变量，否则 emulator-5554）：
  glow_ui.py devices
  glow_ui.py state                     # 当前前台 Activity + 包名
  glow_ui.py dump [--json] [--match X] # 语义树（每行: [i] desc @ x,y w x h）
  glow_ui.py tap <文本>                # 按 content-desc / text 包含关系点中心
  glow_ui.py tap <文本> --exact --index 0
  glow_ui.py tapxy <x> <y>
  glow_ui.py longpress <文本>
  glow_ui.py swipe <x1> <y1> <x2> <y2> [ms]
  glow_ui.py scroll <down|up> [times]  # 屏幕中部滑动
  glow_ui.py type <文本>
  glow_ui.py key <back|enter|home|del>
  glow_ui.py shot <路径>
  glow_ui.py wait <文本> [秒]
  glow_ui.py reset                     # pm clear + 重新启动
  glow_ui.py launch / stop
"""
import argparse
import html
import json
import os
import re
import subprocess
import sys
import time

SDK = os.path.expanduser('~/Library/Android/sdk')
ADB = os.path.join(SDK, 'platform-tools', 'adb')
PKG = 'com.glow.app'
ACTIVITY = 'com.glow.app/.MainActivity'
LOCK = '/tmp/glow_e2e_device.lock'


def serial():
    return os.environ.get('GLOW_SERIAL', 'emulator-5554')


def adb(*args, timeout=60, binary=False):
    cmd = [ADB, '-s', serial()] + list(args)
    r = subprocess.run(cmd, capture_output=True, timeout=timeout)
    if binary:
        return r.stdout
    return r.stdout.decode('utf-8', 'replace'), r.stderr.decode('utf-8', 'replace'), r.returncode


def shell(*args, timeout=60):
    return adb('shell', *args, timeout=timeout)


def get_tree():
    """返回语义树节点列表：每项 dict(desc, text, cls, bounds, clickable, index)。"""
    for _ in range(4):
        out, err, rc = shell('uiautomator', 'dump', '/sdcard/glow_ui.xml', timeout=30)
        if rc == 0 and 'dumped' in out.lower():
            break
        time.sleep(0.4)
    xml, _, _ = shell('cat', '/sdcard/glow_ui.xml', timeout=30)
    nodes = []
    for m in re.finditer(r'<node\b[^>]*>', xml):
        tag = m.group(0)

        def attr(name):
            mm = re.search(r'\b%s="([^"]*)"' % name, tag)
            return html.unescape(mm.group(1)) if mm else ''

        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
        if not b:
            continue
        x1, y1, x2, y2 = map(int, b.groups())
        nodes.append({
            'desc': attr('content-desc'),
            'text': attr('text'),
            'cls': attr('class'),
            'clickable': attr('clickable') == 'true',
            'x1': x1, 'y1': y1, 'x2': x2, 'y2': y2,
            'cx': (x1 + x2) // 2, 'cy': (y1 + y2) // 2,
            'w': x2 - x1, 'h': y2 - y1,
        })
    return nodes


def visible_nodes(nodes):
    res = []
    for n in nodes:
        if not (n['desc'] or n['text']):
            continue
        if n['w'] <= 0 or n['h'] <= 0:
            continue
        # 屏幕外的不返回（Flutter 语义树会包含滚动区域外节点？通常不会）
        if n['y2'] < 0 or n['y1'] > 2400:
            continue
        res.append(n)
    return res


def label(n):
    s = n['desc'] or n['text']
    s = s.replace('\n', ' | ').replace('⁦', '').replace('⁩', '')
    s = re.sub(r'\s+', ' ', s).strip()
    return s


def find(nodes, pattern, exact=False, index=0, clickable_only=False):
    pat = pattern.strip().lower()
    hits = []
    for n in visible_nodes(nodes):
        if clickable_only and not n['clickable']:
            continue
        for raw in (n['desc'], n['text']):
            if not raw:
                continue
            clean = re.sub(r'\s+', ' ', raw.replace('\n', ' ').replace('⁦', '').replace('⁩', '')).strip().lower()
            ok = (clean == pat) if exact else (pat in clean)
            if ok:
                hits.append(n)
                break
    if not hits:
        return None
    if index < len(hits):
        return hits[index]
    return None


def shot(path):
    data = adb('exec-out', 'screencap', '-p', binary=True, timeout=30)
    d = os.path.dirname(os.path.abspath(path))
    os.makedirs(d, exist_ok=True)
    with open(path, 'wb') as f:
        f.write(data)
    print('shot ->', path, len(data), 'bytes')


def cmd_dump(args):
    nodes = get_tree()
    vis = visible_nodes(nodes)
    if args.match:
        vis = [n for n in vis if args.match.lower() in (n['desc'] or n['text']).lower()]
    if args.json:
        print(json.dumps([{
            'desc': n['desc'], 'text': n['text'], 'cls': n['cls'].split('.')[-1],
            'clickable': n['clickable'], 'bounds': [n['x1'], n['y1'], n['x2'], n['y2']],
            'center': [n['cx'], n['cy']],
        } for n in vis], ensure_ascii=False, indent=1))
    else:
        for i, n in enumerate(vis):
            print('[%02d] %s%s @ (%d,%d) %dx%d' % (
                i, '' if n['clickable'] else '~', label(n)[:120], n['cx'], n['cy'], n['w'], n['h']))


def cmd_tap(args):
    nodes = get_tree()
    n = find(nodes, args.pattern, exact=args.exact, index=args.index)
    if not n:
        print('NOT FOUND:', args.pattern, file=sys.stderr)
        cmd_dump(argparse.Namespace(match=None, json=False))
        sys.exit(2)
    shell('input', 'tap', str(n['cx']), str(n['cy']))
    print('tap', label(n)[:60], '@', n['cx'], n['cy'])
    time.sleep(args.delay)


def cmd_tapxy(args):
    shell('input', 'tap', str(args.x), str(args.y))
    print('tapxy', args.x, args.y)
    time.sleep(args.delay)


def cmd_longpress(args):
    nodes = get_tree()
    n = find(nodes, args.pattern, exact=args.exact, index=args.index)
    if not n:
        print('NOT FOUND:', args.pattern, file=sys.stderr)
        sys.exit(2)
    shell('input', 'swipe', str(n['cx']), str(n['cy']), str(n['cx']), str(n['cy']), str(args.ms))
    print('longpress', label(n)[:60])


def cmd_swipe(args):
    shell('input', 'swipe', str(args.x1), str(args.y1), str(args.x2), str(args.y2), str(args.ms))
    print('swipe')
    time.sleep(args.delay)


def cmd_scroll(args):
    for _ in range(args.times):
        if args.direction == 'down':
            shell('input', 'swipe', '540', '1750', '540', '750', '350')
        else:
            shell('input', 'swipe', '540', '750', '540', '1750', '350')
        time.sleep(0.5)
    print('scroll', args.direction, args.times)


def cmd_type(args):
    # adb input text 不支持空格与中文；空格用 %s，中文需由调用方改用剪贴板
    text = args.text.replace(' ', '%s')
    shell('input', 'text', text)
    print('type', args.text)


def cmd_key(args):
    keymap = {'back': '4', 'home': '3', 'enter': '66', 'del': '67', 'tab': '61'}
    shell('input', 'keyevent', keymap[args.name])
    print('key', args.name)
    time.sleep(0.3)


def cmd_shot(args):
    shot(args.path)


def cmd_wait(args):
    deadline = time.time() + args.seconds
    while time.time() < deadline:
        nodes = get_tree()
        if find(nodes, args.pattern):
            print('FOUND:', args.pattern)
            return
        time.sleep(0.5)
    print('TIMEOUT waiting for:', args.pattern, file=sys.stderr)
    sys.exit(1)


def cmd_state(args):
    out, _, _ = shell('dumpsys', 'activity', 'activities')
    for line in out.splitlines():
        if 'topResumedActivity' in line or 'mResumedActivity' in line:
            print(line.strip())
            break
    out, _, _ = shell('dumpsys', 'window')
    for line in out.splitlines():
        if 'mCurrentFocus' in line:
            print(line.strip())
            break


def cmd_launch(args):
    shell('am', 'start', '-n', ACTIVITY)
    print('launched')


def cmd_stop(args):
    shell('am', 'force-stop', PKG)
    print('stopped')


def cmd_reset(args):
    shell('pm', 'clear', PKG)
    shell('am', 'start', '-n', ACTIVITY)
    print('reset + launched')


def _read_lock():
    try:
        with open(LOCK) as f:
            role, ts = f.read().strip().split('|', 1)
            return role, float(ts)
    except Exception:
        return None, 0.0


def _write_lock(role):
    with open(LOCK, 'w') as f:
        f.write('%s|%.0f' % (role, time.time()))


def _heartbeat(args):
    """持有者的任意操作类命令都刷新租约时间；lock/unlock 不算，避免排队者把失联的持有者"续命"。"""
    if args.cmd in ('lock', 'unlock', 'devices'):
        return
    role, ts = _read_lock()
    if role and time.time() - ts < 600:
        _write_lock(role)


def cmd_lock(args):
    owner = args.role
    deadline = time.time() + args.wait
    while True:
        role, ts = _read_lock()
        if role == owner:
            _write_lock(owner)
            print('LOCK already held by', owner)
            return
        if role and time.time() - ts < args.stale:
            if time.time() >= deadline:
                print('LOCK busy: held by %s (idle %.0fs). Retry later.' % (role, time.time() - ts))
                sys.exit(1)
            time.sleep(3)
            continue
        if role:
            print('stealing stale lock from', role)
        _write_lock(owner)
        print('LOCK acquired by', owner)
        return


def cmd_unlock(args):
    role, _ = _read_lock()
    if role == args.role:
        try:
            os.remove(LOCK)
        except FileNotFoundError:
            pass
        print('LOCK released by', args.role)
    else:
        print('LOCK not held by', args.role, '(held by %s)' % role)


def cmd_fontscale(args):
    shell('settings', 'put', 'system', 'font_scale', str(args.scale))
    # 让系统重新派发配置变更，App 需重启才完全生效
    shell('am', 'force-stop', PKG)
    shell('am', 'start', '-n', ACTIVITY)
    print('font_scale =', args.scale, '(app restarted)')


def cmd_crash(args):
    out, _, _ = shell('logcat', '-d', '-t', '400')
    lines = [l for l in out.splitlines() if re.search(r'FATAL EXCEPTION|AndroidRuntime: (Process|java\.)|E/flutter|flutter.*(Exception|Error)', l)]
    print('\n'.join(lines[-40:]) if lines else 'no crash/exception lines in recent logcat')


def cmd_devices(args):
    out, _, _ = adb('devices')
    print(out)


def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest='cmd', required=True)

    d = sub.add_parser('dump'); d.add_argument('--json', action='store_true'); d.add_argument('--match'); d.set_defaults(fn=cmd_dump)
    t = sub.add_parser('tap'); t.add_argument('pattern'); t.add_argument('--exact', action='store_true'); t.add_argument('--index', type=int, default=0); t.add_argument('--delay', type=float, default=1.0); t.set_defaults(fn=cmd_tap)
    xy = sub.add_parser('tapxy'); xy.add_argument('x', type=int); xy.add_argument('y', type=int); xy.add_argument('--delay', type=float, default=1.0); xy.set_defaults(fn=cmd_tapxy)
    lp = sub.add_parser('longpress'); lp.add_argument('pattern'); lp.add_argument('--exact', action='store_true'); lp.add_argument('--index', type=int, default=0); lp.add_argument('--ms', type=int, default=800); lp.set_defaults(fn=cmd_longpress)
    sw = sub.add_parser('swipe'); sw.add_argument('x1', type=int); sw.add_argument('y1', type=int); sw.add_argument('x2', type=int); sw.add_argument('y2', type=int); sw.add_argument('ms', nargs='?', type=int, default=300); sw.add_argument('--delay', type=float, default=0.6); sw.set_defaults(fn=cmd_swipe)
    sc = sub.add_parser('scroll'); sc.add_argument('direction', choices=['down', 'up']); sc.add_argument('times', nargs='?', type=int, default=1); sc.set_defaults(fn=cmd_scroll)
    ty = sub.add_parser('type'); ty.add_argument('text'); ty.set_defaults(fn=cmd_type)
    k = sub.add_parser('key'); k.add_argument('name'); k.set_defaults(fn=cmd_key)
    s = sub.add_parser('shot'); s.add_argument('path'); s.set_defaults(fn=cmd_shot)
    w = sub.add_parser('wait'); w.add_argument('pattern'); w.add_argument('seconds', nargs='?', type=float, default=10); w.set_defaults(fn=cmd_wait)
    st = sub.add_parser('state'); st.set_defaults(fn=cmd_state)
    sub.add_parser('launch').set_defaults(fn=cmd_launch)
    sub.add_parser('stop').set_defaults(fn=cmd_stop)
    sub.add_parser('reset').set_defaults(fn=cmd_reset)
    sub.add_parser('devices').set_defaults(fn=cmd_devices)
    lk = sub.add_parser('lock'); lk.add_argument('role'); lk.add_argument('--wait', type=float, default=90); lk.add_argument('--stale', type=float, default=600); lk.set_defaults(fn=cmd_lock)
    ul = sub.add_parser('unlock'); ul.add_argument('role'); ul.set_defaults(fn=cmd_unlock)
    fs = sub.add_parser('fontscale'); fs.add_argument('scale', type=float); fs.set_defaults(fn=cmd_fontscale)
    sub.add_parser('crash').set_defaults(fn=cmd_crash)

    args = p.parse_args()
    _heartbeat(args)
    args.fn(args)


if __name__ == '__main__':
    main()
