"""Build 16px collision grids for the layered bases.
Sources: (a) optional AI walkability mask, (b) HSV/texture classifier on the base; both combined with
manual override rects, prop footprints are NOT baked in (props carry their own collision)."""
import json, sys, os
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

P = str(Path(__file__).resolve().parents[3])
S = str(Path(__file__).resolve().parents[3] / 'map-source')
CELL = 16

def cells_from_base(name, d):
    im = Image.open(f'{P}/assets/maps/layered-v2/{d}/base.png').convert('RGB')
    W, H = im.size; gw, gh = W // CELL + (W % CELL > 0), H // CELL + (H % CELL > 0)
    hsv = np.asarray(im.convert('HSV')).astype(np.float32)
    rgb = np.asarray(im).astype(np.float32)
    lum = rgb.mean(axis=2)
    blocked = np.zeros((gh, gw), bool); treeish = np.zeros((gh, gw), bool)
    for y in range(gh):
        for x in range(gw):
            h = hsv[y*CELL:(y+1)*CELL, x*CELL:(x+1)*CELL]
            l = lum[y*CELL:(y+1)*CELL, x*CELL:(x+1)*CELL]
            if h.size == 0: blocked[y, x] = True; continue
            hue, sat, val = h[..., 0].mean() * 360 / 255, h[..., 1].mean() / 255, h[..., 2].mean() / 255
            std = l.std()
            if d != 'water':
                water = 150 <= hue <= 215 and sat > 0.25
                textured = std > 26
                blocked[y, x] = water or textured
                treeish[y, x] = 60 <= hue <= 150 and sat > 0.3 and val < 0.6
            else:
                deep = val < 0.30
                blocked[y, x] = deep or std > 30
                treeish[y, x] = False
    return blocked, treeish, gw, gh

def cells_from_mask(path, gw, gh, grow=10, close_black=0):
    m = Image.open(path).convert('L').resize((gw * CELL, gh * CELL), Image.Resampling.BILINEAR)
    walk = np.asarray(m) > 128
    if close_black:   # fuse dotted blockers (tea-bush rows) into solid areas before widening the walkable part
        walk = ~ndimage.binary_closing(~walk, iterations=close_black)
    walk = ndimage.binary_opening(walk, iterations=2)          # drop speckle noise
    walk = ndimage.binary_dilation(walk, iterations=grow)      # let the player brush past edges
    out = np.zeros((gh, gw), bool)
    for y in range(gh):
        for x in range(gw):
            out[y, x] = walk[y*CELL:(y+1)*CELL, x*CELL:(x+1)*CELL].mean() < 0.5
    return out

def write(name, blocked, overlay, gw, gh, out):
    rows = []
    for y in range(gh):
        rows.append(''.join(('%' if overlay[y, x] else '#') if blocked[y, x] else ('^' if overlay[y, x] else '.') for x in range(gw)))
    json.dump({'cell': CELL, 'w': gw, 'h': gh, 'legend': {'.': 'free', '#': 'blocked', '^': 'overlay', '%': 'blocked+overlay'}, 'rows': rows}, open(out, 'w'))

def preview(d, blocked, overlay, out, points):
    from PIL import ImageDraw
    im = Image.open(f'{P}/assets/maps/layered-v2/{d}/base.png').convert('RGBA')
    ov = Image.new('RGBA', im.size, (0, 0, 0, 0)); dr = ImageDraw.Draw(ov)
    gh, gw = blocked.shape
    for y in range(gh):
        for x in range(gw):
            if blocked[y, x]: dr.rectangle([x*CELL, y*CELL, x*CELL+15, y*CELL+15], fill=(255, 0, 0, 90))
            if overlay[y, x]: dr.rectangle([x*CELL+5, y*CELL+5, x*CELL+10, y*CELL+10], fill=(0, 120, 255, 200))
    im.alpha_composite(ov)
    for px, py in points: ImageDraw.Draw(im).ellipse([px-8, py-8, px+8, py+8], fill=(0, 255, 255, 255))
    im.save(out)

