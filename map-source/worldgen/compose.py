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
import props_art as PA

R = np.random.default_rng(42)
W, H = L.W, L.H
PW, PH = W * T, H * T
OY = L.OY   # design rows (layout/put/anchor) are shifted by OY into grid rows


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
                 'sway', 'light', 'script', 'vars', 'shadow', 'shade')

    def __init__(self, name, im, ax, ay, foot, kind, fade, info, tag, flip=False):
        self.name, self.im, self.ax, self.ay, self.foot = name, im, ax, ay, foot
        self.kind, self.fade, self.info, self.tag, self.bake, self.flip = kind, fade, info, tag, False, flip
        self.wtex = None
        self.sway = 0.0
        self.light = None
        self.script = None
        self.vars = {}
        self.shadow = True
        self.shade = 1.0

    @property
    def rect(self):  # art px
        w, h = self.im.size
        return (self.ax - w // 2, self.ay - h, self.ax - w // 2 + w, self.ay)


_LUSH = {}


def lush(name):
    """素材裡的橡樹、松樹陰影偏灰，整片山會灰灰的；把灰色的部分染回深綠。"""
    if name not in _LUSH:
        a = np.asarray(img(single(name))).astype(np.float32).copy()
        r, g, b = a[..., 0], a[..., 1], a[..., 2]
        lum = 0.3 * r + 0.5 * g + 0.2 * b
        grey = (np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b) < 46) & (g >= r - 6) & (lum > 58) & (a[..., 3] > 0)
        for c, k in enumerate((0.56, 1.02, 0.72)):
            ch = a[..., c]
            ch[grey] = np.clip(ch[grey] * 0.25 + lum[grey] * k * 0.75, 0, 255)
        _LUSH[name] = Image.fromarray(a.astype(np.uint8), 'RGBA')
    return _LUSH[name]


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
            im = img(name) if TL.os.path.exists(name) else (lush(name) if kind == 'tree' else img(single(name)))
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
        if kind == 'house' or info or script or keep_hires:      # 門口、牌子前面留空，不要長樹擋住
            hw = max(fw, w // T) / 2
            self.reserved[max(0, ty + 1):ty + 5, max(0, int(tx - hw)):int(tx + hw) + 2] = True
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


# ---------------- 茶園（一圈一圈）、山路、駁坎、護欄
import terrain as TR
import signs as SG
import mosaic as MO

tea_field = L.tea | L.terrace
painted(lambda rgb: TR.paint_tea(rgb, L.tea))
painted(lambda rgb: TR.paint_terraces(rgb, L.terrace, L.TERRACE_CENTER))
painted(lambda rgb: [TR.stone_steps(rgb, *a) for a in ((196.4, 94.4, 97.6), (196.4, 89.2, 91.6), (182.2, 95.9, 98.0), (183.2, 100.6, 102.4))])
WD.block |= tea_field
WD.reserved |= binary_dilation(tea_field, iterations=1)

HW_PX, LANE_PX, PAVE_PX = painted(TR.paint_roads)
WAY = L.road | L.lane | L.pulloff
_busy = P.up(binary_dilation(L.paths, iterations=1) | L.clearings | L.plaza | L.school_yard | L.pulloff | L.beach | L.rect(170, 95, 194, 98)) | binary_dilation(WPX, iterations=6) | HW_PX | LANE_PX
WALL_PX, RAIL_PX = painted(lambda rgb: TR.walls_and_rails(rgb, _busy))


def down(px_mask, thr):
    return px_mask.reshape(H, T, W, T).mean(axis=(1, 3)) > thr


wall_t = down(WALL_PX, 0.22) & ~WAY
rail_t = down(RAIL_PX, 0.10) & ~WAY
WD.block |= wall_t | rail_t
WD.reserved |= binary_dilation(WAY, iterations=1) | wall_t | rail_t
road = L.road

# ---------------- 廟埕：石板
cob = img(single('Terrains_and_Fences_Others_1'))
from scipy.ndimage import label as _label
_lab, _n = _label(L.plaza)
for k in range(1, _n + 1):
    ys, xs = np.nonzero(_lab == k)
    for y, x in zip(ys, xs):
        can.alpha_composite(cob, (int(x) * T, int(y) * T))
    DR = ImageDraw.Draw(can)
    x0, y0, x1, y1 = xs.min() * T, ys.min() * T, (xs.max() + 1) * T - 1, (ys.max() + 1) * T - 1
    DR.rectangle([x0, y0, x1, y1], outline=(92, 88, 86, 255))
    DR.rectangle([x0 + 1, y0 + 1, x1 - 1, y1 - 1], outline=(170, 166, 160, 255))

# ---------------- 直潭的棧橋、塗潭南口的竹筏碼頭、過溪的橋
plank = img(single('Camping_Pier_11'))
pw = plank.size[0] // T


def deck(x0, y0, x1, y1):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1, max(1, pw)):
            stamp(plank if x + pw - 1 <= x1 else plank.crop((0, 0, (x1 - x + 1) * T, T)), x * T, y * T)
    WD.walk_extra[y0:y1 + 1, x0:x1 + 1] = True
    d = ImageDraw.Draw(can)
    d.line([x0 * T, (y1 + 1) * T, (x1 + 1) * T - 1, (y1 + 1) * T], fill=(70, 48, 40, 255))
    d.line([x0 * T, (y1 + 1) * T + 1, (x1 + 1) * T - 1, (y1 + 1) * T + 1], fill=(40, 84, 80, 255))


