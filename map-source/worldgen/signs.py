"""永安路上看得到的牌子：地名牌、社區大石頭、牌樓、反光鏡、里程牌。
hires 的（有中文字的）畫在世界解析度，存成 oldprops/sign_*.png；其他是一般美術像素的小圖。"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import tiles as TL

OUTDIR = os.path.join(TL.HERE, 'oldprops')
os.makedirs(OUTDIR, exist_ok=True)
SANS = '/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc'
if not os.path.exists(SANS):
    SANS = '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc'
SERIF = '/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc'
LINE = (52, 46, 52, 255)


def font(path, size):
    for i in range(8):
        try:
            f = ImageFont.truetype(path, size, index=i)
        except Exception:
            break
        if 'TC' in f.getname()[0]:
            return f
    return ImageFont.truetype(path, size)


def _save(im, name):
    p = os.path.join(OUTDIR, 'sign_%s.png' % name)
    im.save(p)
    return p


def _text(d, cx, y, s, f, fill, edge=None):
    w = d.textlength(s, font=f)
    x = round(cx - w / 2)
    if edge:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            d.text((x + dx, y + dy), s, font=f, fill=edge)
    d.text((x, y), s, font=f, fill=fill)


def board(name, text, style='wood', arrow=None):
    """路邊的地名牌。style：wood 步道木牌、green 公路綠牌、blue 社區藍牌"""
    f = font(SANS, 16)
    tmp = ImageDraw.Draw(Image.new('L', (4, 4)))
    tw = int(tmp.textlength(text, font=f))
    w, h = max(48, tw + 18), 62
    w += w % 2
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)
    pal = {'wood': ((126, 88, 58), (160, 116, 76), (252, 240, 210)), 'green': ((26, 104, 74), (38, 132, 92), (250, 252, 246)),
           'blue': ((38, 84, 128), (54, 108, 156), (250, 252, 252))}[style]
    post = (104, 76, 58) if style == 'wood' else (150, 154, 158)
    for px in ((10, w - 14) if w > 62 else (w // 2 - 2,)):
        d.rectangle([px, 26, px + 4, h - 1], fill=post + (255,), outline=LINE)
    d.rectangle([0, 0, w - 1, 28], fill=pal[0] + (255,), outline=LINE)
    d.rectangle([2, 2, w - 3, 24], fill=pal[1] + (255,))
    if style == 'wood':
        for y in (8, 16):
            d.line([3, y, w - 4, y], fill=(148, 106, 70, 255))
    else:
        d.rectangle([3, 3, w - 4, 23], outline=(236, 240, 236, 255))
    _text(d, w / 2, 1, text, f, pal[2] + (255,))
    return _save(im, name)


def boulder(name, text):
    w, h = 132, 92
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)
    body = [(4, 88), (2, 62), (10, 34), (28, 12), (58, 3), (92, 6), (116, 22), (128, 50), (129, 88)]
    d.polygon(body, fill=(150, 140, 126, 255), outline=LINE)
    d.polygon([(10, 58), (16, 36), (32, 17), (58, 8), (90, 11), (110, 24), (100, 30), (60, 22), (32, 34), (18, 62)], fill=(182, 172, 154, 255))
    d.polygon([(4, 88), (4, 74), (40, 82), (92, 80), (127, 70), (129, 88)], fill=(116, 106, 98, 255))
    r = np.random.default_rng(4)
    a = np.asarray(im).copy()
    on = a[..., 3] > 0
    n = r.random(on.shape)
    a[on & (n < .05), :3] = (a[on & (n < .05), :3] * .86).astype(np.uint8)
    a[on & (n > .96), :3] = np.clip(a[on & (n > .96), :3] * 1.12, 0, 255).astype(np.uint8)
    im = Image.fromarray(a, 'RGBA')
    d = ImageDraw.Draw(im)
    _text(d, w / 2 + 1, 33, text, font(SERIF, 25), (178, 44, 36, 255), (222, 210, 190, 255))
    d.line([2, 90, 129, 90], fill=(52, 92, 62, 255), width=2)
    return _save(im, name)


def paifang(name, text):
    """台式牌樓：紅柱、綠瓦、燕尾脊"""
    w, h = 192, 176
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)
    red, red_d, red_l = (188, 58, 46, 255), (132, 36, 38, 255), (214, 92, 66, 255)
    gold, green, green_d = (232, 190, 84, 255), (58, 132, 104, 255), (34, 92, 80, 255)
    for x in (16, 158):
        d.rectangle([x, 58, x + 17, h - 8], fill=red, outline=LINE)
        d.rectangle([x + 2, 60, x + 5, h - 10], fill=red_l)
        d.rectangle([x + 13, 60, x + 15, h - 10], fill=red_d)
        d.rectangle([x - 4, h - 16, x + 21, h - 1], fill=(156, 152, 146, 255), outline=LINE)
        d.rectangle([x - 2, h - 14, x + 19, h - 11], fill=(188, 184, 176, 255))
    d.rectangle([8, 60, 183, 76], fill=red, outline=LINE)                       # 橫樑
    d.rectangle([10, 62, 181, 64], fill=red_l)
    for x in range(20, 176, 16):
        d.rectangle([x, 68, x + 8, 72], fill=gold)
    d.rectangle([52, 34, 139, 60], fill=(60, 44, 42, 255), outline=gold)        # 匾額
    d.rectangle([54, 36, 137, 58], outline=(150, 112, 52, 255))
    _text(d, 96, 33, text, font(SERIF, 20), (248, 214, 110, 255))

    def roof(cx, y, half, hh):
        pts = [(cx - half, y + hh - 5), (cx - half - 7, y + hh - 14), (cx - half + 14, y + 6), (cx + half - 14, y + 6), (cx + half + 7, y + hh - 14), (cx + half, y + hh - 5),
               (cx + half - 8, y + hh), (cx - half + 8, y + hh)]
        d.polygon(pts, fill=green, outline=LINE)
        for x in range(int(cx - half + 10), int(cx + half - 6), 7):
            d.line([x, y + 8, x - (cx - x) * 0.05, y + hh - 2], fill=green_d, width=2)
        d.line([cx - half + 10, y + 5, cx + half - 10, y + 5], fill=red, width=4)     # 屋脊
        d.line([cx - half + 10, y + 5, cx - half - 1, y - 4], fill=red, width=3)
        d.line([cx + half - 10, y + 5, cx + half + 1, y - 4], fill=red, width=3)
        d.line([cx - half + 8, y + hh - 1, cx + half - 8, y + hh - 1], fill=gold, width=2)
    roof(34, 40, 32, 22)
    roof(157, 40, 32, 22)
    roof(96, 8, 56, 28)
    return _save(im, name)


def mirror():
    """彎道反光鏡"""
    im = Image.new('RGBA', (14, 34))
    d = ImageDraw.Draw(im)
    d.rectangle([6, 12, 7, 33], fill=(224, 120, 44, 255))
    d.line([8, 14, 8, 33], fill=(158, 78, 34, 255))
    d.ellipse([0, 0, 13, 13], fill=(226, 116, 40, 255), outline=LINE)
    d.ellipse([2, 2, 11, 11], fill=(176, 214, 222, 255))
    d.arc([3, 3, 10, 10], 180, 280, fill=(244, 252, 252, 255))
    d.line([4, 9, 9, 9], fill=(96, 142, 110, 255))
    return im


def km_post(name, text):
    f = font(SANS, 13)
    im = Image.new('RGBA', (40, 46))
    d = ImageDraw.Draw(im)
    d.rectangle([18, 20, 21, 45], fill=(150, 154, 158, 255), outline=LINE)
    d.rectangle([0, 0, 39, 24], fill=(26, 104, 74, 255), outline=LINE)
    d.rectangle([2, 2, 37, 22], outline=(236, 240, 236, 255))
    _text(d, 20, 2, text, f, (250, 252, 246, 255))
    return _save(im, name)


def temple(flip=False):
    """山裡的小廟：LandGodShrine 放大一號"""
    im = TL.img(TL.CUSTOM + 'LandGodShrine.png')
    if flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    return im
