"""Small hand-coded pixel sprites for the 支線 props (things the LimeZu packs do not have)."""
import math
import numpy as np
from PIL import Image, ImageDraw
import tiles as TL
from tiles import img, single

OUT = (58, 58, 80, 255)          # LimeZu outline
G0, G1, G2, G3, G4 = (26, 82, 73, 255), (31, 97, 79, 255), (38, 139, 73, 255), (45, 162, 51, 255), (100, 182, 59, 255)
ST0, ST1, ST2, ST3 = (92, 88, 96, 255), (122, 120, 126, 255), (156, 154, 156, 255), (190, 188, 184, 255)
RED, RED_D = (196, 62, 52, 255), (140, 42, 46, 255)
BR0, BR1, BR2 = (70, 50, 46, 255), (104, 76, 60, 255), (138, 104, 76, 255)
GOLD = (226, 184, 60, 255)

FONT = {'0': '111101101101111', '1': '010110010010111', '2': '111001111100111', '3': '111001111001111',
        '4': '101101111001001', '5': '111100111001111', '6': '111100111101111', '7': '111001010010010',
        '8': '111101111101111', '9': '111101111001111'}


def _px(im, x, y, c):
    if 0 <= x < im.size[0] and 0 <= y < im.size[1]:
        im.putpixel((int(x), int(y)), c)


def _pix(im, colors=40, size=None):
    im = im.convert('RGBA')
    if size is not None:
        im = im.resize(size, Image.LANCZOS)
    a = np.asarray(im).copy()
    alpha = a[..., 3] > 120
    q = Image.fromarray(a[..., :3]).quantize(colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert('RGB')
    out = np.dstack([np.asarray(q), (alpha * 255).astype(np.uint8)])
    out[~alpha, :3] = 0
    return Image.fromarray(out, 'RGBA')


def year_stele(year):
    """年代石碑：a squat stone marker with the year cut into it."""
    w, h = 20, 26
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)
    d.rectangle([1, 21, 18, 25], fill=ST1, outline=OUT)                 # plinth
    d.rectangle([2, 21, 17, 21], fill=ST3)
    d.rounded_rectangle([3, 1, 16, 22], 3, fill=ST2, outline=OUT)        # slab
    d.line([4, 3, 4, 20], fill=ST3)                                      # lit left edge
    d.line([15, 4, 15, 20], fill=ST1)                                    # shaded right edge
    for (x, y) in [(6, 4), (12, 5), (8, 18), (13, 16), (5, 12)]:         # weathering
        _px(im, x, y, ST1)
    for (x, y) in [(4, 19), (5, 20), (14, 2)]:                           # moss
        _px(im, x, y, G2)
    s = str(year)
    # two rows of two digits (carved: dark cut, light lower edge)
    for i, ch in enumerate(s):
        ox = 5 + (i % 2) * 5
        oy = 6 + (i // 2) * 7
        bits = FONT[ch]
        for k, b in enumerate(bits):
            if b == '1':
                x, y = ox + k % 3, oy + k // 3
                _px(im, x, y, ST0)
    return im


def stone_tudigong(variant=1):
    """石頭土地公：一塊繫著紅布的石頭，前面一只小香爐。variant 2 = 石板砌的小祠。"""
    w, h = 24, 24
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)
    if variant == 1:
        d.ellipse([2, 17, 21, 23], fill=ST1, outline=OUT)                # flat base stone
        d.line([5, 18, 18, 18], fill=ST3)
        d.polygon([(7, 19), (6, 9), (9, 4), (14, 3), (17, 7), (18, 19)], fill=ST2, outline=OUT)   # the stone
        d.line([8, 9, 10, 5], fill=ST3)
        d.line([9, 6, 13, 5], fill=ST3)
        d.line([16, 9, 16, 17], fill=ST1)
        d.rectangle([7, 11, 17, 13], fill=RED)                           # red cloth
        d.line([7, 13, 17, 13], fill=RED_D)
        d.line([12, 13, 12, 16], fill=RED)                               # hanging end
        _px(im, 12, 17, RED_D)
        for (x, y) in [(9, 8), (14, 7), (11, 15)]:
            _px(im, x, y, ST1)
    else:
        d.rectangle([2, 19, 21, 23], fill=ST1, outline=OUT)              # base slab
        d.line([3, 20, 20, 20], fill=ST3)
        d.rectangle([4, 8, 7, 19], fill=ST2, outline=OUT)                # side slabs
        d.rectangle([16, 8, 19, 19], fill=ST2, outline=OUT)
        d.rectangle([8, 9, 15, 19], fill=(70, 70, 94, 255))              # dark niche
        d.polygon([(1, 8), (4, 3), (19, 3), (22, 8)], fill=ST2, outline=OUT)   # roof slab
        d.line([5, 4, 18, 4], fill=ST3)
        d.line([3, 7, 20, 7], fill=ST1)
        d.polygon([(10, 18), (10, 13), (12, 11), (14, 13), (14, 18)], fill=ST3, outline=ST0)   # the stone inside
        d.line([10, 15, 14, 15], fill=RED)
        for (x, y) in [(6, 3), (7, 3), (17, 4), (2, 8)]:
            _px(im, x, y, G2)
    # incense pot with two sticks
    d.rectangle([10, 20, 13, 22], fill=BR1, outline=BR0)
    _px(im, 11, 18, BR2); _px(im, 11, 19, BR2); _px(im, 13, 17, BR2); _px(im, 13, 18, BR2); _px(im, 13, 19, BR2)
    _px(im, 11, 17, (240, 120, 60, 255)); _px(im, 13, 16, (240, 120, 60, 255))
    return im