deck(L.PIER_X0, L.PIER_Y0, L.PIER_X1, L.PIER_Y1)
deck(L.PIER_X0 - 2, L.PIER_Y1 - 2, L.PIER_X1 + 2, L.PIER_Y1)
deck(L.RAFT_X0, L.RAFT_Y, L.RAFT_X1, L.RAFT_Y + 1)

# 橋腳溪從柑腳坑的路底下穿過去：橋面就是馬路，兩邊加欄杆
BRIDGE = GI['river'] & (L.lane | L.road)
WD.walk_extra |= BRIDGE
DR = ImageDraw.Draw(can)
_by, _bx = np.nonzero(BRIDGE)
if len(_by):
    lab, n = _label(binary_dilation(BRIDGE, iterations=1))
    for k in range(1, n + 1):
        ys, xs = np.nonzero((lab == k) & BRIDGE)
        X0, X1, Y0, Y1 = xs.min() * T - 4, (xs.max() + 1) * T + 4, ys.min() * T, (ys.max() + 1) * T
        for yy in (Y0 - 3, Y1 + 1):
            DR.rectangle([X0, yy, X1, yy + 4], fill=(176, 170, 158, 255), outline=(84, 80, 78, 255))
            for xx in range(X0 + 4, X1 - 2, 10):
                DR.rectangle([xx, yy - 3, xx + 2, yy + 4], fill=(198, 192, 180, 255), outline=(84, 80, 78, 255))

water_t = water & ~WD.walk_extra & ~(BRIDGE)
WD.block |= water_t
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

WIN = dict(at=(0, -16), r=40, color='warm', kind='window')
LAMP = dict(at=(-6, -40), r=76, color='warm', kind='lamp')
LANT = dict(at=(0, -10), r=40, color='red', kind='lantern')


def sign(name, text, tx, ty, style='wood', key=None, **kw):
    """地名牌：字畫在世界解析度，點得到說明（story_props.json）"""
    path = SG.board(name, text, style)
    w = max(1, round(img(path).size[0] / 2 / T))
    extra = dict(info=story(key)) if key else {}
    WD.put(path, tx, ty, foot=(w, 1), wtex=path, hires=True, tag='sign_' + name, **extra, **kw)


# ============================================================ 直潭（遊戲從這裡開始）
WD.put(TL.CUSTOM + 'LandGodShrine.png', 156.5, 84, foot=(4, 2), fade=True, info=info('tea_shrine'),
       tag='shrine', im=pix(img(TL.CUSTOM + 'LandGodShrine.png'), 48, (68, 93)),
       light=dict(at=(0, -26), r=64, color='red', kind='shrine'),
       script=STORY, vars=dict(stamp_id='tudigong_plaza'))
for x in (154, 159):
    WD.put('Camping_Lantern_1', x, 84, foot=(1, 1), light=LANT)
WD.put('Tree_Oak_Green_Huge', 149.5, 86, foot=(2, 1), kind='tree', fade=True, tag='banyan', sway=0.7)
WD.put('City_Props_Bench_1', 160, 87, foot=(2, 1))
anchor('grandpa', 157, 87)
anchor('spawn', 154, 92)          # 不要離「失落的村莊」觀景點太近，不然一開始鏡頭就飛走了
anchor('coco', 158, 92)
sign('zhitan', '直潭', 147, 92, 'blue', 'sign_zhitan')
anchor('food_cart', 151, 93)
# ---- 直潭：照原本那張手繪地圖（assets/maps/TownMap.jpeg）的相對位置，1 格對 1 格放
#      學校在左上、門口石階接馬路；水塔和藍屋頂小屋在牆的左邊；老房子、攤位、水井在牆的正後方；茶莊在牆的右邊，上面一小片茶園
WD.put('old_school', 180.5, 92, foot=(23, 3), kind='house', fade=True, wtex=OLD + 'town_school_banyan.png', tag='school')
WD.put('School_Basketball_Net_1', 191.5, 95, foot=(2, 1), fade=True)
WD.put('School_Flag_1', 186.5, 93, foot=(1, 1), fade=True)
WD.put(TL.CUSTOM + 'SchoolBell.png', 177, 94, foot=(1, 1), fade=True, tag='school_bell',
       im=pix(img(TL.CUSTOM + 'SchoolBell.png'), 40, (22, 36)),
       info=story('school_bell'), script='res://scripts/story/SchoolBell.gd', vars=dict(stamp_id='school_bell'))
anchor('school_sign', 180, 94)
anchor('student_id', 189, 94)
# 校舍下面坡道的擋土牆：五塊馬賽克用彩色的線串起來（mosaic.py；題材照遊客照片，構圖重畫）
WD.put('mosaic_wall_left', 176.5, 97, foot=(8, 2), wtex=MO.wall_left(), hires=True, tag='mosaic_left', info=story('mosaic_left'), shadow=False, vars=dict(prompt_clear=82.0), dx=3)
WD.put('mosaic_wall_right', 188.5, 97, foot=(10, 2), wtex=MO.wall_right(L.lake), hires=True, tag='mosaic_right', info=story('mosaic_right'), shadow=False, vars=dict(prompt_clear=82.0))
WD.put('Garden_Bush_12', 171.6, 96, foot=(1, 1), kind='bush', reserve=0, sway=0.3)
WD.put('old_signpost', 194, 96, foot=(1, 1), wtex=OLD + 'town_signpost.png', hires=True)
# 牆與牆後面的村子
WD.put('old_lost_village_wall', 194.8, 108, foot=(21, 3), wtex=OLD + 'lost_village_wall.png', tag='lost_village_wall', hires=True)
for i, x in enumerate(range(185, 206, 2)):
    WD.put('City_Props_Flower_Bush_%d' % (1 + i % 6), x + 0.4, 105, foot=(0, 0), block=False, reserve=0, shadow=False)
