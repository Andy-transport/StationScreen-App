#!/usr/bin/env python3
"""生成 1024×1024 原创 App 图标：黑曜石底 + 暖金车站信息屏 / 列车徽标。

不包含任何铁路机构标识或版权素材，图形全部由基础几何形状绘制。
用法：python3 scripts/make_icon.py
输出：Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

S = 2  # 2 倍超采样后缩小，边缘更干净
SIZE = 1024 * S
OUT = Path(__file__).resolve().parent.parent / "Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"

BG = (11, 13, 16)          # #0B0D10
PANEL = (20, 23, 28)       # #14171C
GOLD = (216, 179, 106)     # #D8B36A
GOLD_SOFT = (232, 207, 153)
GOLD_DIM = (120, 100, 64)
BAR = (58, 50, 37)
LINE = (42, 36, 24)


def sc(*values):
    return tuple(int(round(v * S)) for v in values)


def rounded(draw, box, radius, fill=None, outline=None, width=1):
    draw.rounded_rectangle(sc(*box), radius=radius * S, fill=fill, outline=outline, width=width * S)


def build() -> Image.Image:
    img = Image.new("RGB", (SIZE, SIZE), BG)

    # 暖金径向光晕（加法叠加）
    glow = Image.new("L", (SIZE, SIZE), 0)
    gd = ImageDraw.Draw(glow)
    cx, cy = 512 * S, 470 * S
    for i in range(48, 0, -1):
        r = int(640 * S * i / 48)
        gd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=int(90 * (1 - i / 48) ** 1.8))
    glow = glow.filter(ImageFilter.GaussianBlur(40 * S))
    base = Image.new("RGB", (SIZE, SIZE), BG)
    warm = Image.new("RGB", (SIZE, SIZE), (92, 72, 36))
    img = Image.composite(warm, base, glow.point(lambda p: int(p * 0.5)))

    draw = ImageDraw.Draw(img)

    # 信息屏外框
    rounded(draw, (128, 176, 896, 848), 64, fill=PANEL)
    rounded(draw, (128, 176, 896, 848), 64, outline=GOLD, width=14)
    rounded(draw, (158, 206, 866, 818), 44, outline=(70, 58, 38), width=3)

    # 列车徽章（金色圆章 + 列车正面剪影）
    badge_c = (512, 288)
    draw.ellipse(sc(badge_c[0] - 60, badge_c[1] - 60, badge_c[0] + 60, badge_c[1] + 60), fill=GOLD)
    rounded(draw, (474, 248, 550, 318), 18, fill=PANEL)
    rounded(draw, (486, 260, 538, 290), 9, fill=GOLD_SOFT)
    draw.ellipse(sc(489, 299, 501, 311), fill=GOLD_SOFT)
    draw.ellipse(sc(523, 299, 535, 311), fill=GOLD_SOFT)
    draw.rectangle(sc(500, 236, 524, 250), fill=GOLD)
    draw.line(sc(428, 350, 596, 350), fill=GOLD, width=5 * S)
    draw.line(sc(444, 362, 580, 362), fill=GOLD_DIM, width=4 * S)

    # 分隔线
    draw.line(sc(182, 392, 842, 392), fill=LINE, width=3 * S)

    # 5 行车次信息：时间块 / 区间条 / 状态胶囊
    rows = [
        # (center_y, time_w, route_end, filled_status, gold_time)
        (462, 88, 640, True, True),
        (544, 98, 612, False, True),
        (626, 80, 660, True, True),
        (708, 92, 630, False, True),
        (790, 84, 648, True, True),
    ]
    for index, (cy, time_w, route_end, filled, gold_time) in enumerate(rows):
        # 时间块
        rounded(draw, (182, cy - 18, 182 + time_w, cy + 18), 18, fill=GOLD if gold_time else GOLD_DIM)
        # 区间条
        rounded(draw, (312, cy - 13, route_end, cy + 13), 13, fill=BAR)
        # 状态胶囊
        if filled:
            rounded(draw, (704, cy - 20, 842, cy + 20), 20, fill=GOLD)
        else:
            rounded(draw, (704, cy - 20, 842, cy + 20), 20, outline=GOLD, width=5)
        if index < len(rows) - 1:
            sep_y = cy + 41
            draw.line(sc(182, sep_y, 842, sep_y), fill=LINE, width=2 * S)

    # 底部铁路线元素
    draw.line(sc(372, 922, 652, 922), fill=GOLD, width=8 * S)
    draw.ellipse(sc(326, 906, 358, 938), fill=GOLD)
    draw.ellipse(sc(666, 906, 698, 938), fill=GOLD)
    draw.ellipse(sc(492, 906, 532, 946), fill=GOLD_SOFT)
    draw.ellipse(sc(502, 916, 522, 936), fill=PANEL)

    return img.resize((1024, 1024), Image.LANCZOS)


def main():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    icon = build()
    icon.save(OUT, "PNG", optimize=True)
    print(f"wrote {OUT} ({OUT.stat().st_size} bytes, {icon.size[0]}x{icon.size[1]})")


if __name__ == "__main__":
    main()
