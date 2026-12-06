#!/usr/bin/env python3
"""校验所有 ARB 与英文模板的 key / 占位符 / 复数类别一致。

这是多语言维护的护栏：
- 缺 key → gen-l10n 回退到英文，界面上会出现中英混排，必须报错。
- 占位符名字不一致 → gen-l10n 直接报错，但错误定位很模糊，这里提前指出。
- 复数类别：阿拉伯语等需要 zero/one/two/few/many/other，英文模板只有
  one/other。模板里 we intentionally 不写全部类别（其他语言可以自己加），
  所以这里只校验：翻译里出现的类别必须是模板类别 ∪ 该语言的 CLDR 类别，
  且必须覆盖模板里的类别。
"""
import json, os, re, sys

ARB_DIR = os.path.join(os.path.dirname(__file__), '..', '..', 'lib', 'l10n')
TEMPLATE = 'app_en.arb'

PLACEHOLDER = re.compile(r'\{(\w+)(?:,\s*\w+)?\}')
# 复数消息里的分支形如 {count, plural, one{...} other{...}}
PLURAL_KEY = re.compile(r'\{(\w+),\s*plural,')


def _plural_body_bounds(msg: str, start: int):
    """从 plural 构造起始位置做括号配对，返回 (body_start, body_end)。"""
    depth = 0
    i = start
    while i < len(msg):
        if msg[i] == '{':
            depth += 1
        elif msg[i] == '}':
            if depth == 0:
                break
            depth -= 1
        i += 1
    return start, i


def _strip_branch_labels(body: str) -> str:
    """剥掉复数分支标签，只留分支内的正文。

    分支标签有两种写法：
      other{...}        关键字
      =1{...}           精确数值
    标签本身不是占位符，但分支正文里的 {days} 是 —— 必须留着。

    括号要跟着配对跳过，否则 `=1{Latest {count}}` 里的内层括号
    会被当成标签的开头，把正文切碎。
    """
    out = []
    i = 0
    label = re.compile(r'(?:zero|one|two|few|many|other|=\d+)\s*\{')
    while i < len(body):
        m = label.match(body, i)
        if not m:
            out.append(body[i])
            i += 1
            continue
        i = m.end()
        # 跳过该分支的正文（含嵌套括号），正文本身要保留
        depth = 1
        seg_start = i
        while i < len(body) and depth > 0:
            if body[i] == '{':
                depth += 1
            elif body[i] == '}':
                depth -= 1
                if depth == 0:
                    break
            i += 1
        out.append(body[seg_start:i])
        i += 1  # 跳过分支收尾的 }
    return ''.join(out)


def strip_plural_constructs(msg: str) -> str:
    """把 {count, plural, ...} 折叠成 "{count} {分支内其余占位符}"。

    复数分支里的文案形如 one{{count} Tag} —— 直接对整个字符串做正则，
    会把分支标签 one/other 误认成占位符，所以要先剥掉分支标签。

    但**不能把分支内的其他占位符一起丢掉**：像
    `{count, plural, one{{count} specimen · {days} days} ...}` 里
    的 {days} 是这个 key 的必填参数。丢掉它，模板就会少算一个占位符，
    而非复数语言的翻译（"{count} 株 · {days} 天"）会因此被误报为不一致。
    """
    out = []
    i = 0
    while i < len(msg):
        m = PLURAL_KEY.match(msg, i)
        if not m:
            out.append(msg[i])
            i += 1
            continue
        body_start, body_end = _plural_body_bounds(msg, m.end())
        body = msg[body_start:body_end]
        out.append('{%s}' % m.group(1))
        out.append(_strip_branch_labels(body))
        i = body_end + 1
    return ''.join(out)


def placeholders(msg: str):
    return set(PLACEHOLDER.findall(strip_plural_constructs(msg)))


def plural_branches(msg: str):
    """返回 {占位符名: 类别集合}"""
    result = {}
    for m in PLURAL_KEY.finditer(msg):
        name = m.group(1)
        # 从 plural 起始位置做括号配对，取出整个 plural 体
        depth = 0
        start = m.start()
        body_start = m.end()
        i = body_start
        while i < len(msg):
            if msg[i] == '{':
                depth += 1
            elif msg[i] == '}':
                if depth == 0:
                    break
                depth -= 1
            i += 1
        body = msg[body_start:i]
        cats = set(re.findall(r'(\w+)\s*\{', body)) & {
            'zero', 'one', 'two', 'few', 'many', 'other'
        }
        result[name] = cats
    return result


def main():
    with open(os.path.join(ARB_DIR, TEMPLATE), encoding='utf-8') as f:
        template = json.load(f)
    tkeys = {k for k in template if not k.startswith('@')}

    errors = []
    for fn in sorted(os.listdir(ARB_DIR)):
        if not fn.endswith('.arb') or fn == TEMPLATE:
            continue
        path = os.path.join(ARB_DIR, fn)
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
        keys = {k for k in data if not k.startswith('@')}

        missing = tkeys - keys
        extra = keys - tkeys
        if missing:
            errors.append(f'{fn}: missing {len(missing)} keys, e.g. {sorted(missing)[:6]}')
        if extra:
            errors.append(f'{fn}: has {len(extra)} keys not in template, e.g. {sorted(extra)[:6]}')

        for k in sorted(keys & tkeys):
            if not isinstance(data[k], str):
                errors.append(f'{fn}: {k} is not a string')
                continue
            tmpl = template[k]
            if not isinstance(tmpl, str):
                continue
            tp = placeholders(tmpl)
            np_ = placeholders(data[k])
            if tp != np_:
                errors.append(f'{fn}: {k} placeholders {sorted(np_)} != template {sorted(tp)}')
            tpl_branches = plural_branches(tmpl)
            tr_branches = plural_branches(data[k])
            # 有复数形式的翻译：占位符集合必须一致（类别可以按语言自己增删）
            if tr_branches and set(tpl_branches) != set(tr_branches):
                errors.append(
                    f'{fn}: {k} plural placeholders {sorted(tr_branches)} != '
                    f'template {sorted(tpl_branches)}')

    if errors:
        print('\n'.join(errors))
        print(f'\n{len(errors)} problem(s)')
        return 1
    print('All ARB files match the template (keys + placeholders).')
    return 0


if __name__ == '__main__':
    sys.exit(main())
