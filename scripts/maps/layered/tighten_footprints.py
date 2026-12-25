"""Shrink every prop's collision footprint to the pixels that are actually opaque at the bottom of its sprite.
The generators give a footprint = (fw * sprite width) centred under the sprite; for trees/palms/signs that is far
wider than the trunk, so the player bumps into invisible walls. Here we look at the alpha of the bottom `fh` rows,
take the horizontal extent of opaque pixels (with a small margin) and rewrite the Footprint size/position in the
generated *Layered.tscn plus the matching manifest. Run after build_layered.py / compose_world.py.
usage: tighten_footprints.py [world] [water] [tea] [lake] [south] [town]   (default: world water)"""
import json, re, sys
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
A = ROOT / 'assets/maps/layered-v2'
MARGIN = 2          # px kept outside the opaque extent
MIN_W = 12
SCENES = {
    'world': ('world', 'scenes/maps/TownMapLayered.tscn', 'data/maps/layered/World.json'),
    'water': ('water', 'scenes/maps/WatermapLayered.tscn', 'data/maps/layered/WatermapScene.json'),
    'town': ('town', 'scenes/maps/TownMapLayered_tile.tscn', None),
    'tea': ('tea', 'scenes/maps/TeaHillLayered.tscn', 'data/maps/layered/TeaHillScene.json'),
    'lake': ('lake', 'scenes/maps/LakeshoreLayered.tscn', 'data/maps/layered/LakeshoreScene.json'),
    'south': ('south', 'scenes/maps/SouthShoreLayered.tscn', 'data/maps/layered/SouthShoreScene.json'),
}

def tight(img_path: Path, fh: int, fw_px: int, w: int):
    a = np.asarray(Image.open(img_path).convert('RGBA'))[..., 3] > 40
    band = a[max(0, a.shape[0] - fh):, :]
    cols = np.where(band.any(axis=0))[0]
    if len(cols) == 0:
        return fw_px, 0.0
    x0, x1 = max(0, cols.min() - MARGIN), min(a.shape[1] - 1, cols.max() + MARGIN)
    extent = max(MIN_W, x1 - x0 + 1)
    new_w = min(extent, fw_px)                       # never grow beyond the generator's box
    centre = (x0 + x1 + 1) / 2.0 - a.shape[1] / 2.0  # offset from sprite centre
    if extent > fw_px:                               # generator box already narrower (roof overhang): keep it centred
        centre = 0.0
    return int(round(new_w)), round(centre, 1)

OVERRIDES = json.load(open(Path(__file__).parent / 'footprints.json'))
DIRT_FRACTION = 0.35

def on_dirt(base: Image.Image, base_off: tuple, rect: tuple) -> bool:
    """True when most of the base pixels under `rect` (world px) are bare dirt path (tan hue)."""
    x0, y0, x1, y1 = [int(round(v)) for v in rect]
    crop = base.crop((x0 - base_off[0], y0 - base_off[1], x1 - base_off[0], y1 - base_off[1])).convert('HSV')
    a = np.asarray(crop).astype(np.float32)
    if a.size == 0:
        return False
    h, sv, v = a[..., 0] * 360 / 255, a[..., 1] / 255, a[..., 2] / 255
    dirt = (h < 50) & (sv > 0.15) & (sv < 0.6) & (v > 0.45)
    return dirt.mean() >= DIRT_FRACTION

def strip_key(pid: str) -> str:
    for pre in ('town_', 'tea_', 'lake_', 'south_', 'water_'):
        if pid.startswith(pre):
            return pid[len(pre):]
    return pid