def tea_plant():
    """一叢茶樹（步道植物：茶樹）。"""
    import tea as TEAmod
    rgb = np.zeros((24, 32, 3), np.float32)
    rgb[:] = (1, 2, 3)
    m = TEAmod.paint_rows(rgb, [(0, 1, 0)], seed=11)
    # paint_rows draws above tile row 0 -> shift down so nothing is clipped
    rgb2 = np.zeros((32, 32, 3), np.float32)
    rgb2[:] = (1, 2, 3)
    m = TEAmod.paint_rows(rgb2, [(0, 1, 1)], seed=11)
    a = np.zeros((32, 32, 4), np.uint8)
    a[..., :3] = np.clip(rgb2, 0, 255).astype(np.uint8)
    a[..., 3] = m * 255
    ys, xs = np.nonzero(m)
    im = Image.fromarray(a, 'RGBA').crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    # a few white tea flowers
    for (x, y) in [(5, 4), (14, 6), (20, 3), (9, 9)]:
        if x < im.size[0] and y < im.size[1] and im.getpixel((x, y))[3]:
            im.putpixel((x, y), (240, 240, 228, 255))
            if x + 1 < im.size[0]:
                im.putpixel((x + 1, y), (232, 200, 80, 255))
    return im


def pot_tree():
    """古道旁的枯樹，枝上掛著一只舊鍋子。"""
    im = img(single('Camping_Tree_Dead_3')).copy()
    d = ImageDraw.Draw(im)
    x, y = 13, 22
    d.line([x + 3, y - 6, x + 3, y], fill=BR0)                           # cord
    d.ellipse([x, y, x + 7, y + 5], fill=(64, 62, 72, 255), outline=(36, 36, 48, 255))   # the wok
    d.line([x + 1, y + 1, x + 6, y + 1], fill=(118, 116, 126, 255))
    _px(im, x + 2, y + 3, (150, 148, 156, 255))
    return im


def giant_taro():
    """姑婆芋：三片比臉還大的葉子。"""
    w, h = 28, 26
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)

    def leaf(cx, cy, rx, ry, ang, tip):
        pts = []
        for i in range(20):
            t = i / 20 * 2 * math.pi
            # heart-ish outline: notch at the stalk end, point at the tip
            r = 1.0 - 0.28 * max(0.0, math.cos(t - math.pi)) ** 6 + 0.12 * max(0.0, math.cos(t)) ** 3
            x, y = rx * r * math.cos(t), ry * r * math.sin(t)
            ca, sa = math.cos(ang), math.sin(ang)
            pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
        d.polygon(pts, fill=G3, outline=G0)
        ca, sa = math.cos(ang), math.sin(ang)
        d.line([cx - rx * 0.7 * ca, cy - rx * 0.7 * sa, cx + rx * 0.8 * ca, cy + rx * 0.8 * sa], fill=G4)   # midrib
        for k in (-0.35, 0.15):
            bx, by = cx + rx * k * ca, cy + rx * k * sa
            d.line([bx, by, bx - ry * 0.6 * sa + 2 * ca, by + ry * 0.6 * ca + 2 * sa], fill=G2)
            d.line([bx, by, bx + ry * 0.6 * sa + 2 * ca, by - ry * 0.6 * ca + 2 * sa], fill=G2)

    for (x0, y0, x1, y1) in [(13, 24, 8, 14), (14, 24, 20, 12), (14, 24, 14, 8)]:   # stalks
        d.line([x0, y0, x1, y1], fill=G1)
    leaf(7, 12, 7, 5, math.radians(200), 1)
    leaf(21, 10, 7, 5, math.radians(-20), 1)
    leaf(14, 6, 6, 5, math.radians(-90), 1)
    d.ellipse([10, 22, 18, 25], fill=G1, outline=G0)
    return im


