#!/usr/bin/env python3
"""生成「灵动岛宠物」插件图标：岛屿胶囊 + 爪印，纯代码绘制。"""
from PIL import Image, ImageDraw, ImageFilter
import math, os

MASTER = 696
OUT = [(87, "Icon@3x.png"), (58, "Icon@2x.png"), (29, "Icon.png")]

def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))

def vertical_gradient(size, top, bottom):
    img = Image.new("RGB", (1, size), top)
    d = ImageDraw.Draw(img)
    for y in range(size):
        d.point((0, y), lerp(top, bottom, y / max(1, size - 1)))
    return img.resize((size, size), Image.BICUBIC)

def rounded_mask(size, radius):
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        (0, 0, size * 4 - 1, size * 4 - 1), radius=radius * 4, fill=255)
    return m.resize((size, size), Image.LANCZOS)

def main():
    S = MASTER
    bg = vertical_gradient(S, (58, 74, 255), (126, 58, 226))

    # 左上角柔光
    glow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(glow).ellipse((-S * 0.25, -S * 0.35, S * 0.75, S * 0.65), fill=90)
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.10))
    bg = Image.composite(Image.new("RGB", (S, S), (255, 255, 255)), bg, glow.point(lambda v: int(v * 0.55)))

    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    # 岛屿胶囊（真实灵动岛的形状）+ 底部投影
    isl_w, isl_h = S * 0.58, S * 0.155
    isl_x = (S - isl_w) / 2
    isl_y = S * 0.150
    shadow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shadow).rounded_rectangle(
        (isl_x, isl_y + S * 0.022, isl_x + isl_w, isl_y + isl_h + S * 0.022),
        radius=isl_h / 2, fill=70)
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.022))
    layer.alpha_composite(Image.merge("RGBA", (
        Image.new("L", (S, S), 20), Image.new("L", (S, S), 12),
        Image.new("L", (S, S), 60), shadow)))
    d.rounded_rectangle((isl_x, isl_y, isl_x + isl_w, isl_y + isl_h),
                        radius=isl_h / 2, fill=(255, 255, 255, 240))

    # 小猫头（宠物形象）：圆头 + 两只三角耳 + 眼睛
    fur = (255, 206, 84, 255)
    head_c = (S * 0.50, S * 0.690)
    head_w, head_h = S * 0.395, S * 0.330
    ear = S * 0.158

    # 耳朵（先画，再让头盖住根部）
    for sx in (-1, 1):
        bx = head_c[0] + sx * head_w * 0.300
        tip = (bx + sx * ear * 0.14, head_c[1] - head_h * 0.90)
        d.polygon([(bx - ear * 0.80, head_c[1] - head_h * 0.18),
                   (bx + ear * 0.80, head_c[1] - head_h * 0.10),
                   tip], fill=fur)

    d.ellipse((head_c[0] - head_w / 2, head_c[1] - head_h / 2,
               head_c[0] + head_w / 2, head_c[1] + head_h / 2), fill=fur)

    # 眼睛
    eye_w, eye_h = S * 0.050, S * 0.062
    for sx in (-1, 1):
        ex = head_c[0] + sx * head_w * 0.205
        ey = head_c[1] - head_h * 0.030
        d.ellipse((ex - eye_w / 2, ey - eye_h / 2, ex + eye_w / 2, ey + eye_h / 2),
                  fill=(46, 38, 122, 255))

    # 额头高光
    hl = Image.new("L", (S, S), 0)
    ImageDraw.Draw(hl).ellipse((head_c[0] - head_w * 0.30, head_c[1] - head_h * 0.40,
                                head_c[0] - head_w * 0.02, head_c[1] - head_h * 0.12), fill=95)
    layer.alpha_composite(Image.merge("RGBA", (
        Image.new("L", (S, S), 255), Image.new("L", (S, S), 255),
        Image.new("L", (S, S), 255), hl.filter(ImageFilter.GaussianBlur(S * 0.022)))), (0, 0))

    icon = bg.convert("RGBA")
    icon.alpha_composite(layer)
    icon.putalpha(rounded_mask(S, S * 0.225))

    for px, name in OUT:
        icon.resize((px, px), Image.LANCZOS).save(os.path.join("Resources", name))
        print(name, px)

if __name__ == "__main__":
    main()