if __name__ == '__main__':
    mode = sys.argv[1]  # 'auto' or 'mask'
    MAPS = [('TownMapScene', 'town', [(384, 704), (360, 820), (471, 374), (469, 699), (1138, 366), (630, 367), (708, 187), (119, 583), (1365, 198)]),
            ('WatermapScene', 'water', [(585, 445), (585, 167), (898, 388), (370, 621), (337, 400), (888, 529), (736, 419)]),
            ('TeaHillScene', 'tea', [(832, 880), (710, 160)]),
            ('LakeshoreScene', 'lake', [(48, 240), (1060, 470)]),
            ('SouthShoreScene', 'south', [(1500, 200), (900, 500)])]
    only = sys.argv[2:]
    for name, d, pts in MAPS:
        if only and name not in only:
            continue
        if not os.path.exists(f'{P}/assets/maps/layered-v2/{d}/base.png') or (mode == 'mask' and not (os.path.exists(f'{S}/gen/{d}-mask-v1.jpeg') or os.path.exists(f'{S}/gen/{d}2-mask-v1.jpeg'))):
            print('skip', name); continue
        blocked, treeish, gw, gh = cells_from_base(name, d)
        if mode == 'mask':
            mask_file = f'{S}/gen/{d}-mask-v2.jpeg' if os.path.exists(f'{S}/gen/{d}-mask-v2.jpeg') else f'{S}/gen/{d}-mask-v1.jpeg'
            if d == 'south':
                mask_file = f'{S}/gen/south2-mask-v1.jpeg'
            mb = cells_from_mask(mask_file, gw, gh, 10 if d == 'town' else 8, 10 if d == 'tea' else 0)
            blocked = mb
        fm = Path(S) / 'gen' / f'{d}-free-mask.png'
        if fm.exists():
            fa = np.asarray(Image.open(fm).convert('L').resize((gw * CELL, gh * CELL))) > 128
            for y in range(gh):
                for x in range(gw):
                    if fa[y*CELL:(y+1)*CELL, x*CELL:(x+1)*CELL].mean() > 0.3:
                        blocked[y, x] = False
        # manual overrides (world px rects): town sign wall face + planted strip; water: surface band
        over = json.load(open(Path(__file__).parent / 'overrides.json')).get(d, {})
        for x0, y0, x1, y1 in over.get('block', []):
            blocked[y0//CELL:(y1+CELL-1)//CELL, x0//CELL:(x1+CELL-1)//CELL] = True
        for x0, y0, x1, y1 in over.get('free', []):
            blocked[y0//CELL:(y1+CELL-1)//CELL, x0//CELL:(x1+CELL-1)//CELL] = False
        # remove isolated blocked specks (1 cell) that would only annoy, keep everything else
        lab, n = ndimage.label(blocked)
        sizes = ndimage.sum(blocked, lab, range(1, n + 1))
        for i, sz in enumerate(sizes, 1):
            if sz <= 1: blocked[lab == i] = False
        # overlay: tree-ish blocked cells with 2 blocked cells directly below
        overlay = np.zeros_like(blocked)
        for y in range(gh - 2):
            pass  # 物件已獨立成 sprite，遮擋格先不自動產生；需要時用 F1 筆刷畫 ^ 格
        os.makedirs(f'{P}/data/maps/tiles', exist_ok=True)
        write(name, blocked, overlay, gw, gh, f'{P}/data/maps/tiles/{d}.json')   # per-tile grid (compose_world.py stitches town/tea/lake)
        if d not in ('town', 'tea', 'lake', 'south'):
            write(name, blocked, overlay, gw, gh, f'{P}/data/maps/{name}.json')
        preview(d, blocked, overlay, f'{S}/grid_{d}_{mode}.png', pts)
        print(name, mode, 'blocked', int(blocked.sum()), '/', gw*gh, 'overlay', int(overlay.sum()))
