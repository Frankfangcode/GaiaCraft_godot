"""Write the Godot side: ground.png, props atlas, WorldMap.tscn, collision JSON, anchors, lights."""
import json, os, hashlib, shutil
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
import compose as C
from compose import WD, T
import layout as L

OUT = os.environ.get('WORLDGEN_OUT', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'godot'))
RES_DIR = 'res://assets/maps/world'
os.makedirs(OUT + '/assets/maps/world', exist_ok=True)
os.makedirs(OUT + '/scenes/maps', exist_ok=True)
os.makedirs(OUT + '/data/maps', exist_ok=True)
S = 2            # world px per art px
OFF = -16        # base offset so tile centres sit on the 32 px movement grid
OYW = L.OY * T * S   # rows added above the old map edge: world y stays the same for everything else


def wpos(ax, ay):
    return ax * S + OFF, ay * S + OFF - OYW


# ---------------------------------------------------------------- ground
# 收成 256 色：畫面更像像素畫，網頁版也少下載 4–5 MB
C.can.convert('RGB').quantize(256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(OUT + '/assets/maps/world/ground.png', optimize=False)

# ---------------------------------------------------------------- 手冊用的小地圖（一格 = 3 px）
prev = C.can.copy()
for p in sorted([p for p in WD.props if not p.bake], key=lambda p: p.ay):
    x0, y0, _, _ = p.rect
    im_ = C.tinted(p) if p.kind in ('tree', 'bush') else p.im
    prev.alpha_composite(im_.crop((max(0, -x0), max(0, -y0), im_.size[0], im_.size[1])), (max(0, x0), max(0, y0)))
prev.convert('RGB').resize((L.W * 3, L.H * 3), Image.LANCZOS).save(OUT + '/assets/maps/world/minimap.png')

# ---------------------------------------------------------------- water effect map (half art resolution)
#   R = distance from the shore into the water (0..1 over 48 art px) — drives foam lines and depth shimmer
#   G = the sunken village zone (soft)      B = running water (river / stream)      A = water
GI = C.GI
d = np.clip(GI['d_in'] / 48.0, 0, 1)
wm = np.zeros((C.PH, C.PW, 4), np.float32)
wm[..., 0] = d
wm[..., 1] = GI['sunk']
wm[..., 2] = np.kron(GI['river'] & ~L.lake, np.ones((T, T), np.float32))
wm[..., 3] = GI['wpx']
wm[..., 2] = gaussian_filter(wm[..., 2], 3.0)
half = (wm.reshape(C.PH // 2, 2, C.PW // 2, 2, 4).mean(axis=(1, 3)) * 255).astype(np.uint8)
Image.fromarray(half, 'RGBA').save(OUT + '/assets/maps/world/water_fx.png')

# ---------------------------------------------------------------- atlas
sprites = [p for p in WD.props if not p.bake]
uniq = {}
keys = {}
for p in sprites:
    if p.wtex:
        continue
    k = hashlib.md5(p.im.tobytes() + bytes(str(p.im.size), 'ascii')).hexdigest()
    uniq.setdefault(k, p.im)
    keys[id(p)] = k
items = sorted(uniq.items(), key=lambda kv: -kv[1].size[1])
AW = 1024
PAD = 3          # room for the wind shader to nudge rows sideways without touching a neighbour
x = y = rowh = 0
regions = {}
for k, im in items:
    w, h = im.size
    if x + w + PAD > AW:
        x, y, rowh = 0, y + rowh + PAD, 0
    regions[k] = (x, y, w, h)
    x += w + PAD
    rowh = max(rowh, h)
AH = y + rowh
atlas = Image.new('RGBA', (AW, AH))
for k, im in items:
    rx, ry, w, h = regions[k]
    atlas.alpha_composite(im, (rx, ry))
atlas.save(OUT + '/assets/maps/world/props.png')

# ---------------------------------------------------------------- tscn
sub = []
ext = [
    ('Texture2D', RES_DIR + '/ground.png', 'ground'),
    ('Texture2D', RES_DIR + '/props.png', 'atlas'),
    ('Script', 'res://scripts/MapPropInfo.gd', 'info_script'),
    ('Script', 'res://scripts/maps/WorldProps.gd', 'fader'),
    ('Script', 'res://scripts/maps/SunkenViewpoint.gd', 'viewpoint'),
    ('Shader', 'res://scripts/maps/water_fx.gdshader', 'water_shader'),
    ('Texture2D', RES_DIR + '/water_fx.png', 'water_mask'),
    ('Shader', 'res://scripts/maps/sway.gdshader', 'sway_shader'),
]
script_id = {}
for p in sprites:
    if p.script and p.script not in script_id:
        script_id[p.script] = 'story_%d' % len(script_id)
        ext.append(('Script', p.script, script_id[p.script]))
os.makedirs(OUT + '/assets/maps/world/landmarks', exist_ok=True)
land_id = {}
for p in sprites:
    if p.wtex and p.wtex not in land_id:
        fn = os.path.basename(p.wtex)
        shutil.copy(p.wtex, OUT + '/assets/maps/world/landmarks/' + fn)
        land_id[p.wtex] = 'lm_%d' % len(land_id)
        ext.append(('Texture2D', RES_DIR + '/landmarks/' + fn, land_id[p.wtex]))
atl_id = {}
for i, (k, (rx, ry, w, h)) in enumerate(regions.items()):
    atl_id[k] = 'at_%d' % i
    sub.append('[sub_resource type="AtlasTexture" id="at_%d"]\natlas = ExtResource("atlas")\nregion = Rect2(%d, %d, %d, %d)\n' % (i, rx, ry, w, h))
sub.append('[sub_resource type="ShaderMaterial" id="sway_tree"]\nshader = ExtResource("sway_shader")\nshader_parameter/strength = 1.0\n')
sub.append('[sub_resource type="ShaderMaterial" id="sway_bush"]\nshader = ExtResource("sway_shader")\nshader_parameter/strength = 0.6\nshader_parameter/still_px = 3.0\n')


def esc(s):
    return s.replace('\\', '\\\\').replace('"', '\\"')


def gdval(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v)
    return '"%s"' % esc(str(v))


nodes = []
nodes.append('[node name="WorldMap" type="Node2D"]\ny_sort_enabled = true\n')
nodes.append('[node name="Base" type="Sprite2D" parent="."]\nz_index = -10\ntexture_filter = 1\nposition = Vector2(%d, %d)\nscale = Vector2(%d, %d)\ntexture = ExtResource("ground")\ncentered = false\n' % (OFF, OFF - OYW, S, S))
mw, mh = L.W * T * S, L.H * T * S
sub.append('[sub_resource type="ShaderMaterial" id="water_fx_mat"]\nshader = ExtResource("water_shader")\nshader_parameter/water_mask = ExtResource("water_mask")\nshader_parameter/rect_px = Vector2(%d, %d)\n' % (mw, mh))
nodes.append('[node name="WaterFX" type="ColorRect" parent="."]\nz_index = -8\nmaterial = SubResource("water_fx_mat")\noffset_left = %d.0\noffset_top = %d.0\noffset_right = %d.0\noffset_bottom = %d.0\nmouse_filter = 2\n' % (OFF, OFF - OYW, OFF + mw, OFF - OYW + mh))
vx, vy = WD.anchors['sunken_view']
fx, fy = WD.anchors['sunken_focus']
nodes.append('[node name="SunkenViewpoint" type="Node2D" parent="."]\nposition = Vector2(%d, %d)\nscript = ExtResource("viewpoint")\nfocus = Vector2(%d, %d)\n' % (round(vx * 32), round((vy - L.OY) * 32), round(fx * 32), round((fy - L.OY) * 32)))
nodes.append('[node name="Props" type="Node2D" parent="."]\ny_sort_enabled = true\nscript = ExtResource("fader")\n')
INFO_NODE = {'shrine': 'tea_shrine', 'farmstead': 'tea_farmstead', 'tea_shop': 'town_tea_shop', 'ruin': 'lake_obj_05',
             'bulletin': 'lake_obj_12', 'telescope': 'tea_lookout_deck'}
counter = {}
fp_i = 0
for p in sorted(sprites, key=lambda p: (p.ay, p.ax)):
    wx, wy = wpos(p.ax, p.ay)
    w, h = p.im.size
    base = (p.tag or p.name.split('/')[-1].replace('.png', '')).replace(' ', '_')
    base = ''.join(ch if ch.isalnum() or ch == '_' else '_' for ch in base)[:40]
    counter[base] = counter.get(base, 0) + 1
    name = base if counter[base] == 1 and p.tag else '%s_%d' % (base, counter[base])
    sc = S
    if p.wtex:
        tex = 'ExtResource("%s")' % land_id[p.wtex]
        w, h = Image.open(p.wtex).size
        sc = 1
    else:
        tex = 'SubResource("%s")' % atl_id[keys[id(p)]]
    if p.info or p.script:
        name = INFO_NODE.get(p.tag, name)
        fw, fh = p.foot
        fx0 = int(np.floor((p.ax - T / 2) / T - fw / 2 + 0.5))
        cx = ((fx0 + fw / 2) * T) * S + OFF - wx
        sub.append('[sub_resource type="RectangleShape2D" id="fp_%d"]\nsize = Vector2(%d, %d)\n' % (fp_i, max(1, fw) * 32, max(1, fh) * 32))
        info = p.info or {'title': '', 'desc': ''}
        extra = ''.join('%s = %s\n' % (k, gdval(v)) for k, v in p.vars.items())
        script = 'ExtResource("%s")' % (script_id[p.script] if p.script else 'info_script')
        nodes.append('[node name="%s" type="StaticBody2D" parent="Props"]\nposition = Vector2(%d, %d)\ncollision_mask = 0\nscript = %s\ninfo_title = "%s"\ninfo_description = "%s"\n%s' % (name, wx, wy, script, esc(info['title']), esc(info['desc']), extra))
        nodes.append('[node name="Artwork" type="Sprite2D" parent="Props/%s"]\ntexture_filter = 1\nscale = Vector2(%d, %d)\ntexture = %s\ncentered = false\noffset = Vector2(%d, %d)\n' % (name, sc, sc, tex, -(w // 2), -h))
        nodes.append('[node name="Footprint" type="CollisionShape2D" parent="Props/%s"]\nposition = Vector2(%d, %d)\nshape = SubResource("fp_%d")\n' % (name, cx, -max(1, fh) * 16, fp_i))
        fp_i += 1
        continue
    meta = '\nmetadata/fade = true' if p.fade else ''
    mat = ''
    if p.sway > 0 and not p.wtex:
        mat = '\nmaterial = SubResource("%s")' % ('sway_tree' if p.kind == 'tree' else 'sway_bush')
    if p.kind in ('tree', 'bush') and p.shade != 1.0:
        cr, cg, cb = C.TR.shade_rgb(p.shade)
        mat += '\nself_modulate = Color(%.3f, %.3f, %.3f, 1)' % (cr, cg, cb)
    nodes.append('[node name="%s" type="Sprite2D" parent="Props"]\nposition = Vector2(%d, %d)\ntexture_filter = 1\nscale = Vector2(%d, %d)\ntexture = %s\ncentered = false\noffset = Vector2(%d, %d)%s%s\n' % (name, wx, wy, sc, sc, tex, -(w // 2), -h, meta, mat))

head = '[gd_scene load_steps=%d format=3]\n\n' % (len(ext) + len(sub) + 1)
for t, path, i in ext:
    head += '[ext_resource type="%s" path="%s" id="%s"]\n' % (t, path, i)
open(OUT + '/scenes/maps/WorldMap.tscn', 'w', encoding='utf-8').write(head + '\n' + '\n'.join(sub) + '\n' + '\n'.join(nodes))

# ---------------------------------------------------------------- collision grid (cell = one tile = 32 world px)
rows = [''.join('.' if WD.walk[y, x] else '#' for x in range(L.W)) for y in range(L.H)]
json.dump({'cell': 32, 'w': L.W, 'h': L.H, 'legend': {'.': 'free', '#': 'blocked'}, 'rows': rows},
          open(OUT + '/data/maps/TownMapScene.json', 'w'))

# ---------------------------------------------------------------- anchors in world coords (tile centre)
anch = {}
for k, v in WD.anchors.items():
    if len(v) == 2:
        anch[k] = [round(v[0] * 32), round((v[1] - L.OY) * 32)]
sx0, sy0, sx1, sy1 = WD.anchors['sunken_rect']
anch['sunken_rect'] = [sx0 * S + OFF, sy0 * S + OFF - OYW, (sx1 - sx0) * S, (sy1 - sy0) * S]
anch['map_size'] = [L.W * 32, L.H * 32]
os.makedirs(OUT + '/map-source', exist_ok=True)
json.dump(anch, open(OUT + '/map-source/world_anchors.json', 'w'), indent=1)

# ---------------------------------------------------------------- night lights + surface kinds (footsteps, minimap)
lights = []
for l in WD.lights:
    lx, ly = wpos(l['x'], l['y'])
    lights.append({'x': int(lx), 'y': int(ly), 'r': int(l['r'] * S), 'color': l['color'], 'kind': l['kind']})
# surface per tile: g grass, d dirt, s sand, r road, w water, p planks, c cobble, t tea soil, f forest floor
surf = np.full((L.H, L.W), 'g', dtype='<U1')
surf[L.forest] = 'f'
surf[GI['dirt']] = 'd'
surf[C.tea_field] = 't'
surf[GI['sand']] = 's'
surf[L.plaza] = 'c'
surf[C.WAY] = 'r'
surf[C.water] = 'w'
surf[WD.walk_extra] = 'p'
json.dump({'lights': lights, 'surface': [''.join(r) for r in surf], 'cell': 32, 'origin': [OFF, OFF - OYW],
           'focus': {'sunken': anch['sunken_focus'], 'turtle_island': anch['turtle_focus']},
           'places': {k: [x * 32, y * 32] for k, (x, y) in C.PLACE_AT.items()},
           'start': {'spawn': anch['spawn'], 'coco_marker': [anch['coco'][0] - 32, anch['coco'][1]]},
           'vistas': [[[ax * 32, ay * 32], [bx * 32, by * 32]] for (ax, ay), (bx, by) in
                      (((166, 92), (178, 104)), ((50, 118), (38, 128)), ((116, 92), (132, 100)), ((158, 86), (172, 88)), ((176, 60), (166, 74)), ((94, 38), (88, 46)))]},
          open(OUT + '/data/maps/world_meta.json', 'w'), ensure_ascii=False)

# water tint for the sunken village: the clean shallow-water colour, shaped like the village zone,
# so a high water level simply "fills in" the lake over the houses.
import ground as G
shallow = G.WATER[2]
zone = gaussian_filter(L.SUNKEN_ZONE.astype(float), 1.6)
zone_img = Image.fromarray(np.clip(zone * 255, 0, 255).astype(np.uint8)).resize((L.W * T, L.H * T), Image.BILINEAR)
za = np.asarray(zone_img).astype(float) / 255.0
za *= GI['wpx']
w, h = (sx1 - sx0), (sy1 - sy0)
tint = np.zeros((h, w, 4), np.uint8)
tint[..., 0], tint[..., 1], tint[..., 2] = shallow
tint[..., 3] = (np.clip(za[sy0:sy1, sx0:sx1] * 1.15, 0, 1) * 255).astype(np.uint8)
Image.fromarray(tint).save(OUT + '/assets/maps/world/sunken_tint.png')

print('sprites', len(sprites), 'unique', len(uniq), 'atlas', atlas.size, 'nodes', len(nodes), 'lights', len(lights), 'story scripts', len(script_id))
print('ground bytes', os.path.getsize(OUT + '/assets/maps/world/ground.png'), 'atlas bytes', os.path.getsize(OUT + '/assets/maps/world/props.png'),
      'waterfx bytes', os.path.getsize(OUT + '/assets/maps/world/water_fx.png'))