WD.put('old_house_a', 187.4, 104, foot=(3, 2), kind='house', fade=True, wtex=OLD + 'town_house_a.png', light=WIN)
WD.put('old_house_b', 190.6, 103, foot=(3, 2), kind='house', fade=True, wtex=OLD + 'town_house_b.png')
WD.put('old_stall_red', 193.6, 102, foot=(2, 1), wtex=OLD + 'town_stall_red.png')
WD.put('old_stall_blue', 196.6, 102, foot=(2, 1), wtex=OLD + 'town_stall_blue.png')
WD.put('old_well', 195, 104, foot=(2, 1), wtex=OLD + 'town_well.png')
WD.put('old_house_c', 199.6, 103, foot=(3, 2), kind='house', fade=True, wtex=OLD + 'town_house_c.png', light=WIN)
WD.put('old_house_d', 203.2, 104, foot=(5, 2), kind='house', fade=True, wtex=OLD + 'town_house_d.png', light=WIN)
# 水塔和藍屋頂小屋
WD.put('old_tower_hut', 179, 107, foot=(5, 2), kind='house', fade=True, wtex=OLD + 'town_tower_hut.png', tag='tower_hut')
# 茶莊、翡翠水庫的牌子
WD.put('old_tea_shop', 212.2, 107, foot=(11, 3), kind='house', fade=True, wtex=OLD + 'town_tea_shop.png',
       info=info('town_tea_shop'), tag='tea_shop', light=dict(at=(0, -24), r=72, color='warm', kind='window'))
WD.put('old_dock_sign', 209.5, 109, foot=(4, 1), wtex=OLD + 'town_dock_sign.png', tag='reservoir_sign')
# ---- 茶山（學校右上方）：茶梯田夾著茶農老厝，最上面是觀景木棧台
WD.put('old_farmstead', 207, 85, foot=(12, 5), kind='house', fade=True, wtex=OLD + 'tea_farmstead.png',
       info=info('tea_farmstead'), tag='farmstead', script=STORY, vars=dict(stamp_id='farmstead'),
       light=dict(at=(10, -30), r=56, color='warm', kind='window'))
WD.put('old_lookout_deck', 198.4, 70, foot=(5, 2), wtex=OLD + 'tea_lookout_deck.png', info=info('tea_lookout_deck'), tag='telescope')
WD.put('stone_tudigong', 200.5, 83, foot=(1, 1), tag='tudigong_hill', im=PA.stone_tudigong(1),
       info=story('tudigong_hill'), script=STORY, vars=dict(stamp_id='tudigong_hill'),
       light=dict(at=(0, -8), r=30, color='red', kind='tudigong'))
WD.put('old_tea_signpost', 195.4, 85, foot=(1, 1), wtex=OLD + 'tea_signpost_mid.png', hires=True)
WD.put('tea_plant', 199, 88, foot=(1, 1), tag='plant_tea', im=PA.tea_plant(),
       info=story('plant_tea'), script=STORY, vars=dict(stamp_id='plant_tea'))
anchor('tea_grandma', 202, 86)
anchor('tea_info', 202, 88)
anchor('patrol', 198, 96)
anchor('trap1', 190, 76)
anchor('trap2', 207, 70)
# ---- 牆前面的草地：活動中心、菜園、橘子園；東邊湖岸的紅磚廢墟、公告牌、大樹
WD.put('Farmer_House_2', 209, 118, foot=(10, 4), kind='house', fade=True, tag='community_hall',
       light=dict(at=(18, -20), r=52, color='warm', kind='window'))
WD.put('Camping_Wood_Board_2', 203.2, 119, foot=(2, 1), tag='hall_board')
anchor('chairperson', 209, 120)
WD.put('old_ruin', 208, 130, foot=(6, 3), kind='house', fade=True, wtex=OLD + 'lake_obj_05.png', info=info('lake_obj_05'), tag='ruin')
WD.put('old_bulletin', 203, 127, foot=(2, 1), wtex=OLD + 'lake_obj_12.png', info=info('lake_obj_12'), tag='bulletin', hires=True)
WD.put('Tree_Oak_Green_Huge', 214.5, 125, foot=(2, 1), kind='tree', fade=True, sway=0.7)

