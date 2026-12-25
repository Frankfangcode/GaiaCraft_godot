"""World layout for 水底寮的約定 — tile grid (16 art px per tile, 32 world px in game)."""
import numpy as np

W, H0, OY = 160, 120, 20   # OY rows added on top for the river (world y < 0)
H = H0 + OY
rng = np.random.default_rng(20261125)

# terrain codes
GRASS, WATER, SAND, DIRT, PLAZA, ROAD, SOIL, PIER = 0, 1, 2, 3, 4, 5, 6, 7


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


N1 = np.vstack([fbm(W, OY, 111), fbm(W, H0, 11)])
N2 = np.vstack([fbm(W, OY, 123, (16, 8, 4)), fbm(W, H0, 23, (16, 8, 4))])
YY, XX = np.mgrid[0:H, 0:W]
YYd = YY - OY   # design rows: 0 = old top edge, negative = river band


def rect(x0, y0, x1, y1):
    m = np.zeros((H, W), bool)
    m[max(0, y0 + OY):min(H, y1 + OY + 1), max(0, x0):min(W, x1 + 1)] = True
    return m


def disk(cx, cy, rx, ry=None):
    ry = ry or rx
    return ((XX - cx) / rx) ** 2 + ((YYd - cy) / ry) ** 2 <= 1.0


def polyline(points, width):
    """Mask of a thick polyline (width in tiles)."""
    m = np.zeros((H, W), bool)
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
        for t in np.linspace(0, 1, n):
            cx, cy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            m |= ((XX - cx) ** 2 + (YYd - cy) ** 2) <= (width / 2.0) ** 2
    return m


def smooth(mask, it=2):
    """Majority filter to make autotile-friendly shapes (no 1-tile slivers)."""
    m = mask.copy()
    for _ in range(it):
        p = np.pad(m, 1, mode='edge').astype(int)
        s = sum(p[1 + dy:H + 1 + dy, 1 + dx:W + 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1))
        m = s >= 5
    return m


def thicken(mask):
    """Keep only cells covered by a full 2x2 block (blob tiles need >= 2 wide)."""
    m = mask.copy()
    for _ in range(4):
        full = m[:-1, :-1] & m[1:, :-1] & m[:-1, 1:] & m[1:, 1:]
        cov = np.zeros_like(m)
        cov[:-1, :-1] |= full
        cov[1:, :-1] |= full
        cov[:-1, 1:] |= full
        cov[1:, 1:] |= full
        if (cov == m).all():
            break
        m = cov
    return m


# ------------------------------------------------------------------ lake
lake_e = XX > 120 + 16 * (N1 - 0.5) + 6 * np.sin(YYd / 9.0)
lake_s = YYd > 98 + 12 * (N2 - 0.5) + 3 * np.sin(XX / 7.0) - np.clip((XX - 70) * 0.08, 0, 6)
lake_s &= XX > 30 + 6 * (N1 - 0.5)
lake = lake_e | lake_s
# 北邊的河（原型地圖茶山後面那條）：從西邊流進來，在東邊匯入水庫
RIVER_C = -11.5 + 2.2 * np.sin(XX / 13.0) + 1.6 * np.sin(XX / 5.5 + 1.3)
RIVER_HW = 4.6 + 1.2 * np.sin(XX / 21.0 + 0.7) + 1.2 * (N2 - 0.5)
river = np.abs(YYd - RIVER_C) < RIVER_HW
lake |= river
# bay north-east of the main road end so the road ends on a viewpoint
lake |= disk(117, 58, 8, 6)
lake &= ~disk(147, 101, 6, 4)          # island
# 神龜島（舊稱大土虱）：龜身、龜頭、短短的尾巴——從觀景台的望遠鏡看得到
TURTLE_ISLAND = disk(133, 18, 6.2, 3.6) | disk(140.4, 17.2, 2.4, 1.9) | disk(126.6, 19.2, 1.6, 1.2)
TURTLE_FOCUS = (134, 18)
ISLETS = (disk(146, 46, 5.5, 3.2) | disk(151, 49, 3.2, 2.2) | disk(139, 66, 3.4, 5.2) | disk(152, 78, 4.6, 3.0)
          | disk(131, 84, 3.0, 2.2) | disk(154, 26, 3.5, 4.5) | disk(143, 122, 6.0, 3.0) | disk(118, 124, 4.2, 2.6))