def tree_fern():
    """筆筒樹：細細的樹幹上一圈一圈的葉痕，頂上一把羽狀的葉子。"""
    w, h = 44, 56
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)
    cx = 22
    # trunk with leaf scars
    for y in range(22, 54):
        wob = 1 if (y // 9) % 2 == 0 else 0
        d.line([cx - 2 + wob, y, cx + 1 + wob, y], fill=BR1)
        _px(im, cx - 3 + wob, y, BR0)
        _px(im, cx + 2 + wob, y, BR0)
        _px(im, cx - 2 + wob, y, BR2)
        if y % 4 == 0:
            _px(im, cx - 1 + wob, y, BR0)
            _px(im, cx + wob, y + 1, BR0)
    d.ellipse([cx - 5, 52, cx + 5, 55], fill=G1, outline=G0)
    # fronds: arching ribs with leaflets on both sides
    fr = [(-170, 19), (-140, 20), (-110, 17), (-70, 17), (-40, 20), (-10, 19), (-90, 13), (160, 14), (20, 14)]
    top = (cx, 21)
    for ang, ln in fr:
        a = math.radians(ang)
        prev = top
        for i in range(1, ln + 1):
            t = i / ln
            x = top[0] + math.cos(a) * i
            y = top[1] + math.sin(a) * i + (t ** 2) * 9.0          # droop
            d.line([prev, (x, y)], fill=G1)
            if i % 2 == 0 and i > 2:
                nx, ny = -math.sin(a), math.cos(a)
                L = 3.2 * (1 - t * 0.75)
                for sgn in (-1, 1):
                    d.line([(x, y), (x + nx * L * sgn + math.cos(a) * 1.2, y + ny * L * sgn + 1.0)], fill=G3 if sgn < 0 else G2)
            prev = (x, y)
        _px(im, int(prev[0]), int(prev[1]), G4)
    d.ellipse([cx - 3, 18, cx + 3, 23], fill=BR1, outline=BR0)          # crown (fiddleheads)
    _px(im, cx - 1, 19, G4); _px(im, cx + 1, 20, G4)
    return im


def ferry():
    """清明節的接駁船：FerryBoat.png 只留船身（原圖右下角畫了一截碼頭）。"""
    im = _pix(img(TL.CUSTOM + 'FerryBoat.png'), 48, (64, 57))
    a = np.asarray(im).copy()
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    wood = (r > g) & (g > b) & (r - b > 28) & (r < 205) & (b < 150)
    dock = wood & (xx * 0.55 + yy > 30)
    a[dock, 3] = 0
    # anything left hanging below the hull line goes too
    a[(xx * 0.50 + yy > 52), 3] = 0
    im = Image.fromarray(a, 'RGBA')
    bb = im.getbbox()
    return im.crop(bb)


if __name__ == '__main__':
    import os
    items = [('1979', year_stele(1979)), ('1987', year_stele(1987)), ('1998', year_stele(1998)), ('tudi1', stone_tudigong(1)),
             ('tudi2', stone_tudigong(2)), ('tea', tea_plant()), ('pot', pot_tree()), ('taro', giant_taro()), ('fern', tree_fern())]
    S = 6
    W = sum(i.size[0] * S + 14 for _, i in items)
    Hh = max(i.size[1] for _, i in items) * S + 18
    sh = Image.new('RGB', (W, Hh), (71, 151, 87))
    dd = ImageDraw.Draw(sh)
    x = 0
    for n, i in items:
        b = i.resize((i.size[0] * S, i.size[1] * S), Image.NEAREST)
        sh.paste(b, (x, 0), b)
        dd.text((x, Hh - 12), n, fill=(255, 255, 0))
        x += b.size[0] + 14
    sh.save(os.path.expanduser('~/mnt/top-down-game/.screenshots/finale-audit/a_newprops.png'))
    print(sh.size)


def grass_tuft(seed):
    """一小叢草（12×9 以內）：深綠底、亮綠葉尖，和地面同一組綠，不搶人物。"""
    r = np.random.default_rng(9100 + seed)
    w, h = 13, 9
    a = np.zeros((h, w, 4), np.uint8)
    dark, mid, light = (47, 112, 78), (66, 146, 84), (136, 196, 98)
    for k in range(int(r.integers(3, 6))):
        x = float(r.integers(3, w - 3))
        lean = float(r.uniform(-0.45, 0.45))
        n = int(r.integers(3, 7))
        for i in range(n):
            px, py = int(round(x + lean * i)), h - 1 - i
            if 0 <= px < w and 0 <= py < h:
                a[py, px] = (*(light if i == n - 1 else (mid if i > n * 0.4 else dark)), 255)
    return Image.fromarray(a, 'RGBA')