CROPS = ['Crop_Cabbage_Ripe', 'Crop_Cauliflower_Ripe', 'Crop_Chili_Pepper_Ripe', 'Crop_Grain_Ripe', 'Crop_Cabbage_Stage_1']
fields = [(187, 112, 193, 115, 0), (62, 107, 71, 109, 1)]
for (x0, y0, x1, y1, ci) in fields:
    m = L.rect(x0, y0, x1, y1)
    G.autotile(can, m, G.B_SOIL)
    for y in range(y0 + 1, y1 + 1, 2):
        for x in range(x0 + 1, x1):
            stamp(img(single(CROPS[(ci + (x // 5)) % len(CROPS)])), x * T, y * T - 4)
    WD.block[y0:y1 + 1, x0:x1 + 1] = True
    WD.reserved[y0 - 1:y1 + 2, x0 - 1:x1 + 2] = True
DR = ImageDraw.Draw(can)
WD.put('Scarecrow', 190, 114, foot=(1, 1))
# 橘子園（叔叔說：先是米，後來有人種起橘子，再後來茶葉才進來）
for gy in (115, 119, 123):
    for gx in (196.6, 200.2):
        WD.put(ORANGE[int(R.integers(0, len(ORANGE)))], gx + R.random() * 0.6, gy, foot=(1, 1), kind='tree', fade=True, reserve=0, sway=0.5)
WD.reserved[112:125, 195:203] = True
WD.put('Camping_Sign_2', 196.4, 112, foot=(1, 1), tag='orange_sign',
       info=story('orange_grove'), script=STORY, vars=dict(stamp_id='orange_grove'))
WD.put('Crate_Brown_Oranges', 198, 112, foot=(1, 1))
WD.put('Crate_Dark_Brown_Oranges', 199.1, 112, foot=(1, 1), dx=2)

# ---- 直潭的河岸：失落的村莊、棧橋、水位計
STELE_PATH = TL.os.path.join(TL.HERE, 'oldprops', 'lost_village_stele.png')
TL.os.makedirs(TL.os.path.dirname(STELE_PATH), exist_ok=True)
SK.stele_image().save(STELE_PATH)
WD.put('lost_village_stele', 184.5, 117, foot=(2, 1), wtex=STELE_PATH, tag='lost_village_stele', hires=True, info={
    'title': '失落的村莊',
    'desc': '翡翠水庫蓄水以前，這一帶有好幾個聚落。水庫蓋好後，碧山村沉到了水底，村民把土地公請到了岸上。\n'
            '枯水期水位下降的時候，湖面下會露出老屋的屋頂和石階——那就是「失落的村莊」。\n'
            '（棧橋盡頭的水位計，可以模擬不同水位看看。）'})
WD.put('City_Props_Bench_1', 160, 96, foot=(2, 1))
anchor('sunken_view', 188, 118)
WD.reserved[116:123, 186:191] = True          # 石階上不要撒石頭
WD.anchors['sunken_focus'] = SUNK_FOCUS
WD.anchors['turtle_focus'] = L.TURTLE_FOCUS
for i, (tx, ty) in enumerate([(156, 94), (168, 103), (181, 112), (192, 122), (198, 128)]):
    anchor('turtle%d' % (i + 1), int(round(tx)), int(round(ty)))
anchor('gauge', L.PIER_X1 + 1, L.PIER_Y1 - 1)
anchor('captain', L.PIER_X0 - 1, L.PIER_Y1 - 1)
anchor('surface_return', L.PIER_X0, L.PIER_Y1 - 2)      # 從水底回來站的地方
WD.put(TL.CUSTOM + 'FerryBoat.png', L.PIER_X1 + 5.5, L.PIER_Y1, foot=(0, 0), block=False, reserve=0, shadow=False, tag='ferry', im=PA.ferry())
WD.put('Camping_Fish_Crate_3', L.PIER_X0 - 1.7, L.PIER_Y1 - 2, foot=(1, 1), block=False, reserve=0)
WD.put('City_Props_Street_Lamp_3', 172, 110, foot=(1, 1), fade=True, light=dict(at=(0, -40), r=70, color='warm', kind='lamp'))
WD.put('City_Props_Bench_1', 191, 119, foot=(2, 1))

# ============================================================ 上直潭：老茶廠（叔叔說：永安設了第一間製茶的工廠）
WD.put('24_Additional_Houses_Post_Apocalyptic_House_2', 175, 74, foot=(13, 5), kind='house', fade=True, tag='tea_factory',
       info=story('tea_factory'), script=STORY, vars=dict(stamp_id='tea_factory'))
WD.put('City_Props_Stacked_Barrels_1', 183, 75, foot=(2, 1))
WD.put('Crate_Dark_Brown_Empty', 167, 75, foot=(1, 1))
# ============================================================ 柑腳坑：護安宮
WD.put(TL.CUSTOM + 'LandGodShrine.png', 144.5, 65, foot=(5, 3), fade=True, info=story('temple_huan'), tag='temple_huan', kind='house',
       im=pix(img(TL.CUSTOM + 'LandGodShrine.png'), 56, (92, 126)), light=dict(at=(0, -34), r=70, color='red', kind='shrine'))
sign('ganjiao', '柑腳坑', 154.5, 69, 'blue')
# ============================================================ 水底寮（北宜公路 30K）：公車站、淡蘭古道
WD.put('Vehicles_Bus_Stop_1', 212.5, 15, foot=(4, 1), fade=True, tag='bus_stop', light=dict(at=(0, -14), r=44, color='cool'))
WD.put('old_bus_stop', 210, 19, foot=(1, 1), wtex=OLD + 'town_bus_stop.png', tag='bus_sign', hires=True,
       info=story('bus_sign'), script=STORY, vars=dict(stamp_id='bus_sign'))
sign('shuidiliao', '水底寮', 214, 20, 'green')
WD.put('Camping_Sign_3', 209.5, 12, foot=(1, 1), tag='trail_sign',
       info=story('trail_sign'), script=STORY, vars=dict(stamp_id='trail_sign'))
WD.put('Camping_Tree_Dead_3', 213.5, 6, foot=(1, 1), kind='tree', fade=True, tag='pot_tree', im=PA.pot_tree(),
       info=story('pot_tree'), script='res://scripts/story/PotTree.gd', vars=dict(stamp_id='pot_tree'))
# ============================================================ 27K：勝安宮牌樓、永安社區大石頭
PF = SG.paifang('paifang', '勝安宮')
WD.put('paifang', 93.3, 36, foot=(0, 0), wtex=PF, hires=True, tag='paifang', block=False, shadow=False)
for x in (90, 91, 95, 96):
    WD.block[36, x] = x in (90, 91, 95, 96)
WD.reserved[30:38, 87:101] = True
WD.put('yongan_stone', 99.2, 35, foot=(4, 1), wtex=SG.boulder('yongan_stone', '永安社區'), hires=True, tag='yongan_stone', info=story('sign_entrance'))
WD.put('km27', 88.4, 32, foot=(1, 1), wtex=SG.km_post('km27', '27K'), hires=True, tag='km27')
# ============================================================ 塗潭道路：土虱頭觀景臺
WD.put(TL.CUSTOM + 'Telescope.png', 79, 66, foot=(1, 1), fade=True, tag='spyglass',
       im=pix(img(TL.CUSTOM + 'Telescope.png'), 32, (26, 30)),
       info=story('spyglass'), script='res://scripts/story/Spyglass.gd',
       vars=dict(stamp_id='turtle_island', focus_x=float(L.TURTLE_FOCUS[0] * 32), focus_y=float(L.TURTLE_FOCUS[1] * 32)))
WD.put('City_Props_Bench_1', 77, 69, foot=(2, 1))
sign('tushitou', '土虱頭觀景臺', 77, 64, 'wood')
# ============================================================ 千島湖觀景臺：木棧台、三塊年代石碑（要照時間順序摸）
WD.put('old_lookout_deck', 56, 99, foot=(5, 2), wtex=OLD + 'tea_lookout_deck.png')
anchor('lookout', 60, 101)
for i, yr in enumerate((1979, 1987, 1998)):
    WD.put(TL.CUSTOM + 'StoneStele.png', 59.6 + i * 1.9, 96 if i == 1 else 97, foot=(1, 1), tag='stele_%d' % yr,
           im=PA.year_stele(yr), info=story('stele_%d' % yr), script='res://scripts/story/YearStele.gd',
           vars=dict(year=yr))
sign('qiandao', '千島湖觀景臺', 68, 90, 'wood', 'sign_qiandao')
# ============================================================ 岔路口
WD.put('Farmer_House_2', 66, 113, foot=(10, 4), kind='house', fade=True, light=dict(at=(18, -20), r=52, color='warm', kind='window'))
WD.put('Farmer_House_1', 81.5, 112, foot=(8, 4), kind='house', fade=True, light=dict(at=(-14, -18), r=44, color='warm', kind='window'))
WD.put('old_stall_blue', 79, 116, foot=(2, 1), wtex=OLD + 'town_stall_blue.png')
sign('tutan', '塗潭', 78.8, 119, 'blue')
# ============================================================ 八卦茶園
WD.put('Farmer_House_1', 50.5, 119, foot=(8, 4), kind='house', fade=True, light=dict(at=(-14, -18), r=44, color='warm', kind='window'))
WD.put('City_Props_Hanging_Clothes_1', 56.5, 119, foot=(4, 1))
sign('bagua', '八卦茶園', 60, 121, 'wood', 'sign_bagua')
WD.put('City_Props_Bench_1', 46.6, 104, foot=(2, 1))
sign('eyu', '鱷魚島', 21.5, 132, 'wood', 'sign_eyu')
WD.put('City_Props_Bench_1', 24.5, 134, foot=(2, 1))
# ============================================================ 塗潭：福德宮、紅磚廢墟
WD.put(TL.CUSTOM + 'LandGodShrine.png', 103, 110, foot=(3, 2), fade=True, info=story('temple_tutan'), tag='temple_tutan',
       im=pix(img(TL.CUSTOM + 'LandGodShrine.png').transpose(Image.FLIP_LEFT_RIGHT), 48, (56, 77)), light=dict(at=(0, -20), r=52, color='red', kind='shrine'))
# ============================================================ 勝安宮
WD.put(TL.CUSTOM + 'LandGodShrine.png', 115, 86, foot=(5, 3), fade=True, info=story('temple_shengan'), tag='temple_shengan', kind='house',
       im=pix(img(TL.CUSTOM + 'LandGodShrine.png'), 56, (92, 126)), light=dict(at=(0, -34), r=70, color='red', kind='shrine'))
# ============================================================ 永安景觀步道
sign('trail_n', '永安景觀步道', 104, 129, 'wood', 'sign_trail_n')
anchor('azalea1', 101, 133)
anchor('azalea2', 102, 140)
anchor('azalea3', 109, 149)
anchor('azalea4', 122, 156)
WD.put('plant_taro', 98.4, 137, foot=(1, 1), tag='plant_taro', im=PA.giant_taro(),
       info=story('plant_taro'), script=STORY, vars=dict(stamp_id='plant_taro'))
WD.put('plant_fern', 104.5, 145, foot=(1, 1), kind='tree', fade=True, tag='plant_fern', im=PA.tree_fern(),
       info=story('plant_fern'), script=STORY, vars=dict(stamp_id='plant_fern'), sway=0.8)
WD.put('stone_tudigong', 115, 152, foot=(1, 1), tag='tudigong_lake', im=PA.stone_tudigong(2),
       info=story('tudigong_lake'), script=STORY, vars=dict(stamp_id='tudigong_lake'),
       light=dict(at=(0, -8), r=30, color='red', kind='tudigong'))
sign('trail_s', '步道南口', 129.5, 158, 'wood', 'sign_trail_s')
WD.put('City_Props_Bench_1', 126, 158, foot=(2, 1))
WD.put('Vehicles_Boat_1_Down_1', L.RAFT_X1 + 2.5, L.RAFT_Y + 2, foot=(0, 0), block=False, reserve=0, shadow=False)

# ============================================================ 路邊的東西：反光鏡（急彎外側）、電線桿、路燈
def roadside(points, width, dist, off, side):
    """沿著路走 dist 格，往左（1）／右（-1）離開路邊 off 格的那一點"""
    x, y, nx, ny, s = TR.resample(TR.px(points), 4.0)
    i = min(len(s) - 1, int(np.searchsorted(s, dist * T)))
    o = (width / 2 + off) * T * side
    return (x[i] + nx[i] * o) / T - 0.5, (y[i] + ny[i] * o) / T - 0.5


def hairpins(points, width):
    """轉得最急的地方（曲率大），回傳外側的位置"""
    x, y, nx, ny, s = TR.resample(TR.px(points), 4.0)
    ang = np.unwrap(np.arctan2(ny, nx))
    k = np.zeros_like(ang)
    w = 10
    k[w:-w] = ang[2 * w:] - ang[:-2 * w]
    out, last = [], -999
    for i in np.argsort(-np.abs(k)):
        if abs(k[i]) < 1.25:
            break
        if all(abs(s[i] - s[j]) > 12 * T for j in out):
            out.append(i)
    res = []
    for i in out:
        side = -1 if k[i] > 0 else 1                 # 彎道外側
        o = (width / 2 + 0.95) * T * side
        res.append(((x[i] + nx[i] * o) / T - 0.5, (y[i] + ny[i] * o) / T - 0.5))
    return res


def ok_spot(tx, ty):
    x, y = int(round(tx)), int(round(ty))
    return 2 <= x < W - 2 and 3 <= y < H - 2 and not (WAY | L.paths | L.plaza | L.clearings)[y, x] and not water[y, x] and not wall_t[y, x]


MIRROR = SG.mirror()
nm = 0
for pts, wd in L.LANES[:3]:
    for (tx, ty) in hairpins(pts, wd):
        if ok_spot(tx, ty):
            WD.put('mirror', round(tx * 2) / 2, int(round(ty)), foot=(1, 1), im=MIRROR, tag=None, reserve=0)
            nm += 1
for pts, wd in ((L.TUTAN_LN, 2.5), (L.LOST_LN, 2.5), (L.BAGUA_LN, 2.4), (L.TUTAN_RD, 2.5), (L.ZHITAN_LN, 2.5)):
    total = TR.resample(TR.px(pts), 4.0)[4][-1] / T
    for k, dist in enumerate(np.arange(7, total - 4, 15)):
        for side in ((1, -1) if k % 2 else (-1, 1)):
            tx, ty = roadside(pts, wd, dist, 0.9, side)
            if ok_spot(tx, ty) and not WD.reserved[int(round(ty)), int(round(tx))] or (ok_spot(tx, ty) and not WD.block[int(round(ty)), int(round(tx))]):
                if k % 2:
                    WD.put('City_Props_Street_Lamp_1', int(round(tx)), int(round(ty)), foot=(1, 1), fade=True, light=LAMP, reserve=0)
                else:
                    WD.put('City_Props_Electric_Pole_1', int(round(tx)), int(round(ty)), foot=(1, 1), fade=True, reserve=0)
                break
# 停在路邊的車
for n, tx, ty in (('Vehicles_Car_Left_1', 79.4, 70), ('Vehicles_Car_Right_3', 79.6, 102)):
    WD.put(n, tx, ty, foot=(4, 1), block=True) if ok_spot(tx, ty) or n.endswith('Left_1') else None

# lake life: lily pads in the shallows, driftwood, rocks
def water_less(name):
    """Lily pads etc. are drawn on a water tile; drop the water so they sit on any water."""
    a = np.asarray(img(single(name))).copy()
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    wat = (b > r + 60) & (g > r + 40) & (abs(g - b) < 40)
    a[wat, 3] = 0
    return Image.fromarray(a)


LILY = [water_less('Terrains_and_Fences_Props_Water_%d' % i) for i in (2, 3, 4, 5, 7, 8, 10)]
shallow = L.lake & ~L.deep & ~binary_dilation(~L.lake, iterations=1)
ys, xs = np.nonzero(shallow & (L.N1 > 0.55))
for i in R.choice(len(ys), size=min(60, len(ys)), replace=False):
    stamp(LILY[int(R.integers(0, len(LILY)))], xs[i] * T, ys[i] * T)
ys, xs = np.nonzero(L.lake & L.deep)
for i in R.choice(len(ys), size=12, replace=False):
    stamp(water_less('Camping_Floating_Wood_%d' % int(R.integers(1, 4))), xs[i] * T, ys[i] * T)

WD.anchors['sunken_rect'] = SUNK_BOX   # art px

# 地名 → 走得到的一格（名字和說明在 scripts/maps/Places.gd）。小地圖、左上角地名、直接過去都用這份
PLACE_AT = dict(zhitan=(156, 91), school=(183, 96), lost_village=(195, 111), tea_hill=(199, 86), tea_shop=(214, 110), pier=(174, 113), orange=(194, 113), tea_factory=(175, 76),
                ganjiao=(145, 67), shuidiliao=(211, 17), old_trail=(211, 9), entrance=(97, 34), tushitou=(76, 67), qiandao=(60, 101),
                fork=(75, 110), bagua=(52, 122), crocodile=(23, 134), tutan=(103, 112), shengan=(115, 88), trail_north=(100, 129), trail_south=(130, 160),
                rd_highway_w=(120, 18), rd_highway_e=(180, 4), rd_tutan=(65, 50), rd_zhitan=(172, 53), rd_lake=(132, 84))

WD.reserved |= binary_dilation(WD.walk_extra, iterations=3)
# keep story anchors clear of trees
for name, av in list(WD.anchors.items()) + list(PLACE_AT.items()):
    if len(av) != 2 or name in ('sunken_focus', 'turtle_focus'):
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


keep_clear = L.way | L.beach
SHADE_T = L.SHADE
PLAYABLE = binary_dilation(L.way | L.open_land, iterations=1) & ~water_t       # 走得到的地方（粗略）
near_way = binary_dilation(PLAYABLE, iterations=6)


def canopy_ok(name, tx, ty, allow=0.15):
    w, h = img(single(name)).size
    x0, x1 = int(tx - w / 32 + 0.5), int(tx + w / 32)
    y0 = int(ty - h / 16) + 2
    reg = keep_clear[max(0, y0):ty + 1, max(0, x0):x1 + 1]
    return reg.mean() <= allow if reg.size else True


ROUND = CAMP_GREEN + OAKS                                        # 相思樹、樟樹那種圓圓的闊葉樹
SMALL = ['Tree_Oak_Green_Small', 'Tree_Oak_Blue_Green_Small', 'Tree_Birch_Green_Small', 'Tree_Pine_Green_Small']
solid = WD.block & ~water
free_for_trees = ~WD.reserved & ~water & ~WD.block & ~L.way & ~GI['sand']
free_for_trees &= ~binary_dilation(water, iterations=1)
dense = free_for_trees & L.forest
for (fx, fy) in poisson(dense, 1.85):
    tx, ty = int(fx), int(fy)
    high = np.clip((L.Z[ty, tx] - 380) / 120.0, 0, 1)            # 越高越多針葉樹（北宜公路那一帶的柳杉）
    if R.random() < 0.06 + 0.62 * high:
        pool = PINES
    else:
        pool = ROUND
    name = pool[int(R.integers(0, len(pool)))]
    if R.random() < 0.010:
        name = CAMP_WARM[int(R.integers(0, len(CAMP_WARM)))]
    if near_way[ty, tx] and not canopy_ok(name, tx, ty):
        name = SMALL[int(R.integers(0, len(SMALL)))]
        if not canopy_ok(name, tx, ty, 0.0):
            continue
    WD.put(name, tx, ty, foot=(1, 1), kind='tree', fade=True, reserve=0, dx=int(R.integers(-4, 5)), dy=int(R.integers(-3, 4)), grid=True,
           sway=float(0.55 + 0.4 * R.random()))

# sparse trees & groves on open land
sparse = free_for_trees & ~L.forest & (L.N2 > 0.56)
for (fx, fy) in poisson(sparse, 3.0):
    tx, ty = int(fx), int(fy)
    if WD.reserved[ty, tx]:
        continue
    pool = ROUND + (BANANA if 80 < ty < 130 and tx > 90 else [])
    nm = pool[int(R.integers(0, len(pool)))]
    if not canopy_ok(nm, tx, ty, 0.0):
        nm = SMALL[int(R.integers(0, len(SMALL)))]
        if not canopy_ok(nm, tx, ty, 0.0):
            continue
    WD.put(nm, tx, ty, foot=(1, 1), kind='tree', fade=True, reserve=0, grid=True, sway=float(0.55 + 0.4 * R.random()))

# bushes along the forest edge, on the slope below the roads and around the meadows
edge = binary_dilation(L.forest, iterations=2) & ~L.forest
slope = L.forest & binary_dilation(L.way, iterations=5)
bush_ok = free_for_trees & ~WD.reserved & (edge | slope | (~L.forest & (L.N1 > 0.62)))
for (fx, fy) in poisson(bush_ok, 2.3):
    tx, ty = int(fx), int(fy)
    if keep_clear[ty, tx] or WD.block[ty, tx]:
        continue
    WD.put(BUSHES[int(R.integers(0, len(BUSHES)))], tx, ty, foot=(1, 1), kind='bush', reserve=0, grid=True,
           dx=int(R.integers(-3, 4)), sway=0.35)

WD.block |= L.forest & ~L.paths & ~L.way & ~WD.walk_extra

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


scatter_ok = (~WD.block | L.forest) & ~water & ~WAY & ~L.plaza & ~tea_field & ~WD.walk_extra & ~wall_t & ~rail_t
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
near_path = binary_dilation(GI['dirt'] | L.paths, iterations=1) & grass_free & ~L.forest
DIRT_SPOTS = [n for n in ['Terrains_and_Fences_Props_Dirt_%d' % i for i in range(1, 31)] if brown(n)]
if DIRT_SPOTS:
    scatter(near_path, 0.07, DIRT_SPOTS)
scatter(GI['dirt'] & scatter_ok, 0.035, PEBBLES)
# forest floor: mushrooms, fallen twigs
ffloor = binary_dilation(L.forest, iterations=1) & grass_free
scatter(ffloor & near_way, 0.045, MUSH)
scatter(ffloor & near_way, 0.05, STICKS)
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


# 走得到的範圍（從出生點走一遍），樹要不要做成會動的圖就看玩家會不會走到它後面
from collections import deque
_sx, _sy = WD.anchors['spawn']
REACH = np.zeros_like(walk)
_q = deque([(int(_sx), int(_sy))])
REACH[int(_sy), int(_sx)] = True
while _q:
    _x, _y = _q.popleft()
    for _dx, _dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        _nx, _ny = _x + _dx, _y + _dy
        if 0 <= _nx < W and 0 <= _ny < H and walk[_ny, _nx] and not REACH[_ny, _nx]:
            REACH[_ny, _nx] = True
            _q.append((_nx, _ny))


def decide_bake():
    """樹林深處的樹直接烤進地圖；會擋到玩家的、路北邊看得到樹身的，才留成獨立的圖（會搖、會變透明）。"""
    trees = [p for p in WD.props if p.kind in ('tree', 'bush') and not p.info and not p.script]
    for p in WD.props:
        p.bake = False
    grid = {}
    for p in trees:
        x0, y0, x1, y1 = p.rect
        tx0, tx1 = max(0, (x0 + 5) // T), min(W - 1, (x1 - 6) // T)
        ty0, tb = max(0, (y0 + 6) // T), min(H - 1, (p.ay - 1) // T)
        behind = REACH[ty0:tb, tx0:tx1 + 1].any()
        front = REACH[tb:min(H, tb + 4), tx0:tx1 + 1].any()
        p.bake = not (behind or front)
    CELL = 96
    for p in WD.props:
        x0, y0, x1, y1 = p.rect
        for gx in range(x0 // CELL, x1 // CELL + 1):
            for gy in range(y0 // CELL, y1 // CELL + 1):
                grid.setdefault((gx, gy), []).append(p)
    # 站在獨立圖「前面」的樹也要跟著獨立，不然前後會顛倒；往外推三層就好，再遠看不出來
    front = [p for p in WD.props if not p.bake]
    for _ in range(3):
        nxt = []
        for s in front:
            sx0, sy0, sx1, sy1 = s.rect
            seen = set()
            for gx in range(sx0 // CELL, sx1 // CELL + 1):
                for gy in range(sy0 // CELL, sy1 // CELL + 1):
                    for b in grid.get((gx, gy), ()):
                        if not b.bake or id(b) in seen:
                            continue
                        seen.add(id(b))
                        bx0, by0, bx1, by1 = b.rect
                        if bx0 + 6 < sx1 and sx0 + 6 < bx1 and by0 + 8 < sy1 and sy0 < by1 and b.ay > s.ay:
                            b.bake = False
                            nxt.append(b)
        front = nxt
        if not front:
            break


decide_bake()
for p in WD.props:                       # 每棵樹整棵用同一個明暗，才不會一半亮一半暗
    if p.kind in ('tree', 'bush') and not p.wtex:
        p.shade = float(np.round(SHADE_T[min(H - 1, max(0, (p.ay - 1) // T)), min(W - 1, max(0, p.ax // T))] * 14) / 14)


# ===================================================================== shadows (sun high in the upper left)
def _shadows(rgb):
    acc = np.zeros((PH, PW), np.float32)
    for p in WD.props:
        if not p.shadow:
            continue
        a = np.asarray(p.im)[..., 3] > 100
        x0, y0, _, _ = p.rect
        if p.kind == 'tree':
            if not p.bake:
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


KEEP_LIT = WPX | HW_PX | binary_dilation(P.up(L.plaza))
painted(lambda rgb: TR.apply_shade(rgb, KEEP_LIT))
SHADOW = painted(_shadows)


def tinted(p):
    if p.shade == 1.0:
        return p.im
    a = np.asarray(p.im).astype(np.float32).copy()
    a[..., :3] = np.clip(a[..., :3] * TR.shade_rgb(p.shade), 0, 255)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


baked = sorted([p for p in WD.props if p.bake], key=lambda p: p.ay)
for p in baked:
    x0, y0, _, _ = p.rect
    im_ = tinted(p)
    if x0 < 0 or y0 < 0:
        im_ = im_.crop((max(0, -x0), max(0, -y0), im_.size[0], im_.size[1]))
    can.alpha_composite(im_, (max(0, x0), max(0, y0)))
can = SK.jade_recolor(can, water)
WATER_ALL = water

if __name__ == '__main__':
    can.save(TL.os.path.join(TL.HERE, 'out_ground.png'))
    prev = can.copy()
    for p in sorted([p for p in WD.props if not p.bake], key=lambda p: p.ay):
        x0, y0, _, _ = p.rect
        im_ = tinted(p) if p.kind in ('tree', 'bush') else p.im
        prev.alpha_composite(im_.crop((max(0, -x0), max(0, -y0), im_.size[0], im_.size[1])), (max(0, x0), max(0, y0)))
    prev.save(TL.os.path.join(TL.HERE, 'out_preview.png'))
    print('props', len(WD.props), 'sprites', sum(not p.bake for p in WD.props), 'baked', len(baked), 'lights', len(WD.lights))