lake &= ~(TURTLE_ISLAND | ISLETS)
lake = thicken(smooth(lake, 2))
deep = thicken(smooth(np.array(lake), 1))
# deep water: >= 3 tiles from shore
from scipy.ndimage import distance_transform_edt as edt
dist_shore = edt(lake)
deep = thicken(dist_shore > 3.5 + 2 * N2)
# 湖底的碧山村：這一片水比較淺、比較清，看得到底下的老屋
SUNKEN_ZONE = disk(51, 108, 27, 11)
deep &= ~SUNKEN_ZONE
# the river is too narrow for the deep-water band: keep it one calm colour
deep &= ~(river & ~(lake_e | lake_s))
deep = thicken(deep)

# ------------------------------------------------------------------ tea hill terraces
# Each tier: (x0, x1, y_top, y_ground_bottom). Face = 2 rows under y_ground_bottom.
TIERS = [
    dict(x0=22, x1=68, y0=3, y1=10),    # top: lookout
    dict(x0=16, x1=74, y0=13, y1=19),
    dict(x0=12, x1=78, y0=22, y1=28),
]
TEA_BASE = dict(x0=12, x1=78, y0=31, y1=37)   # ground level tea rows
STAIRS = [(43, 2), (64, 2)]                   # x, width for each face
FACES = [(t['y1'] + 1, t['y1'] + 2, t['x0'], t['x1']) for t in TIERS]

# ------------------------------------------------------------------ roads & paths
ROAD_Y = 50          # 3 rows: 50..52
road = rect(0, ROAD_Y, 108, ROAD_Y + 2)
road |= rect(104, ROAD_Y - 4, 110, ROAD_Y + 2)     # turnaround / viewpoint parking

# visual centre-lines of the footpaths (tile units, design rows): (points, width in tiles).
# The tile mask `paths` below is what gameplay uses (keep trees off, walkable hints);
# ground.py paints these lines as organic dirt tracks.
PATH_LINES = []


def _line(points, width, amp=0.35, seed=0):
    from paint import wiggle
    PATH_LINES.append((wiggle(points, 3.0, amp, seed), width))


paths = np.zeros((H, W), bool)
paths |= rect(42, 31, 45, ROAD_Y - 1)               # lane north to the tea hill
paths |= rect(43, 20, 44, 30)                       # tier walkways at stair column
paths |= rect(43, 11, 44, 21)
paths |= rect(64, 11, 65, 30)
paths |= rect(43, -6, 44, 3)                        # down to the river landing
paths |= rect(36, ROAD_Y + 3, 39, 66)               # lane south past the plaza
paths |= polyline([(38, 66), (40, 74), (44, 82), (48, 88)], 3.2)   # down to the beach
paths |= polyline([(78, 24), (86, 24), (92, 27), (97, 32), (102, 36), (106, 40), (108, 46), (107, ROAD_Y - 1)], 2.6)  # 古道（沿著溪走，不過溪）
paths |= polyline([(10, ROAD_Y + 3), (10, 58), (12, 64)], 2.2)          # little path from the bus stop to the fields
paths |= polyline([(74, ROAD_Y + 3), (76, 62), (72, 74), (66, 86)], 2.4) # east lane to the shore
# small clearings beside the trail / terraces for the eco interactions
for (cx, cy, rx, ry) in [(84, 22, 3, 2), (92, 27, 2.5, 2), (104, 36, 2.5, 2), (106, 44, 2.5, 2),
                         (102.5, 41.5, 2.2, 1.7), (89.5, 29.5, 2.0, 1.6), (88, 21, 2.0, 1.4), (99.5, 37.5, 1.8, 1.4)]:
    paths |= disk(cx, cy, rx, ry)
