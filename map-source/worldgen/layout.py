"""永安的地圖配置：河岸、道路、步道、茶園都照真實地理（geo.py），聚落裡的房子再用手排。

一格 = 16 美術像素 = 遊戲裡 32 px = 玩家一步。y 從地圖最上面算起（OY = 0）。
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt as edt, binary_dilation, gaussian_filter
import geo

W, H, OY = geo.W, geo.H, 0
rng = np.random.default_rng(20261125)


def value_noise(w, h, scale, seed):
    r = np.random.default_rng(seed)
    gw, gh = int(w / scale) + 3, int(h / scale) + 3
    g = r.random((gh, gw))
    ys, xs = np.mgrid[0:h, 0:w] / scale
    x0, y0 = xs.astype(int), ys.astype(int)
    fx, fy = xs - x0, ys - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = g[y0, x0], g[y0, x0 + 1]
    c, d = g[y0 + 1, x0], g[y0 + 1, x0 + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(w, h, seed, scales=(24, 12, 6)):
    n = sum(value_noise(w, h, s, seed + i) * (0.55 ** i) for i, s in enumerate(scales))
    return n / sum(0.55 ** i for i in range(len(scales)))


N1 = fbm(W, H, 11)
N2 = fbm(W, H, 23, (16, 8, 4))
YY, XX = np.mgrid[0:H, 0:W]
YYd = YY


def rect(x0, y0, x1, y1):
    m = np.zeros((H, W), bool)
    m[max(0, int(y0)):min(H, int(y1) + 1), max(0, int(x0)):min(W, int(x1) + 1)] = True
    return m


def disk(cx, cy, rx, ry=None):
    ry = ry or rx
    return ((XX - cx) / rx) ** 2 + ((YY - cy) / ry) ** 2 <= 1.0


def polygon(points, k=4):
    im = Image.new('L', (W * k, H * k))
    ImageDraw.Draw(im).polygon([((x + 0.5) * k, (y + 0.5) * k) for x, y in points], fill=255)
    return np.asarray(im, float).reshape(H, k, W, k).mean(axis=(1, 3)) > 127


def polyline(points, width):
    """Mask of a thick polyline (width in tiles)."""
    m = np.zeros((H, W), bool)
    r = width / 2.0
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
        for t in np.linspace(0, 1, n):
            cx, cy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            xa, xb, ya, yb = int(max(0, cx - r - 1)), int(cx + r + 2), int(max(0, cy - r - 1)), int(cy + r + 2)
            if xb <= 0 or yb <= 0 or xa >= W or ya >= H:
                continue
            m[ya:yb, xa:xb] |= ((XX[ya:yb, xa:xb] - cx) ** 2 + (YY[ya:yb, xa:xb] - cy) ** 2) <= r * r
    return m


def smooth(mask, it=2):
    m = mask.copy()
    for _ in range(it):
        p = np.pad(m, 1, mode='edge').astype(int)
        s = sum(p[1 + dy:H + 1 + dy, 1 + dx:W + 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1))
        m = s >= 5
    return m


def curve(points, it=2):
    """Chaikin 削角：髮夾彎變圓，但兩端不動"""
    p = [tuple(map(float, q)) for q in points]
    for _ in range(it):
        q = [p[0]]
        for (x0, y0), (x1, y1) in zip(p, p[1:]):
            q += [(x0 * .75 + x1 * .25, y0 * .75 + y1 * .25), (x0 * .25 + x1 * .75, y0 * .25 + y1 * .75)]
        q.append(p[-1])
        p = q
    return p


P = geo.P

# ------------------------------------------------------------------ 地形高度
Z = geo.dem()

# ------------------------------------------------------------------ 翡翠水庫：岸線多邊形（畫在 1/4 格的精度，再給 ground.py 畫成像素）
WATER_POLY = geo.warp(curve(geo.WATER, 2), 1.0)      # OSM 的點很疏，先削角，河灣才圓
lake = polygon(WATER_POLY)
lake = smooth(lake, 1)
dist_shore = edt(lake)
dist_water = edt(~lake)
river = np.zeros((H, W), bool)            # 沒有「另一條河」了，水庫本身就是北勢溪
pond = np.zeros((H, W), bool)
soil = np.zeros((H, W), bool)

# 失落的村莊：直潭前面這一灣水底下
SUNKEN_ZONE = (disk(155, 108, 11, 11) | disk(163, 118, 13, 11) | disk(178, 125, 11, 8) | disk(187, 127, 7, 8)) & lake
deep = (dist_shore > 3.5 + 2 * N2) & ~SUNKEN_ZONE
# 土虱頭（地圖上叫神龜島）：大彎裡面那個圓圓的山頭
TURTLE_FOCUS = (141, 121)

# ------------------------------------------------------------------ 路（都先照真實走向，再在聚落旁邊微調讓房子放得下）
HIGHWAY = curve(geo.warp(geo.HIGHWAY, 99), 2)
TUTAN_RD = curve(P('93.6,30.5 94,32.5 92.6,34.6 86,33.8 80,31.2 77.4,31.6 77,36.5 74.5,39 68.6,39.4 69.4,43.6 70,45 64.6,51 66.6,54.5 62.6,57.5 61.6,61 61,67.5 63.6,71.4 66.4,68 69,59.4 72,57.6 75.4,60.6 74.8,62.6 71.6,68 71,72 69.2,76 68.6,81 68,88 69,95 71.2,103 75,104.4 77,107 74.8,113 75.4,117.5'), 2)
TUTAN_LN = curve(P('75.4,117.5 77.6,121 82.4,122.2 84.2,124.4 88,120.2 90.4,119 95,121.6 100,126.2 107,126.6 107.6,125 102.6,122 99,118 101.6,115.6 106,114.4 105.2,106 109.4,104 113.8,94.6 117,91 120,86.8 123,89.4 129,83.6 136,84.4 141,86.4 145,90 150,91 160,91'), 2)
ZHITAN_LN = curve(P('160,91 164.4,88 168,85.4 173,84 179,83.2 183.4,81.6 183.4,78.8 179,77.3 174,78 169.6,78.4 163,74.4 160,71.6 159,66 162.4,63.6 168,60.8 176,59 185,58.4 192,58.6 194,56.2 191.6,53.4 184,53.2 175,53.6 170.6,51.4 172.4,48.6 179,47.8 186,48.6 191,47.2 195.4,44.8 201,45 205,41.4 208,42.4 211.6,39.6 213,37.4'), 2)
GANJIAO_LN = curve(P('159,66 152.4,65 149,67.2 143,68.4'), 1)
LOST_LN = curve(P('160,91 164.6,92 169,94.8 172.6,97.8 178,99 194,99 200,98 206,95.6 213,95 218.6,96 221,99.6 221,107 219,112 217,119 219,126 224,131 229,133'), 2)
BAGUA_LN = curve(geo.warp(geo.ROADS['bagua_ln'], 99), 2)
VIEW_LN = curve(P('68.6,92.6 66.4,91.6 65.6,95.4 64,97.6'), 2)
TRAIL = curve(P('99.6,126.4 100,131 97.8,136 100,140.6 102.6,145 108,149.4 114,153.6 121,156.8 128.3,157.8 132,161'), 2)
OLD_TRAIL = curve(P('208,10 210.6,11.6 211.6,9.4 211.4,6.4 212.2,2.4 210.8,0.4 210,-2'), 2)
CREEK = curve(geo.warp(geo.CREEK, 99)[:13] + P('182.4,42 178,44.4 171,45.2 163,48.6 157.4,53 155.4,58 156.4,61.4 159,63 162,66.6 166,66 171,63.8 178,62.8 186,63 192,62 198,62.6 206,61.6 214,63.6 221,69 225,79 225.4,93 224.6,104 224.4,120 222.8,127 222.6,133 219.4,138'), 1)

road = polyline(HIGHWAY, 3.3)
LANES = [(TUTAN_RD, 2.5), (TUTAN_LN, 2.5), (ZHITAN_LN, 2.5), (GANJIAO_LN, 2.3), (LOST_LN, 2.5), (BAGUA_LN, 2.4), (VIEW_LN, 2.2)]
lane = np.zeros((H, W), bool)
for pts, wd in LANES:
    lane |= polyline(pts, wd + 0.15)
# 路旁的小空地：觀景臺、停車彎
PULLOFFS = [(76.8, 67.2, 4.4, 3.6), (59.4, 99.6, 4.8, 3.8), (96, 33.6, 4.0, 2.8), (211.5, 16.6, 3.0, 3.2)]
pulloff = np.any([disk(*c) for c in PULLOFFS], axis=0)

# ------------------------------------------------------------------ 土路與步道
PATH_LINES = []
paths = np.zeros((H, W), bool)


def _line(points, width, amp=0.3, seed=0):
    global paths
    from paint import wiggle
    PATH_LINES.append((wiggle(points, 3.0, amp, seed), width))
    paths |= polyline(points, max(2.3, width + 0.3))


_line(TRAIL, 1.9, 0.25, 8)
_line(OLD_TRAIL, 1.8, 0.2, 9)
_line([(163.4, 93), (163, 96.4)], 1.8, 0.2, 10)                        # 直潭：下到水邊
_line([(183.2, 99.8), (183.2, 109.6)], 1.8, 0.1, 11)                    # 牆的左邊走下去
_line([(183.2, 109.6), (178, 109.8), (174.5, 110.4), (174.5, 111.5)], 1.8, 0.1, 27)   # 到棧橋
_line([(183.2, 109.8), (190, 110.6), (204, 110.8), (212, 110.6), (219, 111.4)], 1.8, 0.15, 28)   # 牆的前面，接到茶莊
_line([(184, 110.6), (184.4, 113.6), (188, 117.6), (194, 123), (201, 127)], 1.8, 0.3, 12)   # 直潭河岸小路
_line([(194.6, 111), (194.8, 116), (193.6, 122)], 1.8, 0.25, 13)              # 橘子園
_line([(182.2, 95.4), (182.2, 98.6)], 2.4, 0.0, 29)                    # 學校門口的石階（兩邊是馬賽克擋土牆）
_line([(196.4, 98), (196.4, 90), (197.4, 86)], 2.2, 0.05, 20)          # 茶山步道：從學校旁邊的石階上去
_line([(197.4, 86), (197.8, 78), (198.4, 71.6)], 1.9, 0.2, 21)         # 往觀景木棧台
_line([(198.4, 72), (203, 70.4), (207.4, 70.2)], 1.7, 0.2, 22)
_line([(197.4, 85.6), (192.6, 84.2), (190.4, 80), (190.6, 75.4)], 1.7, 0.2, 23)   # 左邊的茶梯田裡
_line([(197.4, 86), (203, 86.4), (209, 86.2)], 1.9, 0.15, 24)          # 老厝門口
_line([(104, 121.8), (105, 119.6)], 1.6, 0.1, 14)
_line([(50.5, 123.6), (50.6, 121.4)], 2.2, 0.1, 15)                    # 茶農老厝門口
_line([(41.5, 123.8), (40.8, 130), (43.4, 136), (40.3, 141.6)], 1.8, 0.3, 16)   # 往下穿過茶園
_line([(42.7, 123), (43.2, 116), (44.8, 110), (46.6, 105.6)], 1.8, 0.25, 17)     # 往上到茶園頂
_line([(28, 131), (27.4, 127), (24.6, 124.4)], 1.7, 0.2, 18)           # 西邊的小茶園
_line([(75.2, 78), (72, 78.4), (70, 77.6)], 1.7, 0.1, 19)              # 土虱頭旁的小茶園
CLEARINGS = [(99.4, 129.4, 2.6, 2.2), (100, 139.6, 2.6, 2.0), (108.4, 149.4, 2.8, 2.0), (121.4, 156, 2.8, 2.0), (131, 160, 3.4, 2.6),
             (104.4, 146.6, 2.2, 1.7), (115, 153.6, 2.2, 1.8), (22, 134, 3.4, 2.2), (46.8, 105.2, 3.0, 2.2), (40.6, 141.2, 2.4, 1.8),
             (24.4, 124, 2.2, 1.6), (211.4, 8, 2.2, 1.8), (175, 75.6, 8, 1.8), (199, 85.6, 4.6, 2.6), (198.4, 71.6, 3.2, 1.8), (207.6, 70.2, 2.2, 1.6), (190.6, 75.4, 2.0, 1.6), (145, 68, 5, 2.4)]
clearings = np.zeros((H, W), bool)
for c in CLEARINGS:
    clearings |= disk(*c)
clearings &= ~lake

plaza = rect(152, 81, 161, 89)            # 直潭福德宮前埕
PLAZA2 = rect(101, 109, 105, 112)          # 塗潭福德宮
PLAZA3 = rect(141, 65, 148, 68)           # 柑腳坑護安宮
PLAZA4 = rect(112, 86, 118, 89)           # 塗潭勝安宮
plaza |= PLAZA2 | PLAZA3 | PLAZA4
school_yard = rect(171, 93, 193, 95)       # 直潭照原本的手繪地圖排：學校在左上，牆在下面中間，茶莊在右下，茶山在右上
beach = np.zeros((H, W), bool)
beach |= (disk(163, 97.4, 6, 3.0) | disk(175, 111.4, 5, 2.6) | disk(190, 121, 8, 5)) & (dist_water < 5)
beach &= ~lake

# 橋腳溪
stream = polyline(CREEK, 1.5) & ~lake
BRIDGES = []

# 棧橋（水位計、清明節的接駁船）
PIER_X0, PIER_X1, PIER_Y0, PIER_Y1 = 174, 175, 111, 122
# 塗潭南口的竹筏碼頭
RAFT_X0, RAFT_X1, RAFT_Y = 131, 137, 161

# ------------------------------------------------------------------ 茶園
TEA_POLYS = [geo.warp(q, 1.0) for q in geo.TEA[:-1]]
# 茶農老厝的前埕挖開；茶園裡的小路也留出來
FARMYARD = rect(42, 115, 58, 122)
tea = np.zeros((H, W), bool)
for q in TEA_POLYS:
    tea |= polygon(q)
tea = smooth(binary_dilation(tea, iterations=1), 2)
tea |= disk(37, 116, 6.5, 8) | disk(39.6, 133.5, 7, 9) | disk(51, 127.4, 8, 3.4)      # 八卦茶園：把零碎的幾塊連成一整片
tea &= ~(lane | binary_dilation(paths, iterations=1) & paths | FARMYARD | lake | clearings)
tea &= ~binary_dilation(lane, iterations=1) & (dist_water > 2.5)

# 直潭的茶山：學校右上方的梯田（原本的手繪地圖這樣排，衛星影像上這一帶也真的是茶園），中間夾著茶農老厝
TERRACE_CENTER = (202, 60)
terrace = polygon(P('186.6,72 189,69 195,68 195.4,80 194.8,90.5 193.6,90 192.4,85.6 186.4,84'))
terrace |= polygon(P('214.6,72 218,73 222.4,80 222.6,92 216,93 200,95.4 199,90 200,88.8 213,88.4 214.6,82'))
terrace |= rect(206, 98, 217, 101)          # 茶莊上面那一小片
terrace |= rect(171, 103, 175, 107)         # 水塔旁邊的小茶園
terrace = smooth(terrace, 1)
terrace &= ~(binary_dilation(lane, iterations=1) | binary_dilation(paths, iterations=1) | clearings | lake | (dist_water < 2))

# ------------------------------------------------------------------ 開闊地（聚落）。其他全部是樹林
open_land = np.zeros((H, W), bool)
open_land |= polygon(P('143,87 151,80 162,80 164,84 169,87 193,87 196,95 222,93 223,110 223,132 212,137 200,133 196,128 184,117 176,112 168,104 158,97 145,94'))
open_land |= polygon(P('186,70 194,66.6 209,67 216,71 223,79 223,93 206,95 198,97 194,97 193,92 186,90'))      # 茶山
open_land |= polygon(P('96,113 108,103 110,106 108,116 111,122 108,128 98,128 94,124'))    # 塗潭
open_land |= polygon(P('60,106 74,105 81,108 81,122 74,121 60,117'))                       # 永安茶棧這個岔路口
open_land |= terrace | FARMYARD | rect(167, 69, 182, 77) | rect(140, 61, 151, 69)
open_land |= binary_dilation(tea, iterations=1)
open_land |= pulloff | clearings | plaza | school_yard | beach
way = road | lane | paths | pulloff | plaza | school_yard | clearings
way &= ~lake
open_land |= binary_dilation(way, iterations=1)
open_land &= ~lake
paths &= ~lake
lane &= ~lake
forest = ~open_land & ~lake & ~stream

# ------------------------------------------------------------------ 山的光影：太陽在左上，照真實高度算
def hillshade(scale=1.0):
    z = gaussian_filter(Z, 0.8)
    gy, gx = np.gradient(z)
    # 地圖在 y 方向有放大縮小，先換回每格 16.9 公尺左右的坡度
    nx, ny = -gx / 16.9 * 1.25 * scale, -gy / 16.9 * 1.25 * scale
    nz = 1.0 / np.sqrt(nx ** 2 + ny ** 2 + 1)
    lx, ly, lz = -0.52, -0.60, 0.61
    s = (nx * nz) * lx + (ny * nz) * ly + nz * lz
    return s / lz                      # 平地 = 1


SHADE = hillshade(1.35)
flat = gaussian_filter((open_land | lake).astype(float), 2.0)      # 聚落和水面淡一點
SHADE = 1 + (SHADE - 1) * (1 - 0.72 * np.clip(flat, 0, 1))
SHADE = np.where(SHADE < 1, 1 - 0.50 * np.clip((1 - SHADE) / 1.15, 0, 1) ** 0.9, 1 + 0.17 * np.clip((SHADE - 1) / 0.5, 0, 1))   # 不要黑成一片
SHADE = gaussian_filter(SHADE, 0.7)
