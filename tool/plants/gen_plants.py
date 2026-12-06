#!/usr/bin/env python3
"""生成 assets/plants/ 下的 15 张植物矢量图（3 物种 × 5 阶段）。

为什么用生成脚本而不是手绘 15 个 SVG：
- 同一个物种的 5 个阶段必须共用同一套盆、茎、叶比例，
  手绘几乎必然出现「第 3 阶段的盆比第 4 阶段宽」这类漂移。
- 调色/叶形只改一处，15 张一起变。

产物是纯 SVG（无外部依赖），Flutter 侧用 flutter_svg 渲染。
背景透明：窗台、光柱、影子都在 Flutter 里合成，
这样深色模式和主题色能跟着 App 走，不用出两套图。

用法：
    python3 -I tool/plants/gen_plants.py
"""

import math
import os

OUT_DIR = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'plants')

# ---- 与 lib/core/theme/glow_tokens.dart 一致 ----
STEM = '#5E8A6D'        # successDeep
LEAF_A = '#7BA688'      # exercise
LEAF_B = '#8FB99B'      # 浅一档，交替使用产生层次
LEAF_C = '#6B9A7B'      # 深一档
BUD = '#E0B0AA'         # 花苞，接近 coralSoft 的暖粉
POT = '#C98E5C'         # weight
POT_DARK = '#AE7748'
POT_SOIL = '#8C6440'

# 画布 100×100，土壤线 y=86，花盆 82..96
SOIL_Y = 86
POT_TOP = 82
POT_BOTTOM = 96

# 阶段阈值，必须与 Dart 侧 PlantSpecies.stageThresholds 一致
STAGE_DAYS = [0, 3, 10, 19, 30]


def leaf(base_x, base_y, angle_deg, length, width, fill, midrib=False):
    """一片叶子：两条二次曲线围成的对称椭圆，可选中脉。"""
    a = math.radians(angle_deg)
    dx, dy = math.cos(a), math.sin(a)
    px, py = -dy, dx

    tip_x = base_x + dx * length
    tip_y = base_y + dy * length
    c1x = base_x + dx * length * 0.45 + px * width
    c1y = base_y + dy * length * 0.45 + py * width
    c2x = base_x + dx * length * 0.45 - px * width
    c2y = base_y + dy * length * 0.45 - py * width

    out = (
        f'<path d="M{base_x:.2f} {base_y:.2f}'
        f'Q{c1x:.2f} {c1y:.2f} {tip_x:.2f} {tip_y:.2f}'
        f'Q{c2x:.2f} {c2y:.2f} {base_x:.2f} {base_y:.2f}Z" fill="{fill}"/>'
    )
    if midrib:
        out += (
            f'<path d="M{base_x:.2f} {base_y:.2f}'
            f'L{tip_x:.2f} {tip_y:.2f}" stroke="{STEM}" stroke-width="0.8"'
            f' stroke-linecap="round" opacity="0.45"/>'
        )
    return out


def pot(scale=1.0, tall=False):
    """陶盆。所有阶段共用同一几何，只按 scale 微调。"""
    top_w, bot_w = 19 * scale, 14 * scale
    h = (POT_BOTTOM - POT_TOP) if not tall else (POT_BOTTOM - POT_TOP + 2)
    cx = 50
    y0 = SOIL_Y - 4 if tall else POT_TOP
    y1 = y0 + h

    lip_y = y0 + h * 0.34
    parts = [
        f'<path d="M{cx - top_w:.2f} {y0:.2f}'
        f'L{cx + top_w:.2f} {y0:.2f}'
        f'L{cx + bot_w:.2f} {y1:.2f}'
        f'L{cx - bot_w:.2f} {y1:.2f}Z" fill="{POT}"/>',
        f'<path d="M{cx - top_w:.2f} {y0:.2f}'
        f'L{cx + top_w:.2f} {y0:.2f}'
        f'L{cx + top_w - 0.6:.2f} {lip_y:.2f}'
        f'L{cx - top_w + 0.6:.2f} {lip_y:.2f}Z" fill="{POT_DARK}"/>',
    ]
    return ''.join(parts)


