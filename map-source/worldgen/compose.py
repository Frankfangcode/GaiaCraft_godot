"""Compose the full world: ground details, terraces, road, pier, props, shadows, collision.

v2 (完結版)：茶園改成一排排茶叢、聚落換成山村的房子、物件有往右下的影子、
草地有成叢的花草與石頭，並留好支線互動點（站牌、石頭土地公、老茶廠、年代石碑…）的位置。
"""
import json, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import binary_dilation, binary_erosion, gaussian_filter, distance_transform_edt as edt
import tiles as TL
from tiles import img, single, crop, T, Blob, mask_at
import layout as L
import ground as G
import paint as P
import tea as TEA
import props_art as PA

R = np.random.default_rng(42)
W, H = L.W, L.H
PW, PH = W * T, H * T
OY = L.OY   # design rows (layout/put/anchor) are shifted by OY into grid rows
TIERS_G = [dict(t, y0=t['y0'] + OY, y1=t['y1'] + OY) for t in L.TIERS]
TEA_BASE_G = dict(L.TEA_BASE, y0=L.TEA_BASE['y0'] + OY, y1=L.TEA_BASE['y1'] + OY)


def pix(im, colors=48, size=None):
    """Bring a painted / illustrated sprite down to the map's pixel density: resample, limit the
    palette and harden the alpha edge so it sits next to the LimeZu art without looking blurry."""
    im = im.convert('RGBA')
    if size is not None:
        im = im.resize(size, Image.LANCZOS)
    a = np.asarray(im).copy()
    alpha = a[..., 3] > 120
    q = Image.fromarray(a[..., :3]).quantize(colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert('RGB')
    out = np.dstack([np.asarray(q), (alpha * 255).astype(np.uint8)])
    out[~alpha, :3] = 0
    return Image.fromarray(out, 'RGBA')


class Prop:
    __slots__ = ('name', 'im', 'ax', 'ay', 'foot', 'kind', 'fade', 'info', 'tag', 'bake', 'flip', 'wtex',
                 'sway', 'light', 'script', 'vars', 'shadow')

    def __init__(self, name, im, ax, ay, foot, kind, fade, info, tag, flip=False):
        self.name, self.im, self.ax, self.ay, self.foot = name, im, ax, ay, foot
        self.kind, self.fade, self.info, self.tag, self.bake, self.flip = kind, fade, info, tag, False, flip
        self.wtex = None
        self.sway = 0.0
        self.light = None
        self.script = None
        self.vars = {}
        self.shadow = True

    @property
    def rect(self):  # art px
        w, h = self.im.size
        return (self.ax - w // 2, self.ay - h, self.ax - w // 2 + w, self.ay)


class World:
    def __init__(self):
        self.props = []
        self.block = np.zeros((H, W), bool)     # collision (tiles)
        self.reserved = np.zeros((H, W), bool)  # keep trees out
        self.anchors = {}
        self.walk_extra = np.zeros((H, W), bool)  # pier / bridge over water
        self.lights = []                        # night lights: dict(x, y (art px), r, color, kind)

    def put(self, name, tx, ty, foot=None, kind='prop', fade=False, info=None, tag=None, im=None, flip=False,
            block=True, reserve=1, dx=0, dy=0, wtex=None, grid=False, sway=0.0, light=None, script=None,
            vars=None, shadow=True, hires=False):
        """tx: footprint centre in tiles (may be .5), ty: bottom tile row of footprint.
        wtex: a prototype landmark painted at world resolution; by default it is brought down to the
        map's pixel density (half size, limited palette). hires=True keeps it 1:1 (small lettering)."""
        if not grid:
            ty = ty + OY
        keep_hires = None
        if wtex is not None:
            full = img(wtex)
            half = (max(1, full.size[0] // 2), max(1, full.size[1] // 2))
            if hires:
                im = full.resize(half, Image.LANCZOS)
                keep_hires = wtex
            else:
                im = pix(full, 56, half)
        if im is None:
            im = img(name) if TL.os.path.exists(name) else img(single(name))
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        w, h = im.size
        if foot is None:
            foot = (max(1, round(w / T)), max(1, round(h / T * 0.45)))
        ax = int(round(tx * T + T / 2)) + dx
        ay = (ty + 1) * T + dy
        p = Prop(name, im, ax, ay, foot, kind, fade, info, tag, flip)
        p.wtex = keep_hires
        p.sway = sway
        p.script = script
        p.vars = vars or {}
        p.shadow = shadow
        self.props.append(p)
        fw, fh = foot
        x0 = int(math.floor(tx - fw / 2 + 0.5))
        if info or script:
            block = False   # interactive props carry their own Footprint collision (approach edges)
        if block and fw > 0 and fh > 0:
            self.block[max(0, ty - fh + 1):ty + 1, max(0, x0):x0 + fw] = True
        if (info or script) and fw > 0 and fh > 0:
            self.reserved[max(0, ty - fh + 1):ty + 2, max(0, x0 - 1):x0 + fw + 1] = True
        if reserve:
            r0, r1 = ax - w // 2, ax + w // 2
            self.reserved[max(0, (ay - h) // T):ty + 1 + reserve, max(0, r0 // T - reserve):r1 // T + 1 + reserve] = True
        if light:
            lx, ly = light.get('at', (0, -h * 0.6))
            self.lights.append(dict(x=ax + lx, y=ay + ly, r=light.get('r', 56), color=light.get('color', 'warm'),
                                    kind=light.get('kind', 'lamp')))
        return p


WD = World()

# ===================================================================== ground
can, GI = G.render()
water = GI['water']
WPX = GI['wpx']
import sunken as SK
SUNK_BOX, SUNK_FOCUS = SK.draw(can, water, WPX)
DR = ImageDraw.Draw(can)


def stamp(im, x, y):
    can.alpha_composite(im, (int(x), int(y)))


def painted(fn):
    """Run a numpy painting pass on the ground canvas."""
    global can, DR
    rgb = P.to_rgb(can)
    out = fn(rgb)
    can = P.to_img(rgb)
    DR = ImageDraw.Draw(can)
    return out


# ---------------- terraces (tea hill): bottom lip + 2-row rock face
CL = TL.TERR
_STONE_CACHE = {}


def terr(cx, cy):
    """Terrace tiles; the rock face is recoloured to grey stone (石砌駁坎)."""
    t = crop(CL, cx, cy)
    if cy < 45:
        return t
    if (cx, cy) not in _STONE_CACHE:
        a = np.asarray(t).astype(float)
        r, g, b = a[..., 0], a[..., 1], a[..., 2]
        brown = (r > b + 18) & (r > g)
        lum = 0.35 * r + 0.45 * g + 0.2 * b
        for c, k in enumerate((1.05, 1.0, 0.9)):
            ch = a[..., c]
            ch[brown] = ch[brown] * 0.25 + np.clip(lum[brown] * k * 1.08, 0, 255) * 0.75
        _STONE_CACHE[(cx, cy)] = Image.fromarray(a.astype(np.uint8))
    return _STONE_CACHE[(cx, cy)]


TEA_SOIL = [(104, 80, 62), (124, 96, 70), (142, 112, 80), (160, 130, 92)]
LOOKOUT_X0 = 50          # the east end of the top tier is the 觀景台 plaza (no tea rows)

tea_field = np.zeros((H, W), bool)
for t in L.TIERS + [L.TEA_BASE]:
    tea_field |= L.rect(t['x0'] + 1, t['y0'] + 1, t['x1'] - 1, t['y1'] - 1)
tea_field &= ~L.paths
LOOKOUT = L.rect(LOOKOUT_X0, L.TIERS[0]['y0'], L.TIERS[0]['x1'], L.TIERS[0]['y1'])
soil_field = tea_field & ~LOOKOUT
soil_px = P.smooth_mask(L.thicken(soil_field), sigma=3.0, wobble=0.07, seed=90)
soil_px = P.ragged(soil_px, 91, 0.5)
painted(lambda rgb: G.paint_region(rgb, soil_px, TEA_SOIL, 92, speck=0.07, tone_scale=30))

# tea rows: one tile of bushes, one tile of walkway
hedge = np.zeros((H, W), bool)
for t in TIERS_G + [TEA_BASE_G]:
    y = t['y0'] + 1
    while y <= t['y1'] - 1:
        hedge[y, t['x0'] + 2:t['x1'] - 1] = True
        y += 2
for sx, sw in L.STAIRS:
    hedge[:, sx - 1:sx + sw + 1] = False
hedge[:, 41:47] = False
hedge[22 + OY:38 + OY, 11:28] = False   # 茶農老厝 sits here
hedge[TIERS_G[0]['y0']:TIERS_G[0]['y1'] + 1, LOOKOUT_X0:] = False   # 觀景台
RUNS = []
for y in range(H):
    x = 0
    while x < W:
        if hedge[y, x]:
            x1 = x
            while x1 + 1 < W and hedge[y, x1 + 1]:
                x1 += 1
            # break long rows into runs of 5–9 tiles with a one-tile gap to walk through
            a = x
            while a <= x1:
                run = int(R.integers(5, 10))
                b = min(x1, a + run - 1)
                if x1 - b <= 2:
                    b = x1
                if b - a >= 1:
                    RUNS.append((a, b, y))
                else:
                    hedge[y, a:b + 1] = False
                if b < x1:
                    hedge[y, b + 1] = False
                a = b + 2
            x = x1 + 1
        else:
            x += 1
painted(lambda rgb: TEA.paint_rows(rgb, RUNS, 5))
WD.block |= hedge
WD.reserved |= tea_field | hedge

STONE = (174, 166, 150)
for t in TIERS_G:
    yb, x0, x1 = t['y1'], t['x0'], t['x1']
    for x in range(x0, x1 + 1):
        col = 8 if x == x0 else (10 if x == x1 else 9)
        stamp(terr(col, 44), x * T, yb * T)
        stamp(terr(col, 45), x * T, (yb + 1) * T)
        stamp(terr(col, 46), x * T, (yb + 2) * T)
    for y in range(t['y0'], yb):
        stamp(terr(8, 43), x0 * T, y * T)
        stamp(terr(10, 43), x1 * T, y * T)
    WD.block[yb + 1:yb + 3, x0:x1 + 1] = True
    WD.block[t['y0']:yb + 1, x0] = True
    WD.block[t['y0']:yb + 1, x1] = True
    WD.reserved[t['y0']:yb + 3, x0:x1 + 1] = True
    # stairs cut into the lip + face
    for sx, sw in L.STAIRS:
        px0, px1 = sx * T, (sx + sw) * T
        py0, py1 = yb * T + 6, (yb + 3) * T
        DR.rectangle([px0 - 2, py0 - 2, px1 + 1, py1 - 1], fill=(92, 78, 70, 255))
        for i, yy in enumerate(range(py0, py1, 6)):
            DR.rectangle([px0, yy, px1 - 1, yy + 5], fill=STONE + (255,))
            DR.line([px0, yy, px1 - 1, yy], fill=(214, 206, 190, 255))
            DR.line([px0, yy + 5, px1 - 1, yy + 5], fill=(122, 112, 102, 255))
        WD.block[yb + 1:yb + 3, sx:sx + sw] = False
        WD.block[yb, sx:sx + sw] = False


def _wall_ao(rgb):
    """Ground just below each retaining wall sits in its shade."""
    by = P.bayer(PH, PW)
    for t in TIERS_G:
        y = (t['y1'] + 3) * T
        xa, xb = t['x0'] * T, (t['x1'] + 1) * T
        for k, a in enumerate((0.72, 0.80, 0.86, 0.92)):
            rows = slice(y + k * 2, y + k * 2 + 2)
            m = np.zeros((PH, PW), bool)
            m[rows, xa:xb] = True
            for sx, sw in L.STAIRS:
                m[rows, sx * T:(sx + sw) * T] = False
            rgb[m] = rgb[m] * np.asarray((a, a * 1.02, min(1.0, a * 1.08)), np.float32)


painted(_wall_ao)

# ---------------- road (asphalt, white edge lines, yellow centre dashes)
ASPH = (83, 79, 82)
road = L.road
for y in range(H):
    for x in range(W):
        if road[y, x]:
            DR.rectangle([x * T, y * T, x * T + T - 1, y * T + T - 1], fill=ASPH + (255,))


def _asphalt(rgb):
    rm = P.up(road)
    n = P.hash2(PH, PW, 300)
    tone = P.noise(PH, PW, 26, 301, 2)
    a = np.asarray(ASPH, np.float32)
    tex = np.empty((PH, PW, 3), np.float32)
    tex[:] = a
    tex[n < 0.10] = a * 0.90
    tex[n > 0.93] = a * 1.14
    tex[(tone > 0.66) & (n < 0.55)] = a * 1.06          # worn, lighter patches
    tex[(tone < 0.30) & (n > 0.45)] = a * 0.94          # old repairs
    rgb[rm] = tex[rm]


painted(_asphalt)
# outline where road meets grass
for y in range(H):
    for x in range(W):
        if not road[y, x]:
            continue
        X, Y = x * T, y * T
        if y > 0 and not road[y - 1, x]:
            DR.line([X, Y, X + T - 1, Y], fill=(52, 50, 54, 255)); DR.line([X, Y + 2, X + T - 1, Y + 2], fill=(196, 196, 190, 255))
        if y < H - 1 and not road[y + 1, x]:
            DR.line([X, Y + T - 1, X + T - 1, Y + T - 1], fill=(52, 50, 54, 255)); DR.line([X, Y + T - 3, X + T - 1, Y + T - 3], fill=(196, 196, 190, 255))
        if x > 0 and not road[y, x - 1]:
            DR.line([X, Y, X, Y + T - 1], fill=(52, 50, 54, 255))
        if x < W - 1 and not road[y, x + 1]:
            DR.line([X + T - 1, Y, X + T - 1, Y + T - 1], fill=(52, 50, 54, 255))
cy = (L.ROAD_Y + OY + 1) * T + T // 2
for x in range(0, 103 * T, 12):
    DR.rectangle([x, cy - 1, x + 6, cy], fill=(226, 184, 60, 255))
# parking bays at the viewpoint
for i in range(4):
    x = 104 * T + 6 + i * 20
    DR.line([x, (L.ROAD_Y + OY - 4) * T + 3, x, (L.ROAD_Y + OY - 2) * T], fill=(210, 210, 204, 255))
# bus stop box on the road (yellow kerb marking)
bx0, by0 = 6 * T, (L.ROAD_Y + OY) * T + 3
DR.rectangle([bx0, by0, bx0 + 5 * T, by0 + 11], outline=(226, 184, 60, 255))
WD.reserved |= binary_dilation(road, iterations=1)

# ---------------- 土地公廟 前埕: stone setts with a worn edge
cob = img(single('Terrains_and_Fences_Others_1'))
ys, xs = np.nonzero(L.plaza)
for y, x in zip(ys, xs):
    can.alpha_composite(cob, (int(x) * T, int(y) * T))
DR = ImageDraw.Draw(can)
x0, y0, x1, y1 = xs.min() * T, ys.min() * T, (xs.max() + 1) * T - 1, (ys.max() + 1) * T - 1
DR.rectangle([x0, y0, x1, y1], outline=(92, 88, 86, 255))
DR.rectangle([x0 + 1, y0 + 1, x1 - 1, y1 - 1], outline=(170, 166, 160, 255))

# ---------------- pier into the lake + bridge over the stream
plank = img(single('Camping_Pier_11'))
pw = plank.size[0] // T
for y in range(L.PIER_Y0 + OY, L.PIER_Y1 + OY + 1):
    for x in range(L.PIER_X0, L.PIER_X1 + 1, max(1, pw)):
        stamp(plank, x * T, y * T)
    WD.walk_extra[y, L.PIER_X0:L.PIER_X1 + 1] = True
DR.line([L.PIER_X0 * T, (L.PIER_Y1 + OY + 1) * T, (L.PIER_X1 + 1) * T - 1, (L.PIER_Y1 + OY + 1) * T], fill=(70, 48, 40, 255))
# platform at the end
for y in range(L.PIER_Y1 + OY - 2, L.PIER_Y1 + OY + 1):
    for x in range(L.PIER_X0 - 2, L.PIER_X1 + 3, max(1, pw)):
        stamp(plank, x * T, y * T)
    WD.walk_extra[y, L.PIER_X0 - 2:L.PIER_X1 + 3] = True

# bridge wherever the trail crosses the stream
cross = binary_dilation(L.paths, iterations=1) & L.stream
ys, xs = np.nonzero(cross)
for y, x in zip(ys, xs):
    stamp(plank, x * T, y * T)
WD.walk_extra |= cross
for y, x in zip(ys, xs):
    if not cross[y, x - 1]:
        DR.line([x * T, y * T, x * T, y * T + T - 1], fill=(70, 48, 40, 255))
    if not cross[y, x + 1]:
        DR.line([x * T + T - 1, y * T, x * T + T - 1, y * T + T - 1], fill=(70, 48, 40, 255))
    if not cross[y - 1, x]:
        DR.line([x * T, y * T, x * T + T - 1, y * T], fill=(70, 48, 40, 255))
    if not cross[y + 1, x]:
        DR.line([x * T, y * T + T - 1, x * T + T - 1, y * T + T - 1], fill=(70, 48, 40, 255))
# 河邊小碼頭：茶山頂往北走下來，木板伸進河裡
_wrows = [y for y in range(H) if water[y, 43] and -12 <= L.YYd[y, 43] < 0]
for y in sorted(_wrows)[-4:]:
    for x in (43, 44):
        stamp(plank, x * T, y * T)
    WD.walk_extra[y, 43:45] = True
if _wrows:
    _yl = sorted(_wrows)[-4]
    DR.line([43 * T, _yl * T, 45 * T - 1, _yl * T], fill=(70, 48, 40, 255))

WD.block |= water & ~WD.walk_extra
WD.reserved |= water

BANANA = ['Fruit_Tree_Banana_Ripe_Big', 'Fruit_Tree_Banana_Unripe_Big']
ORANGE = ['Fruit_Tree_Orange_Ripe_Big', 'Fruit_Tree_Orange_Ripe', 'Fruit_Tree_Orange_Unripe_Big', 'Fruit_Tree_Orange_Ripe_Big']
WARM = dict(color='warm')
STORY = 'res://scripts/story/StoryProp.gd'


# ===================================================================== named places (story anchors)
def anchor(name, tx, ty):
    WD.anchors[name] = (tx, ty + OY)


INFO = {d['node']: d for d in json.load(open(TL.os.path.join(TL.HERE, 'info_props.json'), encoding='utf-8'))}
STORY_TEXT = json.load(open(TL.os.path.join(TL.HERE, 'story_props.json'), encoding='utf-8'))


def info(node):
    d = INFO[node]
    return {'title': d['title'], 'desc': d['desc']}


def story(key):
    """Text of a 支線 prop (story_props.json keeps every line next to its source)."""
    d = STORY_TEXT[key]
    return {'title': d['title'], 'desc': d['desc']}


OLD = TL.os.environ.get('WORLDGEN_OLD', TL.os.path.join(TL.HERE, 'oldprops', ''))   # landmarks carried over from the prototype map

# ---- bus stop & start: the 水底寮 bus sign, the old water tower
WD.put('Vehicles_Bus_Stop_1', 8, L.ROAD_Y - 1, foot=(4, 1), fade=True, tag='bus_stop', light=dict(at=(0, -14), r=44, color='cool'))
WD.put('old_bus_stop', 4, L.ROAD_Y - 1, foot=(1, 1), wtex=OLD + 'town_bus_stop.png', tag='bus_sign', hires=True,
       info=story('bus_sign'), script=STORY, vars=dict(stamp_id='bus_sign'))
WD.put('old_tower_hut', 7, L.ROAD_Y - 4, foot=(5, 2), kind='house', fade=True, wtex=OLD + 'town_tower_hut.png', tag='tower_hut')
anchor('spawn', 10, L.ROAD_Y + 3)
anchor('coco', 13, L.ROAD_Y + 5)

# ---- 「失落村莊美景」 retaining wall along the road, flowers planted on top
WD.put('old_lost_village_wall', 23, L.ROAD_Y - 1, foot=(21, 3), wtex=OLD + 'lost_village_wall.png', tag='lost_village_wall', hires=True)
for i, x in enumerate(range(13, 34, 2)):
    WD.put('City_Props_Flower_Bush_%d' % (1 + i % 6), x + 0.5, L.ROAD_Y - 4, foot=(0, 0), block=False, reserve=0, shadow=False)
# old wooden houses on the slope behind the wall
WIN = dict(at=(0, -16), r=40, color='warm', kind='window')
WD.put('old_house_a', 15.5, 44, foot=(3, 2), kind='house', fade=True, wtex=OLD + 'town_house_a.png', light=WIN)
WD.put('old_house_b', 20.5, 44, foot=(3, 2), kind='house', fade=True, wtex=OLD + 'town_house_b.png')
WD.put('old_house_d', 28, 44, foot=(5, 2), kind='house', fade=True, wtex=OLD + 'town_house_d.png', light=WIN)
WD.put('old_house_c', 34, 44, foot=(3, 2), kind='house', fade=True, wtex=OLD + 'town_house_c.png', light=WIN)
WD.put('old_signpost', 41, L.ROAD_Y - 1, foot=(1, 1), wtex=OLD + 'town_signpost.png', hires=True)
WD.put('City_Props_Stacked_Barrels_1', 38, 44, foot=(2, 1))
WD.put('Crate_Brown_Oranges', 24, 44, foot=(1, 1))

# ---- 土地公廟 plaza
WD.put(TL.CUSTOM + 'LandGodShrine.png', 30.5, 58, foot=(4, 2), fade=True, info=info('tea_shrine'),
       tag='shrine', im=pix(img(TL.CUSTOM + 'LandGodShrine.png'), 48, (68, 93)),
       light=dict(at=(0, -26), r=64, color='red', kind='shrine'),
       script=STORY, vars=dict(stamp_id='tudigong_plaza'))
WD.put('Tree_Oak_Green_Huge', 25, 61, foot=(2, 1), kind='tree', fade=True, tag='banyan', sway=0.7)
WD.put('City_Props_Bench_1', 32, 63, foot=(2, 1))
anchor('grandpa', 31, 62)
WD.put('Camping_Lantern_1', 28, 58, foot=(1, 1), light=dict(at=(0, -10), r=40, color='red', kind='lantern'))
WD.put('Camping_Lantern_1', 33, 58, foot=(1, 1), light=dict(at=(0, -10), r=40, color='red', kind='lantern'))
# the old market corner beside the plaza
WD.put('old_stall_red', 42, 56, foot=(2, 1), wtex=OLD + 'town_stall_red.png')
WD.put('old_stall_blue', 45.5, 56, foot=(2, 1), wtex=OLD + 'town_stall_blue.png')
WD.put('old_well', 43.5, 59, foot=(2, 1), wtex=OLD + 'town_well.png')
WD.put('Crate_Dark_Brown_Oranges', 41, 58, foot=(1, 1))
WD.put('Crate_Brown_Empty', 46.5, 59, foot=(1, 1))

# ---- road furniture
POLE = dict(at=(0, -52), r=0)
for x in (11, 38, 78, 98):
    WD.put('City_Props_Electric_Pole_1', x, L.ROAD_Y - 1, foot=(1, 1), fade=True)
LAMP = dict(at=(-6, -40), r=76, color='warm', kind='lamp')
for x in (22, 48, 68, 88):
    WD.put('City_Props_Street_Lamp_1', x, L.ROAD_Y + 3, foot=(1, 1), fade=True, light=LAMP)

# ---- 永安國小 (the prototype's school building and its banyan) north of the road
WD.put('old_school', 63.5, 46, foot=(23, 3), kind='house', fade=True, wtex=OLD + 'town_school_banyan.png', tag='school')
WD.put('School_Basketball_Net_1', 75, 48, foot=(2, 1), fade=True)
WD.put('School_Flag_1', 58.5, 47, foot=(1, 1), fade=True)
WD.put(TL.CUSTOM + 'SchoolBell.png', 55.5, 48, foot=(1, 1), fade=True, tag='school_bell',
       im=pix(img(TL.CUSTOM + 'SchoolBell.png'), 40, (22, 36)),
       info=story('school_bell'), script='res://scripts/story/SchoolBell.gd', vars=dict(stamp_id='school_bell'))
anchor('school_sign', 60, L.ROAD_Y - 2)
anchor('student_id', 70, 48)

# ---- 千山茶莊 (prototype tea shop) further east, by the lake road
WD.put('old_tea_shop', 86, L.ROAD_Y - 1, foot=(11, 3), kind='house', fade=True, wtex=OLD + 'town_tea_shop.png',
       info=info('town_tea_shop'), tag='tea_shop', light=dict(at=(0, -24), r=72, color='warm', kind='window'))

# ---- 老茶廠 up the lane behind the tea shop（叔叔說：永安設了第一間製茶的工廠）
WD.put('24_Additional_Houses_Post_Apocalyptic_House_2', 86, 38, foot=(13, 5), kind='house', fade=True, tag='tea_factory',
       info=story('tea_factory'), script=STORY, vars=dict(stamp_id='tea_factory'))
WD.put('City_Props_Stacked_Barrels_1', 79.5, 39, foot=(2, 1))
WD.put('Crate_Dark_Brown_Empty', 81.5, 40, foot=(1, 1))
WD.put('Garden_Big_Wood_Cart_Empty', 90.5, 41, foot=(2, 1))
WD.put('Tree_Trunk_Oak_Big', 94.5, 37, foot=(1, 1))

# ---- houses south of the road: a mountain village, tin roofs and brick
WD.put('24_Additional_Houses_Post_Apocalyptic_House_1', 53.5, L.ROAD_Y + 12, foot=(13, 5), kind='house', fade=True, light=WIN)
WD.put('Farmer_House_2', 66, L.ROAD_Y + 12, foot=(10, 4), kind='house', fade=True, tag='community_hall',
       light=dict(at=(18, -20), r=52, color='warm', kind='window'))
WD.put('Camping_Wood_Board_2', 71.5, L.ROAD_Y + 13, foot=(2, 1), tag='hall_board')
WD.put('24_Additional_Houses_Post_Apocalyptic_House_2', 84.5, L.ROAD_Y + 12, foot=(13, 5), kind='house', fade=True, flip=True, light=WIN)
WD.put('Farmer_House_1', 19, L.ROAD_Y + 14, foot=(8, 4), kind='house', fade=True, light=dict(at=(-14, -18), r=44, color='warm', kind='window'))
WD.put('City_Props_Hanging_Clothes_1', 24, L.ROAD_Y + 13, foot=(4, 1))
WD.put('Chicken_Coop', 13, L.ROAD_Y + 13, foot=(4, 2), kind='house', fade=True)
WD.put('City_Props_Hanging_Clothes_5', 78, L.ROAD_Y + 14, foot=(4, 1))
WD.put('Garden_Bush_Potted_3', 60.5, L.ROAD_Y + 13, foot=(1, 1))
WD.put('Garden_Bush_Potted_5', 71, L.ROAD_Y + 11, foot=(1, 1))
anchor('food_cart', 47, 58)
anchor('chairperson', 66, L.ROAD_Y + 14)

# ---- tea hill: the prototype's 茶農老厝 with its drying racks sits into the slope
WD.put('old_farmstead', 19, 37, foot=(12, 5), kind='house', fade=True, wtex=OLD + 'tea_farmstead.png',
       info=info('tea_farmstead'), tag='farmstead', script=STORY, vars=dict(stamp_id='farmstead'),
       light=dict(at=(10, -30), r=56, color='warm', kind='window'))
anchor('tea_info', 46, 33)
anchor('patrol', 46, 25)
anchor('tea_grandma', 40, 33)
anchor('trap1', 15, 20)
anchor('trap2', 72, 12)
anchor('lookout', 64, 6)
WD.put('old_lookout_deck', 63, 8, foot=(5, 2), wtex=OLD + 'tea_lookout_deck.png', info=info('tea_lookout_deck'), tag='telescope')
WD.put(TL.CUSTOM + 'Telescope.png', 67, 6, foot=(1, 1), fade=True, tag='spyglass',
       im=pix(img(TL.CUSTOM + 'Telescope.png'), 32, (26, 30)),
       info=story('spyglass'), script='res://scripts/story/Spyglass.gd',
       vars=dict(stamp_id='turtle_island', focus_x=float(L.TURTLE_FOCUS[0] * 32), focus_y=float(L.TURTLE_FOCUS[1] * 32)))
WD.put('Camping_Benched_Table_1', 57, 9, foot=(2, 1))
WD.put('old_tea_signpost', 46.5, 38, foot=(1, 1), wtex=OLD + 'tea_signpost_mid.png', hires=True)
# 三塊年代石碑（1979 動工、1987 蓄水、1998 廢村）— 要照時間順序摸
for i, yr in enumerate((1979, 1987, 1998)):
    WD.put(TL.CUSTOM + 'StoneStele.png', 52 + i * 3, 5, foot=(1, 1), tag='stele_%d' % yr,
           im=PA.year_stele(yr), info=story('stele_%d' % yr), script='res://scripts/story/YearStele.gd',
           vars=dict(year=yr))
# 茶山上的石頭土地公
WD.put('stone_tudigong', 33, 1, foot=(1, 1), tag='tudigong_hill', im=PA.stone_tudigong(1),
       info=story('tudigong_hill'), script=STORY, vars=dict(stamp_id='tudigong_hill'),
       light=dict(at=(0, -8), r=30, color='red', kind='tudigong'))
WD.put('Tree_Oak_Green_Big', 31.5, 1, foot=(1, 1), kind='tree', fade=True, sway=0.6)
# 步道植物：茶樹
WD.put('tea_plant', 48.5, 39, foot=(1, 1), tag='plant_tea', im=PA.tea_plant(),
       info=story('plant_tea'), script=STORY, vars=dict(stamp_id='plant_tea'))

# ---- 河岸 (river bank north of the tea hill)
WD.put('City_Props_Bench_1', 40, -3, foot=(2, 1))
WD.put('Camping_Sign_2', 46, -2, foot=(1, 1))
WD.put('Vehicles_Boat_1_Down_1', 47.5, -8, foot=(0, 0), block=False, reserve=0, shadow=False)
WD.put('Camping_Fish_Bucket_1', 41.5, -6, foot=(1, 1))

# ---- 古道 & azaleas, ruins, bulletin, 翡翠水庫 sign
anchor('azalea1', 84, 22)
anchor('azalea2', 92, 26)
anchor('azalea3', 104, 36)
anchor('azalea4', 106, 44)
WD.put('old_ruin', 97, 46, foot=(6, 3), kind='house', fade=True, wtex=OLD + 'lake_obj_05.png', info=info('lake_obj_05'), tag='ruin')
WD.put('old_bulletin', 102, L.ROAD_Y - 3, foot=(2, 1), wtex=OLD + 'lake_obj_12.png', info=info('lake_obj_12'), tag='bulletin', hires=True)
WD.put('old_dock_sign', 107.5, L.ROAD_Y - 5, foot=(4, 1), wtex=OLD + 'town_dock_sign.png', tag='reservoir_sign')
WD.put('Camping_Sign_3', 79, 22, foot=(1, 1), tag='trail_sign',
       info=story('trail_sign'), script=STORY, vars=dict(stamp_id='trail_sign'))
# 古道旁掛著鍋子的老樹（魔神仔的傳說）
WD.put('Camping_Tree_Dead_3', 89.5, 29, foot=(1, 1), kind='tree', fade=True, tag='pot_tree', im=PA.pot_tree(),
       info=story('pot_tree'), script='res://scripts/story/PotTree.gd', vars=dict(stamp_id='pot_tree'))
# 湖邊的石頭土地公
WD.put('stone_tudigong', 102.5, 41, foot=(1, 1), tag='tudigong_lake', im=PA.stone_tudigong(2),
       info=story('tudigong_lake'), script=STORY, vars=dict(stamp_id='tudigong_lake'),
       light=dict(at=(0, -8), r=30, color='red', kind='tudigong'))
# 步道植物：姑婆芋、筆筒樹
WD.put('plant_taro', 88, 21, foot=(1, 1), tag='plant_taro', im=PA.giant_taro(),
       info=story('plant_taro'), script=STORY, vars=dict(stamp_id='plant_taro'))
WD.put('plant_fern', 99.5, 37, foot=(1, 1), kind='tree', fade=True, tag='plant_fern', im=PA.tree_fern(),
       info=story('plant_fern'), script=STORY, vars=dict(stamp_id='plant_fern'), sway=0.8)

# ---- 失落的村莊 overlook: stone marker by the steps that lead into the lake
STELE_PATH = TL.os.path.join(TL.HERE, 'oldprops', 'lost_village_stele.png')
TL.os.makedirs(TL.os.path.dirname(STELE_PATH), exist_ok=True)
SK.stele_image().save(STELE_PATH)
WD.put('lost_village_stele', 38.5, 94, foot=(2, 1), wtex=STELE_PATH, tag='lost_village_stele', hires=True, info={
    'title': '失落的村莊',
    'desc': '翡翠水庫蓄水以前，這一帶有好幾個聚落。水庫蓋好後，碧山村沉到了水底，村民把土地公請到了岸上。\n'
            '枯水期水位下降的時候，湖面下會露出老屋的屋頂和石階——那就是「失落的村莊」。\n'
            '（棧橋盡頭的水位計，可以模擬不同水位看看。）'})
WD.put('City_Props_Bench_1', 46.5, 94, foot=(2, 1))
anchor('sunken_view', 42, 93)
WD.anchors['sunken_focus'] = (SUNK_FOCUS[0], SUNK_FOCUS[1] + OY)
WD.anchors['turtle_focus'] = (L.TURTLE_FOCUS[0], L.TURTLE_FOCUS[1] + OY)

# ---- south shore
for i, (tx, ty) in enumerate([(33, 89), (41, 91), (49, 90), (58, 90), (66, 91)]):
    anchor('turtle%d' % (i + 1), tx, ty)
anchor('gauge', 53, L.PIER_Y1 - 1)
anchor('captain', 50, L.PIER_Y1 - 1)
anchor('stele', 60, 86)
# 清明節的接駁船，靠在棧橋平台邊
WD.put(TL.CUSTOM + 'FerryBoat.png', 57.5, L.PIER_Y1, foot=(0, 0), block=False, reserve=0, shadow=False, tag='ferry',
       im=PA.ferry())
WD.put('Camping_Fish_Crate_3', 49.3, L.PIER_Y1 - 2, foot=(1, 1), block=False, reserve=0)

# ===================================================================== southern meadow: farms, orchard, pond, park
def water_less(name):
    """Lily pads etc. are drawn on a water tile; drop the water so they sit on any water."""
    a = np.asarray(img(single(name))).copy()
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    wat = (b > r + 60) & (g > r + 40) & (abs(g - b) < 40)
    a[wat, 3] = 0
    return Image.fromarray(a)


LILY = [water_less('Terrains_and_Fences_Props_Water_%d' % i) for i in (2, 3, 4, 5, 7, 8, 10)]

# vegetable fields with fences
CROPS = ['Crop_Cabbage_Ripe', 'Crop_Cauliflower_Ripe', 'Crop_Chili_Pepper_Ripe', 'Crop_Grain_Ripe', 'Crop_Cabbage_Stage_1']
fields = [(14, 66, 24, 72, 0), (26, 66, 32, 72, 1), (14, 75, 22, 80, 3), (24, 75, 32, 80, 2)]
for (x0, y0, x1, y1, ci) in fields:
    m = L.rect(x0, y0, x1, y1)
    G.autotile(can, m, G.B_SOIL)
    for y in range(y0 + 1, y1, 2):
        for x in range(x0 + 1, x1):
            stamp(img(single(CROPS[(ci + (x // 5)) % len(CROPS)])), x * T, (y + OY) * T - 4)
    WD.block[y0 + OY:y1 + OY + 1, x0:x1 + 1] = True
    WD.reserved[y0 + OY - 1:y1 + OY + 2, x0 - 1:x1 + 2] = True
DR = ImageDraw.Draw(can)
WD.put('Garden_Big_Wood_Cart_Full_1', 33.5, 74, foot=(2, 1))
WD.put('Hay_Dry_Pile', 12, 73, foot=(2, 1))
WD.put('Doghouse', 25, 64, foot=(2, 1))
WD.put('Scarecrow', 23, 73, foot=(1, 1))
WD.put('Well_Usable_Bucket_Full', 34.5, 70, foot=(2, 1))

# 橘子園（叔叔說：先是米，後來有人種起橘子，再後來茶葉才進來）
for gy in range(69, 80, 4):
    for gx in range(58, 72, 4):
        if R.random() < 0.9:
            WD.put(ORANGE[int(R.integers(0, len(ORANGE)))], gx + R.random(), gy, foot=(1, 1), kind='tree', fade=True, reserve=0, sway=0.5)
WD.reserved[66 + OY:81 + OY, 56:73] = True
WD.put('Camping_Sign_2', 56, 68, foot=(1, 1), tag='orange_sign',
       info=story('orange_grove'), script=STORY, vars=dict(stamp_id='orange_grove'))
WD.put('Crate_Brown_Oranges', 57.5, 69, foot=(1, 1))
WD.put('Crate_Dark_Brown_Oranges', 58.6, 69, foot=(1, 1), dx=2)
for gx in (76.5, 79.5):
    WD.put(BANANA[int(R.integers(0, 2))], gx, 68, foot=(1, 1), kind='tree', fade=True, reserve=0, sway=0.8)

# fish pond (water painted by ground.py)
pond = L.pond
ys, xs = np.nonzero(pond & ~binary_dilation(~pond, iterations=1))
for i in R.choice(len(ys), size=min(14, len(ys)), replace=False):
    stamp(LILY[int(R.integers(0, len(LILY)))], xs[i] * T, ys[i] * T)
WD.block |= pond
WD.reserved |= binary_dilation(pond, iterations=2)
WD.put('Camping_Fishing_Spot_3', 92.5, 68, foot=(2, 1), block=True)

# more homes on the lane to the beach
WD.put('Farmer_House_1', 50, 74, foot=(8, 4), kind='house', fade=True, light=dict(at=(-14, -18), r=44, color='warm', kind='window'))
WD.put('City_Props_Container_House_1', 80, 80, foot=(5, 3), kind='house', fade=True)
for (bx, by) in [(36, 80), (46, 84)]:
    WD.put('City_Props_Bench_1', bx, by, foot=(2, 1))
for (fx, fy) in [(34, 82), (48, 82), (40, 78)]:
    WD.put('City_Props_Flower_Bush_%d' % int(R.integers(1, 7)), fx, fy, foot=(2, 1))
WD.put('City_Props_Street_Lamp_3', 45, 86, foot=(1, 1), fade=True, light=dict(at=(0, -40), r=70, color='warm', kind='lamp'))
WD.put('City_Props_Street_Lamp_3', 50, L.PIER_Y0 - 1, foot=(1, 1), fade=True, light=dict(at=(0, -40), r=70, color='warm', kind='lamp'))

# roadside: guardrail along the lake end of the road, view sign
for x in range(96, 104, 2):
    WD.put('City_Props_Traffic_Barrier_1', x + 0.5, L.ROAD_Y + 3, foot=(2, 1))
WD.put('Camping_Binoculars_1', 110, L.ROAD_Y - 2, foot=(1, 1))
WD.put('City_Props_Bench_1', 105, L.ROAD_Y - 4, foot=(2, 1))

# lake life: lily pads in the shallows, driftwood, rocks
shallow = L.lake & ~L.deep & ~binary_dilation(~L.lake, iterations=1)
ys, xs = np.nonzero(shallow & (L.N1 > 0.55))
for i in R.choice(len(ys), size=min(70, len(ys)), replace=False):
    stamp(LILY[int(R.integers(0, len(LILY)))], xs[i] * T, ys[i] * T)
ys, xs = np.nonzero(L.lake & L.deep)
for i in R.choice(len(ys), size=12, replace=False):
    stamp(water_less('Camping_Floating_Wood_%d' % int(R.integers(1, 4))), xs[i] * T, ys[i] * T)
for (rx, ry) in [(126, 40), (124, 64), (136, 92), (88, 104), (112, 98), (120, 12), (144, 34), (150, 62), (128, 110)]:
    WD.put('21_Beach_Big_Sea_Rock_Vers_%d' % int(R.integers(1, 3)), rx, ry, foot=(2, 1), block=True, reserve=0, shadow=False)

WD.anchors['sunken_rect'] = SUNK_BOX   # art px

# keep story anchors clear of trees
for name, av in WD.anchors.items():
    if len(av) != 2:
        continue
    ax, ay = av
    WD.reserved[max(0, int(ay) - 3):int(ay) + 3, max(0, int(ax) - 3):int(ax) + 4] = True

# ===================================================================== trees
PINES = [n for n in TL.find(r'^Tree_Pine_(Green|Dark_Green|Blue_Green)_(Big|Huge|Medium)$')]
OAKS = [n for n in TL.find(r'^Tree_Oak_(Green|Blue_Green)_(Big|Huge|Medium)$')]
CAMP_GREEN = ['Camping_Tree_%d' % i for i in [1, 2, 3, 7, 8, 9, 13, 14, 15, 25, 26, 27, 37, 38, 39, 49, 50, 51, 61, 62, 63, 73, 74, 75]]
CAMP_WARM = ['Camping_Tree_%d' % i for i in [4, 5, 10, 19, 31, 40]]
BUSHES = ['Garden_Bush_%d' % i for i in (9, 10, 11, 12, 13, 14, 15)]


def poisson(mask, r, k=20):
    pts = []
    cell = r / math.sqrt(2)
    gw, gh = int(W / cell) + 1, int(H / cell) + 1
    grid = -np.ones((gh, gw), int)
    cand = list(zip(*np.nonzero(mask)))
    R.shuffle(cand)
    for (y, x) in cand:
        fx, fy = x + R.random(), y + R.random()
        gx, gy = int(fx / cell), int(fy / cell)
        ok = True
        for yy in range(max(0, gy - 2), min(gh, gy + 3)):
            for xx in range(max(0, gx - 2), min(gw, gx + 3)):
                j = grid[yy, xx]
                if j >= 0 and (pts[j][0] - fx) ** 2 + (pts[j][1] - fy) ** 2 < r * r:
                    ok = False
                    break
            if not ok:
                break
        if ok:
            grid[gy, gx] = len(pts)
            pts.append((fx, fy))
    return pts


keep_clear = L.paths | L.road | L.plaza | L.school_yard


def canopy_ok(name, tx, ty, allow=0.15):
    w, h = img(single(name)).size
    x0, x1 = int(tx - w / 32), int(tx + w / 32)
    y0 = int(ty - h / 16) + 1
    reg = keep_clear[max(0, y0):ty + 1, max(0, x0):x1 + 1]
    return reg.mean() <= allow if reg.size else True


free_for_trees = ~WD.reserved & ~water & ~WD.block & ~L.paths & ~L.road & ~L.plaza & ~L.school_yard & ~L.soil & ~GI['sand']
free_for_trees &= ~binary_dilation(water, iterations=2)
dense = free_for_trees & L.forest
for (fx, fy) in poisson(dense, 2.1):
    tx, ty = int(fx), int(fy)
    if L.YYd[ty, tx] < 44 or tx < 12:
        name = PINES[int(R.integers(0, len(PINES)))] if R.random() < 0.7 else CAMP_GREEN[int(R.integers(0, len(CAMP_GREEN)))]
    else:
        pool = CAMP_GREEN + OAKS
        name = pool[int(R.integers(0, len(pool)))]
        if R.random() < 0.08:
            name = CAMP_WARM[int(R.integers(0, len(CAMP_WARM)))]
    if not canopy_ok(name, tx, ty):
        continue
    WD.put(name, tx, ty, foot=(1, 1), kind='tree', fade=True, reserve=0, dx=int(R.integers(-4, 5)), grid=True,
           sway=float(0.55 + 0.4 * R.random()))

# sparse trees & groves on open land
sparse = free_for_trees & ~L.forest & (L.N2 > 0.58)
for (fx, fy) in poisson(sparse, 3.2):
    tx, ty = int(fx), int(fy)
    if WD.reserved[ty, tx]:
        continue
    pool = CAMP_GREEN + OAKS + (BANANA if 40 + OY < ty < 80 + OY else [])
    nm = pool[int(R.integers(0, len(pool)))]
    if not canopy_ok(nm, tx, ty, 0.0):
        continue
    WD.put(nm, tx, ty, foot=(1, 1), kind='tree', fade=True, reserve=0, grid=True, sway=float(0.55 + 0.4 * R.random()))

# bushes along the forest edge and around the meadows (block one tile, sway a little)
edge = binary_dilation(L.forest, iterations=2) & ~L.forest
bush_ok = free_for_trees & ~L.forest & ~WD.reserved & (edge | (L.N1 > 0.66))
for (fx, fy) in poisson(bush_ok, 3.6):
    tx, ty = int(fx), int(fy)
    if keep_clear[ty, tx] or WD.block[ty, tx]:
        continue
    WD.put(BUSHES[int(R.integers(0, len(BUSHES)))], tx, ty, foot=(1, 1), kind='bush', reserve=0, grid=True,
           dx=int(R.integers(-3, 4)), sway=0.35)

WD.block |= L.forest & ~L.paths & ~WD.walk_extra

# ===================================================================== ground scatter (baked, never blocks)
SMALL_FLOWERS = [TL.find(r'^Garden_Small_%s_Flower$' % c)[0] for c in ('Pink', 'Red', 'White', 'Yellow', 'Light_Blue')]
CITY_FLOWERS = ['City_Props_Flowers_%d' % i for i in range(1, 6)]
TUFT_FLOWERS = TL.find(r'^Grass_Tufts_Flowers_\d+$')
TUFTS = [PA.grass_tuft(i) for i in range(8)]
ROCKS = ['Camping_Rock_%d' % i for i in range(1, 10)]
PEBBLES = ['Graveyard_Stone_%d' % i for i in range(1, 10)]
MUSH = TL.find(r'^Graveyard_.*Mushrooms$')
STICKS = ['Camping_Tree_Dead_Stick_%d' % i for i in range(1, 13)]


def sprite(n):
    return n if isinstance(n, Image.Image) else img(single(n))


def brown(n):
    """泥土貼花裡混了幾張綠色方框，只留真的像泥土的"""
    a = np.asarray(img(single(n))).astype(int)
    op = a[..., 3] > 0
    return op.any() and a[..., 0][op].mean() > a[..., 1][op].mean() + 6


scatter_ok = ~WD.block & ~water & ~L.road & ~L.plaza & ~tea_field & ~WD.walk_extra
grass_free = scatter_ok & ~GI['sand'] & ~GI['dirt'] & ~L.school_yard
meadow = P.noise(H, W, 9, 401, 2)          # where the grass grows long
flowery = P.noise(H, W, 7, 402, 2)


def scatter(mask, density, pool, jitter=5, small_only=True, weight=None):
    ys, xs = np.nonzero(mask)
    if len(ys) == 0:
        return
    n = int(len(ys) * density)
    if n <= 0:
        return
    p = None
    if weight is not None:
        wv = weight[ys, xs].astype(float) + 1e-6
        p = wv / wv.sum()
    for i in R.choice(len(ys), size=min(n, len(ys)), replace=False, p=p):
        im = sprite(pool[int(R.integers(0, len(pool)))])
        if small_only and (im.size[1] > T + 2 or im.size[0] > T + 2):
            continue
        stamp(im, xs[i] * T + int(R.integers(-jitter, jitter + 1)), ys[i] * T + int(R.integers(-jitter, jitter + 1)))


# long grass in drifts
scatter(grass_free, 0.20, TUFTS, weight=np.clip(meadow - 0.35, 0, 1) ** 2)
scatter(grass_free & binary_dilation(L.forest, iterations=2), 0.10, TUFTS)
# flowers come in patches of one kind
for (fx, fy) in poisson(grass_free & (flowery > 0.60) & ~L.forest, 7.0):
    kind = int(R.integers(0, 3))
    pool = [SMALL_FLOWERS[int(R.integers(0, len(SMALL_FLOWERS)))]] if kind == 0 else (
        [CITY_FLOWERS[int(R.integers(0, len(CITY_FLOWERS)))]] if kind == 1 else [TUFT_FLOWERS[int(R.integers(0, len(TUFT_FLOWERS)))]])
    for _ in range(int(R.integers(4, 9))):
        ox, oy = R.normal(0, 1.1), R.normal(0, 0.8)
        tx, ty = int(round(fx + ox)), int(round(fy + oy))
        if 0 <= tx < W and 0 <= ty < H and grass_free[ty, tx]:
            im = sprite(pool[0])
            if im.size[1] <= T + 2:
                stamp(im, int((fx + ox) * T), int((fy + oy) * T))
# bare earth near tracks, pebbles along their edges
near_path = binary_dilation(GI['dirt'] | L.paths, iterations=1) & grass_free
DIRT_SPOTS = [n for n in ['Terrains_and_Fences_Props_Dirt_%d' % i for i in range(1, 31)] if brown(n)]
if DIRT_SPOTS:
    scatter(near_path, 0.07, DIRT_SPOTS)
scatter(GI['dirt'] & scatter_ok, 0.035, PEBBLES)
# forest floor: mushrooms, fallen twigs
ffloor = binary_dilation(L.forest, iterations=1) & grass_free
scatter(ffloor, 0.045, MUSH)
scatter(ffloor, 0.05, STICKS)
# the bank: stones, a few tufts where grass creeps down, driftwood twigs
sand_free = GI['sand'] & scatter_ok & ~WD.reserved
scatter(sand_free, 0.05, ROCKS)
scatter(sand_free, 0.03, PEBBLES)
scatter(sand_free & binary_dilation(~GI['sand'] & ~water, iterations=1), 0.14, TUFTS)
scatter(sand_free, 0.012, STICKS)

# ===================================================================== collision summary
walk = ~WD.block & (~water | WD.walk_extra)
walk[0, :] = walk[-1, :] = False
walk[:, 0] = walk[:, -1] = False
WD.walk = walk


def decide_bake():
    near = binary_dilation(walk, iterations=3)
    for p in WD.props:
        x0, y0, x1, y1 = p.rect
        tx0, ty0, tx1, ty1 = max(0, x0 // T), max(0, y0 // T), min(W - 1, x1 // T), min(H - 1, y1 // T)
        p.bake = p.kind in ('tree', 'bush') and not p.info and not p.script and not near[ty0:ty1 + 1, tx0:tx1 + 1].any()
    sprites = [p for p in WD.props if not p.bake]
    changed = True
    while changed:
        changed = False
        for b in WD.props:
            if not b.bake:
                continue
            bx0, by0, bx1, by1 = b.rect
            for s in sprites:
                sx0, sy0, sx1, sy1 = s.rect
                if bx0 < sx1 and sx0 < bx1 and by0 < sy1 and sy0 < by1 and b.ay > s.ay:
                    b.bake = False
                    sprites.append(b)
                    changed = True
                    break


decide_bake()


# ===================================================================== shadows (sun high in the upper left)
def _shadows(rgb):
    acc = np.zeros((PH, PW), np.float32)
    for p in WD.props:
        if not p.shadow:
            continue
        a = np.asarray(p.im)[..., 3] > 100
        x0, y0, _, _ = p.rect
        if p.kind == 'tree':
            P.cast_shadow(acc, a, x0, p.ay, slope=0.34, drop=0.07, max_h=64)
            P.contact_blob(acc, p.ax, p.ay - 2, max(5, int(p.im.size[0] * 0.30)))
        elif p.kind == 'house':
            P.skirt_shadow(acc, a, x0, p.ay)
        else:
            P.cast_shadow(acc, a, x0, p.ay, slope=0.34, drop=0.07, max_h=40)
    m = gaussian_filter(acc, 1.1) > 0.5
    pen = binary_dilation(m) & ~m & (P.bayer(PH, PW) < 0.5)
    onw = WPX
    land = (m | pen) & ~onw
    rgb[land] = rgb[land] * np.asarray((0.70, 0.76, 0.88), np.float32)
    wat = m & onw
    rgb[wat] = rgb[wat] * np.asarray((0.86, 0.90, 0.94), np.float32)
    return m


SHADOW = painted(_shadows)

baked = sorted([p for p in WD.props if p.bake], key=lambda p: p.ay)
for p in baked:
    x0, y0, _, _ = p.rect
    can.alpha_composite(p.im, (x0, y0))
can = SK.jade_recolor(can, water)
WATER_ALL = water

if __name__ == '__main__':
    can.save(TL.os.path.join(TL.HERE, 'out_ground.png'))
    prev = can.copy()
    for p in sorted([p for p in WD.props if not p.bake], key=lambda p: p.ay):
        x0, y0, _, _ = p.rect
        prev.alpha_composite(p.im, (x0, y0))
    prev.save(TL.os.path.join(TL.HERE, 'out_preview.png'))
    print('props', len(WD.props), 'sprites', sum(not p.bake for p in WD.props), 'baked', len(baked), 'lights', len(WD.lights))