def run(key: str) -> None:
    d, tscn_rel, manifest_rel = SCENES[key]
    tscn = ROOT / tscn_rel
    if not tscn.exists() or manifest_rel is None:
        print('skip', key); return
    manifest = json.load(open(ROOT / manifest_rel))
    text = tscn.read_text()
    base = Image.open(A / d / 'base.png').convert('RGB')
    base_off = tuple(manifest.get('base_offset', [0, 0]))
    changed = 0
    for p in manifest['props']:
        if p.get('deco') or (p.get('nocollide') and not p.get('nocollide_reason')):   # nocollide set by us earlier must be re-applied
            continue
        pid = p['id']
        ov = OVERRIDES.get(pid) or OVERRIDES.get(strip_key(pid))
        # --- multi-rect override (sprite-local px) ---
        if ov and ov.get('rects'):
            node_re = re.compile(r'\[node name="Footprint" type="CollisionShape2D" parent="Props/%s"[^\]]*\]\nposition = Vector2\([^)]*\)\nshape = SubResource\("fp_%s"\)\n' % (re.escape(pid), re.escape(pid)))
            m = node_re.search(text)
            if not m:
                continue
            sub_re = re.compile(r'\[sub_resource type="RectangleShape2D" id="fp_%s"[^\]]*\]\nsize = Vector2\([^)]*\)\n' % re.escape(pid))
            subs, nodes = [], []
            for i, (x0, y0, x1, y1) in enumerate(ov['rects']):
                sid = 'fp_%s' % pid if i == 0 else 'fp_%s_%d' % (pid, i + 1)
                subs.append('[sub_resource type="RectangleShape2D" id="%s"]\nsize = Vector2(%d, %d)\n' % (sid, x1 - x0, y1 - y0))
                cx, cy = -p['w'] / 2 + (x0 + x1) / 2, -p['h'] + (y0 + y1) / 2
                nodes.append('[node name="%s" type="CollisionShape2D" parent="Props/%s"]\nposition = Vector2(%s, %s)\nshape = SubResource("%s")\n' % ('Footprint' if i == 0 else 'Footprint%d' % (i + 1), pid, ('%.1f' % cx).rstrip('0').rstrip('.'), ('%.1f' % cy).rstrip('0').rstrip('.'), sid))
            text = sub_re.sub(lambda mm: ''.join(s_ + '\n' for s_ in subs).rstrip('\n') + '\n', text, count=1)
            text = node_re.sub(lambda mm: ''.join(n_ + '\n' for n_ in nodes).rstrip('\n') + '\n', text, count=1)
            p['fp_rects'] = [[p['x'] - p['w'] / 2 + x0, p['y'] - p['h'] + y0, p['x'] - p['w'] / 2 + x1, p['y'] - p['h'] + y1] for x0, y0, x1, y1 in ov['rects']]
            changed += 1
            continue
        # --- trees / palms standing on a dirt path: let the player walk under the canopy ---
        p['fw0'] = p.get('fw0', p.get('fw', 1.0))      # remember the generator's ratio so re-runs are idempotent
        fh0 = max(8, round(p['h'] * p['foot'])); fw0 = round(p['w'] * p['fw0'])
        is_tree = any(k in pid for k in ('tree', 'palm', 'banyan')) and 'trees_' not in pid
        forced = bool(p.get('nocollide_reason')) or pid in OVERRIDES.get('nocollide', []) or strip_key(pid) in OVERRIDES.get('nocollide', []) \
            or (any(pat in pid for pat in OVERRIDES.get('nocollide_patterns', [])) and 'trees_' not in pid and 'banyan' not in pid)
        if forced or (is_tree and on_dirt(base, base_off, (p['x'] - fw0 / 2, p['y'] - fh0, p['x'] + fw0 / 2, p['y']))):
            node_re = re.compile(r'(\[node name="Footprint" type="CollisionShape2D" parent="Props/%s"[^\]]*\]\n)(position = Vector2\([^)]*\)\n)(shape = SubResource\("fp_%s"\)\n)(disabled = true\n)?' % (re.escape(pid), re.escape(pid)))
            if node_re.search(text):
                text = node_re.sub(lambda mm: mm.group(1) + mm.group(2) + mm.group(3) + 'disabled = true\n', text, count=1)
                p['nocollide'] = True
                p['nocollide_reason'] = 'on dirt path' if not forced else 'override'
                changed += 1
            continue
        fh = fh0
        fw_px = fw0
        img = A / d / 'props' / p['image']
        if not img.exists():
            continue
        new_w, off = tight(img, fh, fw_px, p['w'])
        pid = p['id']
        sub = re.compile(r'(\[sub_resource type="RectangleShape2D" id="fp_%s"[^\]]*\]\nsize = Vector2\()[^,]+, (\d+)\)' % re.escape(pid))
        m = sub.search(text)
        if not m:
            continue
        text = sub.sub(lambda mm: '%s%d, %s)' % (mm.group(1), new_w, mm.group(2)), text, count=1)
        node = re.compile(r'(\[node name="Footprint" type="CollisionShape2D" parent="Props/%s"[^\]]*\]\nposition = Vector2\()[^,]+, ([^)]+)\)' % re.escape(pid))
        text = node.sub(lambda mm: '%s%s, %s)' % (mm.group(1), ('%.1f' % off).rstrip('0').rstrip('.'), mm.group(2)), text, count=1)
        p['fw'] = round(new_w / p['w'], 3)
        p['fox'] = off
        changed += 1
    tscn.write_text(text)
    json.dump(manifest, open(ROOT / manifest_rel, 'w'), ensure_ascii=False, indent=1)
    print(key, 'tightened', changed, 'footprints')

if __name__ == '__main__':
    for k in (sys.argv[1:] or ['world', 'water']):
        run(k)