def basil(stage):
    """罗勒：对生圆叶，成株顶部抽花苞。"""
    if stage == 0:
        return (
            pot(0.72)
            + f'<path d="M50 82V70" stroke="{STEM}" stroke-width="2.6" stroke-linecap="round"/>'
            + leaf(50, 71, -118, 13, 6.2, LEAF_A)
            + leaf(50, 71, -62, 13, 6.2, LEAF_B)
        )

    heights = {1: 76, 2: 64, 3: 50, 4: 36}
    counts = {1: 1, 2: 2, 3: 3, 4: 4}
    # 叶长必须明显大于花盆半径（19），否则整株宽度被盆口吃掉，
    # 视觉上就是「一根草插在盆里」。
    lens = {1: 18, 2: 23, 3: 27, 4: 30}
    top = heights[stage]
    n = counts[stage]
    L = lens[stage]
    sw = 2.8 if stage < 3 else 3.0

    out = pot(0.85 if stage < 3 else 1.0)
    out += f'<path d="M50 84V{top}" stroke="{STEM}" stroke-width="{sw}" stroke-linecap="round"/>'

    gap = (84 - top) / (n + 0.6)
    for i in range(n):
        y = 84 - gap * (i + 0.9)
        # 越往上越平展、越宽，形成「下窄上宽」的罗勒轮廓。
        # 之前 spread 只到 40 度，5 对叶子叠在一条竖线上，
        # 看起来像一束草而不是一株植物。
        spread = 52 + i * 7
        size = 1.0 - i * 0.06
        fill = LEAF_A if i % 2 == 0 else LEAF_B
        # 罗勒叶接近心形，宽长比约 0.6。
        # 太窄的话 48px 缩略图里叶尖会糊成一条线。
        out += leaf(50, y, -90 - spread, L * size, L * 0.60 * size, fill, midrib=stage >= 2)
        out += leaf(50, y, -90 + spread, L * size, L * 0.60 * size, fill, midrib=stage >= 2)

    if stage == 4:
        out += f'<path d="M50 {top}V{top - 8}" stroke="{STEM}" stroke-width="2" stroke-linecap="round"/>'
        for dx in (-3.4, 0, 3.4):
            out += f'<circle cx="{50 + dx:.2f}" cy="{top - 10:.2f}" r="2.1" fill="{BUD}"/>'
        out += leaf(50, top + 6, -104, L * 0.6, L * 0.2, LEAF_C)
        out += leaf(50, top + 6, -76, L * 0.6, L * 0.2, LEAF_C)

    return out


def mint(stage):
    """薄荷：尖叶、对生、叶片略窄，整体更轻盈。"""
    if stage == 0:
        return (
            pot(0.72)
            + f'<path d="M50 82V69" stroke="{STEM}" stroke-width="2.6" stroke-linecap="round"/>'
            + leaf(50, 70, -122, 14, 5.0, LEAF_A)
            + leaf(50, 70, -58, 14, 5.0, LEAF_B)
        )

    heights = {1: 74, 2: 60, 3: 46, 4: 32}
    counts = {1: 1, 2: 3, 3: 4, 4: 5}
    lens = {1: 18, 2: 21, 3: 24, 4: 26}
    top = heights[stage]
    n = counts[stage]
    L = lens[stage]
    sw = 2.6 if stage < 3 else 2.9

    out = pot(0.85 if stage < 3 else 1.0)
    out += f'<path d="M50 84V{top}" stroke="{STEM}" stroke-width="{sw}" stroke-linecap="round"/>'

    gap = (84 - top) / (n + 0.4)
    for i in range(n):
        y = 84 - gap * (i + 0.8)
        spread = 50 + i * 6
        size = 1.0 - i * 0.06
        fill = LEAF_A if i % 2 == 0 else LEAF_B
        # 薄荷叶比罗勒窄一档，但仍然要保证小尺寸可辨
        out += leaf(50, y, -90 - spread, L * size, L * 0.46 * size, fill, midrib=stage >= 2)
        out += leaf(50, y, -90 + spread, L * size, L * 0.46 * size, fill, midrib=stage >= 2)

    if stage == 4:
        out += leaf(50, top, -90, L * 0.7, L * 0.22, LEAF_C)
        out += f'<circle cx="50" cy="{top - 6}" r="2.4" fill="{BUD}"/>'
        out += f'<circle cx="{53.6:.2f}" cy="{top - 3.4:.2f}" r="1.8" fill="{BUD}"/>'

    return out