paths |= rect(92, 39, 93, ROAD_Y - 1)               # lane from the road up to the old tea factory
paths |= rect(84, 39, 93, 40)
paths = thicken(smooth(paths, 1)) & ~lake
_line([(92.5, ROAD_Y - 0.6), (92.5, 40.5), (85, 39.6)], 1.8, 0.30, 11)   # to the old tea factory
_line([(43.5, ROAD_Y - 0.6), (43.5, 31)], 2.6, 0.30, 1)                  # lane north to the tea hill
_line([(43.5, 31), (43.5, 20)], 1.7, 0.0, 2)                            # tier walkways at the stair column
_line([(43.5, 21), (43.5, 11)], 1.7, 0.0, 3)
_line([(64.5, 30), (64.5, 11)], 1.7, 0.0, 4)
_line([(43.5, 3), (43.5, -6)], 1.9, 0.25, 5)                            # down to the river landing
_line([(37.5, ROAD_Y + 2.6), (37.5, 66)], 2.5, 0.35, 6)                 # lane south past the plaza
_line([(37.5, 66), (40, 74), (44, 82), (48, 88)], 2.4, 0.40, 7)         # down to the beach
_line([(78, 24), (86, 24), (92, 27), (97, 32), (102, 36), (106, 40), (108, 46), (107, ROAD_Y - 0.6)], 2.1, 0.40, 8)   # 古道
_line([(10, ROAD_Y + 2.6), (10, 58), (12, 64)], 1.8, 0.30, 9)           # from the bus stop to the fields
_line([(74, ROAD_Y + 2.6), (76, 62), (72, 74), (66, 86)], 2.0, 0.45, 10) # east lane to the shore
clearings = np.zeros((H, W), bool)
for (cx, cy, rx, ry) in [(84, 22, 3, 2), (92, 27, 2.5, 2), (104, 36, 2.5, 2), (106, 44, 2.5, 2),
                         (102.5, 41.5, 2.2, 1.7), # 湖邊的石頭土地公
                         (89.5, 29.5, 2.0, 1.6),  # 古道旁掛鍋子的老樹
                         (88, 21, 2.0, 1.4),      # 姑婆芋
                         (99.5, 37.5, 1.8, 1.4)]: # 筆筒樹
    clearings |= disk(cx, cy, rx, ry)
clearings &= ~lake

plaza = rect(26, 55, 34, 64)       # 土地公廟 前埕
school_yard = rect(52, 40, 75, 48)
beach = (YYd > 87 + 6 * (N1 - 0.5) + 2 * np.sin(XX / 5.0)) & (XX > 26 + 4 * N2) & (XX < 84 - 6 * N1)
beach = thicken(smooth(beach & ~lake | (beach & (dist_shore < 1)), 1))

# tilled soil plots in the village (vegetable gardens)
soil = np.zeros((H, W), bool)

# stream from the mountains into the lake, crossing the 古道 under a bridge
stream = polyline([(87, -8), (88, 0), (90, 8), (93, 16), (96, 24), (99, 30), (104, 33), (112, 34), (122, 34)], 2.4)
stream = thicken(stream)
BRIDGES = [(95, 25, 98, 30)]   # x0,y0,x1,y1 over the stream (walkable)

# pier south into the lake at the beach
PIER_X0, PIER_X1, PIER_Y0, PIER_Y1 = 51, 52, 94, 106

# fish pond in the south meadow (grassy bank, lily pads)
pond = thicken(smooth(disk(86, 70, 6, 4) | disk(90, 72, 4, 3), 1))

# ------------------------------------------------------------------ zones that stay forest
open_land = np.zeros((H, W), bool)
open_land |= rect(0, 36, 112, 80)          # village band
open_land |= rect(10, 0, 80, 39)           # tea hill area
open_land |= rect(14, -7, 76, -1)          # 河岸草地 between the river and the top terrace
open_land |= rect(24, 80, 90, 98)          # south shore meadow
open_land |= rect(79, 28, 95, 42)          # 老茶廠的前埕
open_land |= paths | road
open_land &= ~lake

# forest density field
forest = ~open_land & ~lake & ~stream
