"""永安國小坡道的馬賽克牆：灰色洗石子擋土牆，五塊馬賽克用彩色的線串起來。
題材（兩隻烏龜、校舍、水庫地圖、一枝植物、茶園、茶山與茶壺）照遊客照片裡看得到的內容；
構圖是重新畫的，不是照抄原作。水庫那一塊直接用這張地圖自己的岸線。
畫在世界解析度（1 格 = 32 px）。"""
import os
import math
import numpy as np
from PIL import Image, ImageDraw
import tiles as TL

OUTDIR = os.path.join(TL.HERE, 'oldprops')
S = 6                                   # 馬賽克先畫大再縮小
BLUE, YELLOW, PINK, GREEN = (74, 158, 210), (238, 186, 62), (214, 108, 128), (44, 116, 78)
WALL_H = 78


def tessera(big, w, h, seed, cell=3, grout=0.80):
    """把畫好的大圖變成一小塊一小塊的馬賽克：每塊取一個顏色、深淺有一點跳動"""
    r = np.random.default_rng(seed)
    a = np.asarray(big.convert('RGB').resize((w, h), Image.BOX)).astype(np.float32)
    yy, xx = np.mgrid[0:h, 0:w]
    row = yy // cell
    off = np.array([(k * 2) % cell for k in range(h // cell + 2)])[row]
    col = (xx + off) // cell
    tid = row * 1000 + col
    out = a.copy()
    for t in np.unique(tid):
        m = tid == t
        c = a[m]
        med = c[np.argsort(c.sum(1))[len(c) // 2]]        # 取中間那個顏色，邊緣才銳利
        out[m] = (med * 0.62 + c * 0.38) * (1 + r.uniform(-0.085, 0.085))
    line = (yy % cell == cell - 1) | ((xx + off) % cell == cell - 1)
    out[line] *= grout + 0.12
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGB')


def frame(im, seed):
    """外框：一顆一顆深淺不同的方磚"""
    r = np.random.default_rng(seed)
    w, h = im.size
    f = Image.new('RGB', (w + 10, h + 10), (44, 38, 40))
    d = ImageDraw.Draw(f)
    pal = [(128, 98, 72), (92, 74, 64), (182, 150, 106), (72, 66, 70), (150, 92, 70), (108, 104, 98)]
    for x in range(1, w + 9, 4):
        for y in (1, h + 5):
            d.rectangle([x, y, min(x + 2, w + 8), y + 3], fill=pal[r.integers(len(pal))])
    for y in range(5, h + 5, 4):
        for x in (1, w + 5):
            d.rectangle([x, y, x + 3, min(y + 2, h + 4)], fill=pal[r.integers(len(pal))])
    f.paste(im, (5, 5))
    return f


def _canvas(w, h, bg):
    im = Image.new('RGB', (w * S, h * S), bg)
    return im, ImageDraw.Draw(im)


def _p(*pts):
    return [(x * S, y * S) for x, y in pts]


def _turtle(d, cx, cy, k, face, shell, seam, skin, stripe=None, spots=None):
    """側面的烏龜；face=1 頭朝右，-1 朝左"""
    def q(*pts):
        return [((cx + face * x * k) * S, (cy + y * k) * S) for x, y in pts]
    ink = (38, 34, 36)
    for lx in (-8.5, 6.5):                                    # 腳
        d.polygon(q((lx - 2.6, 2), (lx + 2.6, 2), (lx + 3.6, 8.2), (lx - 2.0, 8.2)), fill=skin, outline=ink)
    d.polygon(q((-13, 3.4), (-17, 5.6), (-12, 5.8)), fill=skin, outline=ink)     # 尾巴
    d.polygon(q((9, 3.5), (14.4, -5.2), (17.4, -7.2), (20.8, -6.2), (21.2, -3.4), (18.4, -1.6), (14, 5)), fill=skin, outline=ink)   # 脖子和頭
    if stripe:
        d.line(q((12.6, 1.4), (17.0, -4.4), (19.6, -3.6)), fill=stripe, width=int(1.7 * k * S), joint='curve')
    ex, ey = q((18.6, -5.0))[0]
    d.ellipse([ex - .9 * S, ey - .9 * S, ex + .9 * S, ey + .9 * S], fill=ink)
    dome = [(-14, 4)] + [(-14 * math.cos(t), 4 - 12.4 * math.sin(t)) for t in np.linspace(0, math.pi, 22)] + [(14, 4), (11, 6), (-11, 6)]
    d.polygon(q(*dome), fill=shell, outline=ink)
    lw = max(1, int(.95 * k * S))
    d.line(q((-13.4, 1.6), (13.4, 1.6)), fill=seam, width=lw)
    for a, b in (((-5.4, 1.6), (-3.8, -4.6)), ((5.4, 1.6), (3.8, -4.6)), ((-3.8, -4.6), (3.8, -4.6)), ((-3.8, -4.6), (-6.2, -7)), ((3.8, -4.6), (6.2, -7)),
                 ((-9.6, 1.6), (-10, 5.4)), ((-3.2, 1.6), (-3.4, 5.8)), ((3.2, 1.6), (3.4, 5.8)), ((9.6, 1.6), (10, 5.4))):
        d.line(q(a, b), fill=seam, width=lw)
    for x, y in (spots or []):
        sx, sy = q((x, y))[0]
        d.ellipse([sx - 1.5 * k * S, sy - 1.2 * k * S, sx + 1.5 * k * S, sy + 1.2 * k * S], fill=(212, 128, 82))


def panel_turtles(w=68, h=46):
    im, d = _canvas(w, h, (172, 98, 66))
    d.polygon(_p((0, 0), (26, 0), (20, 14), (0, 18)), fill=(108, 146, 92))
    d.polygon(_p((68, 16), (54, 24), (58, 46), (68, 46)), fill=(108, 146, 92))
    d.polygon(_p((0, 36), (16, 33), (24, 46), (0, 46)), fill=(126, 160, 100))
    for a in (((26, 0), (20, 14), (0, 18)), ((68, 16), (54, 24), (58, 46)), ((0, 36), (16, 33), (24, 46))):
        d.line(_p(*a), fill=(228, 220, 200), width=2 * S, joint='curve')
    _turtle(d, 23, 14, 1.0, 1, (112, 108, 112), (58, 54, 60), (222, 192, 150), stripe=(242, 206, 74), spots=((-8, -2), (0, -1.4), (8, -2)))
    _turtle(d, 43, 34, 1.0, -1, (52, 50, 58), (220, 196, 150), (222, 192, 150))
    return frame(tessera(im, w, h, 3, cell=3, grout=.86), 5)


def panel_school(w=58, h=44):
    im, d = _canvas(w, h, (164, 208, 222))
    d.ellipse([-14 * S, 2 * S, 66 * S, 40 * S], fill=(92, 142, 92))                 # 後面的山
    d.polygon(_p((6, 13), (54, 13), (56, 17), (4, 17)), fill=(148, 158, 164))      # 屋頂
    d.rectangle([6 * S, 17 * S, 54 * S, 34 * S], fill=(236, 214, 200))
    for x in range(9, 52, 9):
        d.rectangle([x * S, 19 * S, (x + 6) * S, 23.6 * S], fill=(74, 118, 158))
        d.rectangle([x * S, 27 * S, (x + 6) * S, 34 * S], fill=(96, 76, 80))
    d.rectangle([6 * S, 24.6 * S, 54 * S, 26 * S], fill=(196, 126, 112))
    d.rectangle([0, 34 * S, w * S, h * S], fill=(216, 190, 146))
    d.polygon(_p((24, 34), (34, 34), (40, 44), (18, 44)), fill=(190, 160, 122))
    d.rectangle([3.2 * S, 18 * S, 6 * S, 36 * S], fill=(112, 78, 58))               # 大樹
    for x, y, rr in ((4, 12, 9), (11, 9, 7), (0, 19, 7)):
        d.ellipse([(x - rr) * S, (y - rr) * S, (x + rr) * S, (y + rr) * S], fill=(56, 116, 74))
    d.line(_p((46, 6), (46, 34)), fill=(240, 240, 236), width=S)
    d.polygon(_p((46.6, 6), (53, 7.4), (46.6, 11)), fill=(208, 84, 72))
    return frame(tessera(im, w, h, 8, cell=3, grout=.88), 9)


def panel_reservoir(water, w=60, h=38):
    """這張遊戲地圖自己的水庫岸線，縮成一塊馬賽克"""
    y0, y1 = 84, 168
    x1 = water.shape[1]
    x0 = max(0, x1 - int((y1 - y0) * w / h))
    m = Image.fromarray((water[y0:y1, x0:x1] * 255).astype(np.uint8)).resize((w * S, h * S), Image.BICUBIC)
    a = np.asarray(m).astype(np.float32) / 255
    yy, xx = np.mgrid[0:h * S, 0:w * S]
    land = np.stack([118 + 26 * np.sin(xx / 61 + yy / 47), 156 + 22 * np.sin(xx / 53 - yy / 71), 96 + 16 * np.sin(yy / 39)], -1)
    out = land.copy()
    out[a > .34] = (44, 78, 158)
    out[a > .58] = (86, 142, 214)
    im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGB')
    d = ImageDraw.Draw(im)
    d.line(_p((0, 8), (9, 5), (18, 7), (27, 3), (36, 6), (46, 4), (60, 9)), fill=(226, 138, 62), width=int(1.6 * S), joint='curve')    # 北宜公路
    return frame(tessera(im, w, h, 13, cell=3, grout=.90), 13)


def panel_plant(w=48, h=38):
    im, d = _canvas(w, h, (232, 222, 200))
    r = np.random.default_rng(21)
    for _ in range(26):                                                               # 碎瓷磚的底
        x, y = r.uniform(0, w), r.uniform(0, h)
        c = int(r.integers(-14, 10))
        d.regular_polygon((x * S, y * S, 5 * S), 5, rotation=int(r.integers(0, 72)), fill=(232 + c, 222 + c, 200 + c))
    d.line(_p((14, 38), (20, 26), (24, 17), (28, 7)), fill=(108, 78, 66), width=int(2.4 * S), joint='curve')
    d.line(_p((21, 25), (33, 19)), fill=(108, 78, 66), width=int(1.8 * S))
    d.line(_p((19, 28), (9, 21)), fill=(108, 78, 66), width=int(1.6 * S))

    def leaf(x, y, ang, L, col):
        c, s = math.cos(ang), math.sin(ang)
        pts = [(0, 0), (L * .35, -L * .24), (L * .75, -L * .18), (L, 0), (L * .75, L * .18), (L * .35, L * .24)]
        d.polygon([((x + px * c - py * s) * S, (y + px * s + py * c) * S) for px, py in pts], fill=col)
        d.line([(x * S, y * S), ((x + L * c * .9) * S, (y + L * s * .9) * S)], fill=tuple(int(v * .76) for v in col), width=max(1, S // 2))
    g1, g2, pu = (70, 130, 88), (108, 160, 96), (160, 84, 136)
    for x, y, a, L, c in ((28, 8, -1.9, 9, pu), (28, 8, -.7, 11, g2), (28, 8, -2.9, 10, g1), (24, 17, -2.8, 11, g2), (25, 15, .1, 9, g1), (33, 19, -.5, 11, pu),
                          (33, 19, .45, 11, g1), (32, 19, -1.4, 8, g2), (9, 21, -2.4, 9, pu), (9, 21, 2.7, 8, g1), (10, 22, -1.2, 8, g2), (17, 31, .3, 10, g1)):
        leaf(x, y, a, L, c)
    return frame(tessera(im, w, h, 17, cell=3, grout=.90), 17)


def panel_tea(w=56, h=38):
    im, d = _canvas(w, h, (120, 170, 206))
    d.polygon(_p((0, 14), (12, 6), (24, 11), (38, 4), (56, 12), (56, 20), (0, 20)), fill=(60, 96, 108))
    d.rectangle([0, 15 * S, w * S, h * S], fill=(74, 118, 66))
    for k in range(7):                                                               # 一排一排的茶樹
        y = 16 + k * 3.6 + k * k * .12
        pts = [(x, y + 1.8 * math.sin(x / 11 + k * .7)) for x in np.linspace(-2, w + 2, 30)]
        d.line([(x * S, (yy + 1.6) * S) for x, yy in pts], fill=(48, 78, 54), width=int(1.5 * S))
        d.line([(x * S, yy * S) for x, yy in pts], fill=(124, 170, 84) if k % 2 else (150, 188, 92), width=int(1.8 * S))
    d.polygon(_p((36, 24), (45, 24), (43.4, 33), (37.6, 33)), fill=(178, 120, 70))      # 茶簍
    d.ellipse([35.4 * S, 21.6 * S, 45.6 * S, 26 * S], fill=(122, 172, 82), outline=(96, 62, 44), width=S)
    return frame(tessera(im, w, h, 23, cell=3, grout=.88), 23)


# ------------------------------------------------------------------ 牆面
def _wall(w, seed, ledge_from=None):
    """洗石子牆：上面一條淺色壓頂，每隔一段有伸縮縫；ledge_from 之後下半截往前凸一階"""
    r = np.random.default_rng(seed)
    gh, gw = WALL_H // 2, w // 2
    n = r.random((gh, gw))
    a = np.full((gh, gw, 3), (158, 156, 152), np.float32)
    a *= (0.98 + 0.05 * np.sin(np.arange(gw) / 23.0 + seed))[None, :, None]
    a[n < .20] = (134, 132, 130)
    a[n > .84] = (182, 180, 174)
    a[n > .97] = (204, 200, 192)
    a[n < .035] = (106, 104, 106)
    a *= np.linspace(1.03, .90, gh)[:, None, None]
    a = np.repeat(np.repeat(a, 2, 0), 2, 1)
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGB').convert('RGBA')
    d = ImageDraw.Draw(im)
    for x in range(86 if seed % 2 else 104, w - 20, 106):
        d.line([x, 6, x, WALL_H - 1], fill=(112, 110, 110, 255), width=2)
    return im, d


def _curve(d, pts, col, width=5):
    p = np.asarray(pts, float)
    for _ in range(3):
        q = np.empty((len(p) * 2 - 2, 2))
        q[0::2] = p[:-1] * .75 + p[1:] * .25
        q[1::2] = p[:-1] * .25 + p[1:] * .75
        p = np.vstack([p[:1], q, p[-1:]])
    dark = tuple(int(c * .86) for c in col)
    d.line([(x, y + 1) for x, y in p], fill=dark + (255,), width=width, joint='curve')
    d.line([tuple(v) for v in p], fill=col + (255,), width=width, joint='curve')


def _finish(im, d, w, ledge_from=None):
    if ledge_from is not None:                                    # 凸出來的那一階：上緣受光、下面一道影子
        y = 53
        d.rectangle([ledge_from, y - 1, w - 1, y + 2], fill=(226, 224, 216, 255))
        d.line([ledge_from, y + 3, w - 1, y + 3], fill=(116, 114, 114, 255))
        d.line([ledge_from, y, ledge_from, WALL_H - 1], fill=(116, 114, 114, 255), width=2)
    d.rectangle([0, 0, w - 1, 5], fill=(214, 212, 204, 255))      # 壓頂
    d.line([0, 0, w - 1, 0], fill=(240, 238, 230, 255))
    d.line([0, 6, w - 1, 6], fill=(112, 110, 112, 255))
    d.rectangle([0, 0, w - 1, WALL_H - 1], outline=(70, 66, 70, 255))
    d.rectangle([1, WALL_H - 4, w - 2, WALL_H - 2], fill=(104, 104, 98, 255))
    r = np.random.default_rng(w)
    for x in range(4, w - 6, 7):                                  # 牆腳的草
        if r.random() < .55:
            g = [(74, 142, 74, 255), (96, 164, 80, 255), (56, 118, 70, 255)][r.integers(3)]
            hh = int(r.integers(3, 8))
            d.line([x, WALL_H - 1, x - 1, WALL_H - hh], fill=g, width=2)
            d.line([x + 2, WALL_H - 1, x + 4, WALL_H - hh + 1], fill=g, width=2)


def _save(im, name):
    p = os.path.join(OUTDIR, name + '.png')
    im.save(p)
    return p


def wall_left(w=268):
    """石階左邊：兩隻烏龜、藍色的水、校舍"""
    im, d = _wall(w, 1)
    _curve(d, [(10, 6), (16, 40), (52, 70), (104, 68), (128, 52)], BLUE)
    _curve(d, [(120, 50), (122, 24), (146, 16), (176, 22)], BLUE)
    _curve(d, [(128, 52), (146, 40), (166, 46), (182, 40)], BLUE)
    d.ellipse([112, 36, 142, 66], fill=BLUE + (255,))
    _curve(d, [(236, 34), (248, 24), (267, 20)], YELLOW)
    im.paste(panel_turtles(), (26, 13))
    im.paste(panel_school(), (172, 13))
    _finish(im, d, w)
    return _save(im, 'mosaic_wall_left')


def wall_right(water, w=320):
    """石階右邊：水庫地圖、植物、茶園；下面那一階畫著茶山、茶葉和茶壺"""
    im, d = _wall(w, 2)
    _curve(d, [(0, 20), (10, 18), (20, 24)], YELLOW)
    _curve(d, [(70, 8), (104, 30), (122, 46), (152, 44)], PINK)
    _curve(d, [(150, 8), (168, 34), (178, 48)], PINK)
    d.ellipse([172, 14, 196, 38], fill=PINK + (255,))
    for a in ((176, 26, 183, 18), (185, 34, 192, 25)):
        d.line(a, fill=(248, 232, 228, 255), width=3)
    _curve(d, [(204, 8), (210, 34), (232, 49), (319, 49)], BLUE)
    d.ellipse([288, 11, 316, 39], fill=GREEN + (255,))
    d.polygon([(294, 32), (294, 24), (300, 17), (310, 16), (309, 26), (303, 32)], fill=(224, 236, 206, 255))       # 一片茶葉
    d.line([292, 35, 306, 20], fill=GREEN + (255,), width=2)
    im.paste(panel_reservoir(water, 58, 33), (14, 9))
    im.paste(panel_plant(44, 33), (112, 9))
    im.paste(panel_tea(50, 33), (222, 9))
    _finish(im, d, w, 86)
    # 下面那一階的彩繪
    for k, c in enumerate(((94, 160, 72), (150, 190, 70), (70, 134, 70), (176, 204, 84))):
        d.chord([104 + k * 7, 57 + k * 4, 190 - k * 6, 95 - k * 3], 180, 360, fill=c + (255,))
    d.line([(154, 57), (149, 64), (156, 73)], fill=(140, 122, 112, 255), width=3)
    d.rectangle([108, 66, 116, 73], fill=(196, 62, 48, 255))
    d.polygon([(106, 67), (112, 60), (118, 67)], fill=(120, 40, 40, 255))
    for x, hh in ((196, 11), (204, 15), (212, 17), (221, 13)):
        d.ellipse([x - 4, 74 - hh, x + 4, 75], fill=(206, 210, 84, 255), outline=(150, 166, 60, 255))
        d.polygon([(x - 2, 76 - hh), (x, 71 - hh), (x + 2, 76 - hh)], fill=(206, 210, 84, 255))
        d.line([x, 73, x, 76 - hh], fill=(128, 150, 56, 255))
    _curve(d, [(226, 73), (240, 66), (256, 61), (276, 62)], (58, 122, 204), 7)
    d.polygon([(272, 60), (284, 64), (284, 69)], fill=(214, 134, 58, 255))               # 茶壺
    d.ellipse([280, 58, 304, 75], fill=(214, 134, 58, 255))
    d.arc([298, 59, 312, 72], 270, 100, fill=(196, 116, 50, 255), width=3)
    d.rectangle([289, 56, 295, 59], fill=(168, 96, 44, 255))
    d.line([286, 62, 292, 61], fill=(240, 178, 100, 255), width=2)
    d.rectangle([87, WALL_H - 4, w - 2, WALL_H - 2], fill=(104, 104, 98, 255))
    d.rectangle([0, 0, w - 1, WALL_H - 1], outline=(70, 66, 70, 255))
    return _save(im, 'mosaic_wall_right')


if __name__ == '__main__':
    import layout as L
    a, b = Image.open(wall_left()), Image.open(wall_right(L.lake))
    s = Image.new('RGB', (600, 90), (96, 150, 84))
    s.paste(a, (4, 6), a)
    s.paste(b, (268, 6), b)
    s.resize((1800, 270), Image.NEAREST).save('/tmp/mosaic.png')