def rosemary(stage):
    """迷迭香：木质细茎，针状叶沿茎两侧密生。"""
    if stage == 0:
        return (
            pot(0.72, tall=True)
            + f'<path d="M50 82V62" stroke="{STEM}" stroke-width="2.2" stroke-linecap="round"/>'
            + leaf(50, 70, -142, 9, 2.0, LEAF_A)
            + leaf(50, 70, -38, 9, 2.0, LEAF_A)
            + leaf(50, 64, -138, 8, 1.8, LEAF_B)
            + leaf(50, 64, -42, 8, 1.8, LEAF_B)
        )

    heights = {1: 66, 2: 50, 3: 34, 4: 20}
    pairs = {1: 3, 2: 5, 3: 7, 4: 9}
    top = heights[stage]
    n = pairs[stage]

    out = pot(0.85 if stage < 3 else 1.0, tall=True)
    out += f'<path d="M50 86V{top}" stroke="#8B7A55" stroke-width="1.9" stroke-linecap="round"/>'

    gap = (86 - top) / (n + 0.5)
    for i in range(n):
        y = 86 - gap * (i + 0.6)
        size = 1.0 - i * 0.045
        fill = LEAF_A if i % 2 == 0 else LEAF_B
        # 针叶角度比之前开一些（42° → 58°），否则整株看着像一根棍子
        out += leaf(50, y, -90 - 60, 16 * size, 2.4 * size, fill)
        out += leaf(50, y, -90 + 60, 16 * size, 2.4 * size, fill)

    if stage == 4:
        for dy in (0, -3):
            out += f'<circle cx="50" cy="{top + dy - 2:.2f}" r="1.9" fill="{BUD}"/>'
        out += leaf(50, top + 8, -90 - 34, 9, 1.7, LEAF_C)
        out += leaf(50, top + 8, -90 + 34, 9, 1.7, LEAF_C)

    return out


SPECIES = {
    'basil': basil,
    'mint': mint,
    'rosemary': rosemary,
}

TEMPLATE = (
    '<svg width="{w}" height="{h}" viewBox="{vb}" fill="none" '
    'xmlns="http://www.w3.org/2000/svg">{body}</svg>\n'
)


def content_bounds(body, common=None):
    """按路径坐标算包围盒。

    **关键**：同一物种的所有阶段必须共用同一个 viewBox，
    否则幼苗会被放大到和成株一样大，「长大」这件事就消失了。
    所以这里只负责算出**整组共用的那个框**，单个阶段直接复用。
    """
    import re as _re
    xs, ys = [], []
    for d in _re.findall(r'd="([^"]+)"', body):
        for a, b in _re.findall(r'[MLQC]?\s*(-?\d+\.?\d*)\s+(-?\d+\.?\d*)', d):
            xs.append(float(a)); ys.append(float(b))
    for c in _re.findall(r'<circle[^>]*>', body):
        cx = float(_re.search(r'cx="([-\d.]+)"', c).group(1))
        cy = float(_re.search(r'cy="([-\d.]+)"', c).group(1))
        r = float(_re.search(r'r="([-\d.]+)"', c).group(1))
        xs += [cx - r, cx + r]; ys += [cy - r, cy + r]
    if not xs:
        return 0, 0, 100, 100

    pad = 2.0
    x0, x1 = min(xs) - pad, max(xs) + pad
    y0, y1 = min(ys) - pad, max(ys) + pad
    # 正方形视图框：否则不同阶段宽高比不同，缩放时会变形
    w, h = x1 - x0, y1 - y0
    side = max(w, h)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return cx - side / 2, cy - side / 2, side, side


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    written = []
    for name, fn in SPECIES.items():
        bodies = [fn(stage) for stage in range(5)]

        # 整组共用同一个 viewBox：取所有阶段的并集。
        # 这样第 1 阶段真的比第 5 阶段小，「长大」才看得见。
        xs, ys = [], []
        for body in bodies:
            bx, by, side, _ = content_bounds(body)
            xs += [bx, bx + side]
            ys += [by, by + side]
        side = max(max(xs) - min(xs), max(ys) - min(ys))

        for stage, body in enumerate(bodies):
            path = os.path.join(OUT_DIR, f'{name}_{stage}.svg')
            with open(path, 'w', encoding='utf-8') as f:
                f.write(TEMPLATE.format(
                    w=round(side, 1), h=round(side, 1),
                    vb='%.1f %.1f %.1f %.1f' % (min(xs), min(ys), side, side),
                    body=body,
                ))
            written.append(path)
    print(f'✓ 生成 {len(written)} 张')
    for p in written:
        print('  ', os.path.relpath(p, os.path.join(os.path.dirname(__file__), '..', '..')))


if __name__ == '__main__':
    main()
