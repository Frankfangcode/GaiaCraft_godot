"""Stitch the town, tea-hill and lakeshore tiles into ONE continuous world (no teleports).

Layout (composite px, each tile 1652x922 from build_layered.py):
    tea   at (112, 0)        trail bottom (x≈832+112) meets the town's top stairs (x≈940)
    town  at (0, 922)        world origin stays at the town's top-left, so NPC/quest positions are unchanged
    lake  at (1652, 976)     road entry (y≈240+976-922=294) meets the town's road end (y≈288)
    filler at (1764, 0)      generated water/forest corner
Outputs: assets/maps/layered-v2/world/{base.png,props/*}, scenes/maps/TownMapLayered.tscn,
         data/maps/TownMapScene.json (16px grid), data/maps/layered/World.json (tile manifests data/maps/layered/<Scene>.json stay untouched)
"""
import json, shutil
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
A = ROOT / 'assets/maps/layered-v2'
CELL = 16
TW, TH = 1652, 922
TILES = {'tea': (112, 6), 'town': (0, 928), 'lake': (1652, 976), 'south': (0, 1536)}   # every y is a multiple of 16 so tile grids stay aligned; town = world origin
CROP_TOP = {'south': 144}   # the south tile's own wall band is dropped; its road (tile y>=144) lands at composite 1680 = town y 752, right under the sign wall
SCENES = {'tea': 'TeaHillScene', 'town': 'TownMapScene', 'lake': 'LakeshoreScene', 'south': 'SouthShoreScene'}
W, H = 3312, 2448          # multiples of 16; south tile spans 1536..2458 (last 10 px cropped), water fill to the right
SKIP_PROPS = {'town_boat_1', 'town_boat_2', 'town_boat_3', 'town_boat_4', 'town_boat_5', 'town_boat_6'}   # the pond they floated on is now the road
ORIGIN = TILES['town']     # world (0,0) = composite ORIGIN

def fmt(v):
    return ('%.3f' % v).rstrip('0').rstrip('.')

base = Image.new('RGB', (W, H))
tea = Image.open(A / 'tea/base.png').convert('RGB')
town = Image.open(A / 'town/base.png').convert('RGB')
# start from plain water everywhere (covers every leftover gap at the edges)
# flat mean water colour (a tiled sample leaves a rectangle pattern wherever a seam patch blends into it)
water_rgb = tuple(int(v) for v in np.asarray(town.crop((620, 780, 820, 840))).reshape(-1, 3).mean(axis=0))
base.paste(water_rgb, (0, 0, W, H))
# left strip: mirror of the tea tile's left edge (forest)
base.paste(tea.crop((0, 0, 112, TH)).transpose(Image.Transpose.FLIP_LEFT_RIGHT), (0, 0))
fill_src = ROOT / 'map-source/gen/corner-fill-v1.jpeg'
if fill_src.exists():
    f = Image.open(fill_src).convert('RGB')
    fh = TILES['lake'][1]; fw = W - 1764
    s = max(fw / f.width, fh / f.height)
    f = f.resize((round(f.width * s), round(f.height * s)), Image.Resampling.LANCZOS).crop((0, 0, fw, fh))
    base.paste(f, (1764, 0))
else:
    base.paste(tea.crop((TW - 200, 0, TW, TH)).resize((W - 1764, TILES['lake'][1])), (1764, 0))
for key, (ox, oy) in TILES.items():
    if (A / f'{key}/base.png').exists():
        t = Image.open(A / f'{key}/base.png').convert('RGB')
        ct = CROP_TOP.get(key, 0)
        base.paste(t.crop((0, ct, t.width, t.height)), (ox, oy + ct))
# gap between the town's top-right corner and the lake tile: forest from the lake's top-left corner
lake = Image.open(A / 'lake/base.png').convert('RGB')
base.paste(lake.crop((0, 0, 112, 54)), (1652, 922))
# --- seam patches: for each entry in seams.json, blend the model-repainted crop back over the seam band.
#     The highest -vN.jpeg wins. If none exists, write the crop as a reference image and stop so it can be generated.

def water_edge_fill(base, hole):
    """Smoothest possible water field for `hole`: a harmonic (Laplace) interpolation whose top row and left
    column are pinned to the water colours found just outside those edges; right and bottom edges are free."""
    hx0, hy0, hx1, hy1 = hole
    hh, hw = hy1 - hy0, hx1 - hx0
    def profile(strip, axis):
        hsv_ = np.asarray(Image.fromarray(strip.astype(np.uint8)).convert('HSV')).astype(np.float32)
        wmask = (hsv_[..., 0] > 80) & (hsv_[..., 0] < 175) & (hsv_[..., 1] > 35) & (hsv_[..., 2] < 240)
        cnt = wmask.sum(axis=axis)
        prof = (strip * wmask[..., None]).sum(axis=axis) / np.maximum(cnt, 1)[:, None]
        prof[cnt < 4] = np.nan
        idx = np.arange(len(prof))
        for c in range(3):
            ok = ~np.isnan(prof[:, c])
            prof[:, c] = np.interp(idx, idx[ok], prof[ok, c]) if ok.sum() > 1 else np.nan_to_num(prof[:, c], nan=120.0)
        k = np.exp(-0.5 * (np.arange(-24, 25) / 8.0) ** 2); k /= k.sum()
        return np.stack([np.convolve(np.pad(prof[:, c], 24, mode='edge'), k, mode='valid') for c in range(3)], axis=1)
    T = profile(np.asarray(base.crop((hx0, max(0, hy0 - 12), hx1, hy0))).astype(np.float32), 0)   # per column
    L = profile(np.asarray(base.crop((max(0, hx0 - 12), hy0, hx0, hy1))).astype(np.float32), 1)   # per row
    D = 8                                                    # solve on a coarse grid, then upsample
    WX, WY = 6.0, 1.0                                        # horizontal diffusion dominates: shore bands run sideways
    gh_, gw_ = hh // D + 2, hw // D + 2
    Tc = np.stack([np.interp(np.arange(gw_) * D, np.arange(hw), T[:, c]) for c in range(3)], axis=1)
    Lc = np.stack([np.interp(np.arange(gh_) * D, np.arange(hh), L[:, c]) for c in range(3)], axis=1)
    u = np.zeros((gh_, gw_, 3), np.float32)
    u[:] = (Tc.mean(axis=0) + Lc.mean(axis=0)) * 0.5
    for _ in range(4000):
        u[0, :] = Tc
        u[:, 0] = Lc
        u[-1, :] = u[-2, :]
        u[:, -1] = u[:, -2]
        u[1:-1, 1:-1] = (WY * (u[:-2, 1:-1] + u[2:, 1:-1]) + WX * (u[1:-1, :-2] + u[1:-1, 2:])) / (2 * WX + 2 * WY)
    up = np.asarray(Image.fromarray(np.clip(u, 0, 255).astype(np.uint8)).resize((gw_ * D, gh_ * D), Image.Resampling.BILINEAR)).astype(np.float32)
    return up[:hh, :hw]

def match_hole_edges(base, hole, decay=140, band=16):
    """After a hole has been composited: for the top and left edges, measure the per-row/column water tone
    difference between the base just outside the hole and the result just inside, smooth it along the edge,
    and push that offset into the hole's water with a horizontal/vertical decay. Only water pixels move."""
    hx0, hy0, hx1, hy1 = hole
    arr = np.asarray(base).astype(np.float32)
    def wmask(a):
        h_ = np.asarray(Image.fromarray(a.astype(np.uint8)).convert('HSV')).astype(np.float32)
        return (h_[..., 0] > 80) & (h_[..., 0] < 175) & (h_[..., 1] > 35) & (h_[..., 2] < 240)
    region = arr[hy0:hy1, hx0:hx1]
    rw = wmask(region)
    soft = ndimage.gaussian_filter(rw.astype(np.float32), 4)[..., None]
    total = np.zeros_like(region)
    def profile(outside, inside, axis):
        wo, wi = wmask(outside), wmask(inside)
        cnt_o, cnt_i = wo.sum(axis=axis), wi.sum(axis=axis)
        mo = (outside * wo[..., None]).sum(axis=axis) / np.maximum(cnt_o, 1)[:, None]
        mi = (inside * wi[..., None]).sum(axis=axis) / np.maximum(cnt_i, 1)[:, None]
        d = mo - mi
        ok = (cnt_o >= band * 0.6) & (cnt_i >= band * 0.6)
        if ok.sum() < 8:
            return None
        idx = np.arange(len(d))
        for c in range(3):
            d[:, c] = np.interp(idx, idx[ok], d[ok, c])
        d[~ok] *= 0.0 if ok.sum() < len(d) * 0.3 else 1.0
        k = np.exp(-0.5 * (np.arange(-90, 91) / 30.0) ** 2); k /= k.sum()
        return np.stack([np.convolve(np.pad(d[:, c], 90, mode='edge'), k, mode='valid') for c in range(3)], axis=1)
    if hx0 - band >= 0:
        d = profile(arr[hy0:hy1, hx0 - band:hx0], region[:, :band], 1)
        if d is not None:
            w = np.exp(-(np.arange(hx1 - hx0) / decay))[None, :, None]
            total += d[:, None, :] * w
    if hy0 - band >= 0:
        d = profile(arr[hy0 - band:hy0, hx0:hx1], region[:band, :], 0)
        if d is not None:
            w = np.exp(-(np.arange(hy1 - hy0) / decay))[:, None, None]
            total += d[None, :, :] * w
    arr[hy0:hy1, hx0:hx1] = np.clip(region + total * soft, 0, 255)
    base.paste(Image.fromarray(arr.astype(np.uint8)))


def extend_sand_left(base, hole, width=60, probe=10):
    """Rows whose base pixels just left of the hole are sand get that colour continued into the hole with a
    fading alpha, so a beach band does not stop dead at the tile edge."""
    hx0, hy0, hx1, hy1 = hole
    arr = np.asarray(base).astype(np.float32)
    strip = arr[hy0:hy1, hx0 - probe:hx0]
    col = strip.mean(axis=1)                                   # per-row colour
    h_ = np.asarray(Image.fromarray(strip.astype(np.uint8)).convert('HSV')).astype(np.float32)
    sandy = ((h_[..., 1] < 80) & (h_[..., 2] > 140)).mean(axis=1) > 0.6
    if sandy.sum() < 6:
        return
    soft = ndimage.gaussian_filter(sandy.astype(np.float32), 3)
    w = min(width, hx1 - hx0)
    alpha = (1.0 - np.arange(w, dtype=np.float32) / w) ** 1.6
    a2 = soft[:, None] * alpha[None, :]
    a2 = a2[..., None]
    region = arr[hy0:hy1, hx0:hx0 + w]
    arr[hy0:hy1, hx0:hx0 + w] = region * (1 - a2) + col[:, None, :] * a2
    base.paste(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)))

def mirror_blend(base, x, y0, y1, w=40):
    """Soften a vertical tile abutment at column x: mirror each side across the seam and cross-fade."""
    arr = np.asarray(base).astype(np.float32)
    left = arr[y0:y1, x - w:x]
    right = arr[y0:y1, x:x + w]
    t = (np.arange(2 * w, dtype=np.float32) + 0.5) / (2 * w)
    t = (3 * t ** 2 - 2 * t ** 3)[None, :, None]
    left_ext = np.concatenate([left, left[:, ::-1]], axis=1)      # left texture mirrored past the seam
    right_ext = np.concatenate([right[:, ::-1], right], axis=1)   # right texture mirrored before the seam
    arr[y0:y1, x - w:x + w] = left_ext * (1 - t) + right_ext * t
    base.paste(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)))

def apply_seams(base):
    seams = json.load(open(Path(__file__).parent / 'seams.json'))
    G = ROOT / 'map-source/gen'
    for sm in seams:
        x0, y0, x1, y1 = sm['crop']
        versions = sorted(G.glob(f"{sm['name']}-v*.jpeg"), key=lambda q: int(q.stem.rsplit('v', 1)[1]))
        gen = versions[-1] if versions else G / f"{sm['name']}-v1.jpeg"
        if not gen.exists() and sm.get('mirror_fallback'):
            mf = sm['mirror_fallback']
            mirror_blend(base, mf['x'], mf['y0'], mf['y1'], mf.get('w', 40))
            print('mirror-blend fallback for', sm['name'])
            continue
        if not gen.exists():
            crop = base.crop((x0, y0, x1, y1))
            if sm.get('hole'):   # paint the area to be invented in magenta so the model treats it as an inpainting hole
                hx0, hy0, hx1, hy1 = sm['hole']
                crop.paste((255, 0, 255), (hx0 - x0, hy0 - y0, hx1 - x0, hy1 - y0))
            crop.save(G / f"{sm['name']}-crop.png")
            print('NEED', sm['name'], '-> generate', gen.name, 'from', f"{sm['name']}-crop.png", 'aspect', sm['aspect'])
            return False
        g = Image.open(gen).convert('RGB').resize((x1 - x0, y1 - y0), Image.Resampling.LANCZOS)
        rx0, ry0, rx1, ry1 = sm['replace']
        print('seam', sm['name'], '<-', gen.name, 'replace', sm['replace'])
        if sm.get('hole') and sm.get('prefill', 'water') == 'water':
            hx0, hy0, hx1, hy1 = sm['hole']
            base.paste(Image.fromarray(np.clip(water_edge_fill(base, sm['hole']), 0, 255).astype(np.uint8)), (hx0, hy0))
        # the model re-renders the crop with a tone shift: fit gen -> base per channel on a ring straddling
        # the replace-rect border (base pixels just outside vs gen pixels just inside should show the same terrain)
        ga = np.asarray(g).astype(np.float32)
        ba = np.asarray(base.crop((x0, y0, x1, y1))).astype(np.float32)
        yy0, xx0 = np.mgrid[y0:y1, x0:x1]
        inside = (xx0 >= rx0) & (xx0 < rx1) & (yy0 >= ry0) & (yy0 < ry1)
        dx = np.maximum.reduce([rx0 - xx0, xx0 - rx1 + 1, np.zeros_like(xx0)])
        dy = np.maximum.reduce([ry0 - yy0, yy0 - ry1 + 1, np.zeros_like(yy0)])
        d_out = np.sqrt(dx ** 2 + dy ** 2)
        ring_out = (~inside) & (d_out <= 48)
        d_in = np.minimum.reduce([xx0 - rx0, rx1 - 1 - xx0, yy0 - ry0, ry1 - 1 - yy0])
        ring_in = inside & (d_in <= 48)
        def water_mask(arr):
            h_ = np.asarray(Image.fromarray(arr.astype(np.uint8)).convert('HSV')).astype(np.float32)
            return (h_[..., 0] > 80) & (h_[..., 0] < 175) & (h_[..., 1] > 35) & (h_[..., 2] < 240)
        wb, wg = water_mask(ba), water_mask(ga)
        if (ring_out & wb).sum() > 3000 and (ring_in & wg).sum() > 3000:
            ring_out, ring_in = ring_out & wb, ring_in & wg          # fit on water only: it dominates the visible seam
        if ring_out.sum() > 2000 and ring_in.sum() > 2000:
            for c in range(3):
                gs, bs = ga[..., c][ring_in], ba[..., c][ring_out]
                k = 1.0 if sm.get('keep_detail') else min(1.0, bs.std() / max(gs.std(), 1e-3))       # never amplify (it would boost JPEG blocking)
                ga[..., c] = np.clip((ga[..., c] - gs.mean()) * k + bs.mean(), 0, 255)
        # flat water in the generated JPEG carries 8px block noise: smooth it where the patch is water
        # (the model also leaves ~50 px tile-shaped tone patches in open water: keep only the very low frequencies there)
        if not sm.get('keep_detail'):   # keep_detail: the patch's water carries wanted content (sunken village), never blur it
            wsoft = ndimage.gaussian_filter(ndimage.binary_erosion(wg, iterations=10).astype(np.float32), 14)[..., None]
            ga = ga * (1 - wsoft) + ndimage.gaussian_filter(ga, (28, 28, 0)) * wsoft
        # edge continuity: measure the remaining base-vs-gen difference along each replace-rect edge (base just
        # outside vs gen just inside), smooth it along the edge, and push that offset into the patch with a decay
        # so the patch matches the neighbours exactly at the border and drifts back to itself further in.
        DECAY = sm.get('continuity_decay', 0)
        band = 24
        cy0, cy1, cx0, cx1 = ry0 - y0, ry1 - y0, rx0 - x0, rx1 - x0
        H_, W_ = ga.shape[:2]
        wsum = np.zeros((H_, W_), np.float32)
        off = np.zeros((H_, W_, 3), np.float32)
        def smooth1d(v):
            k = np.exp(-0.5 * (np.arange(-40, 41) / 14.0) ** 2); k /= k.sum()
            return np.apply_along_axis(lambda a: np.convolve(a, k, mode='same'), 0, v)
        if DECAY and cy0 > 0:                        # top edge
            d = smooth1d(ba[max(0, cy0 - band):cy0, cx0:cx1].mean(axis=0) - ga[cy0:cy0 + band, cx0:cx1].mean(axis=0))
            w = np.exp(-(np.arange(cy1 - cy0) / DECAY))[:, None]
            off[cy0:cy1, cx0:cx1] += w[..., None] * d[None, :, :]; wsum[cy0:cy1, cx0:cx1] += w
        if DECAY and cx0 > 0:                        # left edge
            d = smooth1d(ba[cy0:cy1, max(0, cx0 - band):cx0].mean(axis=1) - ga[cy0:cy1, cx0:cx0 + band].mean(axis=1))
            w = np.exp(-(np.arange(cx1 - cx0) / DECAY))[None, :]
            off[cy0:cy1, cx0:cx1] += w[..., None] * d[:, None, :]; wsum[cy0:cy1, cx0:cx1] += w
        if DECAY and cy1 < H_:                       # bottom edge
            d = smooth1d(ba[cy1:min(H_, cy1 + band), cx0:cx1].mean(axis=0) - ga[cy1 - band:cy1, cx0:cx1].mean(axis=0))
            w = np.exp(-(np.arange(cy1 - cy0)[::-1] / DECAY))[:, None]
            off[cy0:cy1, cx0:cx1] += w[..., None] * d[None, :, :]; wsum[cy0:cy1, cx0:cx1] += w
        if DECAY and cx1 < W_:                       # right edge
            d = smooth1d(ba[cy0:cy1, cx1:min(W_, cx1 + band)].mean(axis=1) - ga[cy0:cy1, cx1 - band:cx1].mean(axis=1))
            w = np.exp(-(np.arange(cx1 - cx0)[::-1] / DECAY))[None, :]
            off[cy0:cy1, cx0:cx1] += w[..., None] * d[:, None, :]; wsum[cy0:cy1, cx0:cx1] += w
        ga = np.clip(ga + off / np.maximum(wsum, 1.0)[..., None] * np.minimum(wsum, 1.0)[..., None], 0, 255)
        if sm.get('hole') and sm.get('prefill', 'water') == 'water':
            # inside the hole: the pre-filled neighbour-water gradient is the water; the AI patch contributes only
            # its non-water content (shoreline continuation, far bank) plus its high-frequency detail (wave highlights)
            hx0, hy0, hx1, hy1 = sm['hole']
            cy0, cy1, cx0, cx1 = hy0 - y0, hy1 - y0, hx0 - x0, hx1 - x0
            hole_ai = ga[cy0:cy1, cx0:cx1]
            hh, hw = cy1 - cy0, cx1 - cx0
            fill = np.clip(water_edge_fill(base, sm['hole']), 0, 255)
            hsv = np.asarray(Image.fromarray(hole_ai.astype(np.uint8)).convert('HSV')).astype(np.float32)
            water = (hsv[..., 0] > 80) & (hsv[..., 0] < 175) & (hsv[..., 1] > 35) & (hsv[..., 2] < 240)
            keep = ndimage.binary_dilation(~water, iterations=5)
            zmask = np.zeros((hh, hw), bool)
            for zx0, zy0, zx1, zy1 in sm.get('ai_zones', [[0, 0, 460, 140], [0, hh - 360, hw, hh]]):
                zmask[max(0, zy0):zy1, max(0, zx0):zx1] = True
            keep = ndimage.gaussian_filter((keep & zmask).astype(np.float32), 5)[..., None]
            # sparse wave highlights from the AI patch (only bright local peaks), added onto the flat fill
            hl = np.clip(hole_ai - ndimage.gaussian_filter(hole_ai, (6, 6, 0)), 0, None)
            hlm = ndimage.gaussian_filter((hl.mean(axis=2) > 16).astype(np.float32), 1.5)[..., None]
            fill = np.clip(fill + hl * hlm * 0.9, 0, 255)
            ga[cy0:cy1, cx0:cx1] = fill * (1 - keep) + hole_ai * keep
        g = Image.fromarray(ga.astype(np.uint8))
        yy, xx = np.mgrid[y0:y1, x0:x1]
        def mask_for(f):
            def ramp(d, edge_open):
                return np.ones_like(d, dtype=np.float32) if edge_open else np.clip(d / f, 0, 1).astype(np.float32)
            return np.minimum.reduce([
                ramp(xx - rx0 + 1, rx0 <= 0), ramp(rx1 - xx, rx1 >= W),
                ramp(yy - ry0 + 1, ry0 <= 0), ramp(ry1 - yy, ry1 >= H)])
        m = mask_for(sm['feather'])
        if sm.get('feather_water'):
            # wide, soft blend where both sides are featureless (water or pale sand); narrow blend elsewhere.
            # the switch itself is blurred so it never produces rectangular blocks.
            gb = np.asarray(g).astype(np.float32)
            def plain_mask(arr):
                h_ = np.asarray(Image.fromarray(arr.astype(np.uint8)).convert('HSV')).astype(np.float32)
                water_ = (h_[..., 0] > 80) & (h_[..., 0] < 175) & (h_[..., 1] > 35) & (h_[..., 2] < 240)
                sand_ = (h_[..., 1] < 70) & (h_[..., 2] > 140)
                return water_ | sand_
            plain = plain_mask(ba) & plain_mask(gb)
            plain = ndimage.binary_opening(plain, iterations=4)
            soft = ndimage.gaussian_filter(plain.astype(np.float32), 22)
            m = m * (1 - soft) + mask_for(sm['feather_water']) * soft
        m[(xx < rx0) | (xx >= rx1) | (yy < ry0) | (yy >= ry1)] = 0
        if sm.get('water_only'):
            wo = ndimage.binary_opening(water_mask(ba), iterations=2)
            m = m * ndimage.gaussian_filter(ndimage.binary_erosion(wo, iterations=2).astype(np.float32), 2)
        region = np.asarray(base.crop((x0, y0, x1, y1))).astype(np.float32)
        blended = region * (1 - m[..., None]) + np.asarray(g).astype(np.float32) * m[..., None]
        base.paste(Image.fromarray(blended.astype(np.uint8)), (x0, y0))
        if sm.get('hole') and sm.get('prefill', 'water') == 'water':
            match_hole_edges(base, sm['hole'])
            extend_sand_left(base, sm['hole'])
    return True

seams_ok = apply_seams(base)
out = A / 'world'
if out.exists():
    shutil.rmtree(out)
(out / 'props').mkdir(parents=True)
base.save(out / 'base.png', optimize=True)

# --- collision grid: blocked everywhere, then paste each tile's grid
gw, gh = W // CELL, H // CELL
grid = [['#'] * gw for _ in range(gh)]
for key, (ox, oy) in TILES.items():
    if not (ROOT / f'data/maps/tiles/{key}.json').exists():
        continue
    g = json.load(open(ROOT / f'data/maps/tiles/{key}.json'))
    cx, cy = ox // CELL, oy // CELL
    for y, row in enumerate(g['rows']):
        if y < CROP_TOP.get(key, 0) // CELL:
            continue
        for x, ch in enumerate(row):
            if cy + y < gh and cx + x < gw:
                grid[cy + y][cx + x] = ch
rows = [''.join(r) for r in grid]
json.dump({'cell': CELL, 'w': gw, 'h': gh, 'legend': {'.': 'free', '#': 'blocked', '^': 'overlay', '%': 'blocked+overlay'}, 'rows': rows},
          open(ROOT / 'data/maps/TownMapScene.json', 'w'))

# --- props: copy images, offset to world coords, emit one scene
ext = ['[ext_resource type="Texture2D" path="res://assets/maps/layered-v2/world/base.png" id="base"]',
       '[ext_resource type="Script" path="res://scripts/MapProp.gd" id="prop_script"]']
subs, nodes, placed = [], [], []
for key, (ox, oy) in TILES.items():
    if not (ROOT / f'data/maps/layered/{SCENES[key]}.json').exists():
        continue
    lay = json.load(open(ROOT / f'data/maps/layered/{SCENES[key]}.json'))
    for p in lay['props']:
        pid = f"{key}_{p['id']}"
        if pid in SKIP_PROPS or p['y'] < CROP_TOP.get(key, 0) + 8:
            continue
        img = f"{pid}.png"
        shutil.copy(A / f"{key}/props/{p['image']}", out / 'props' / img)
        x, y = p['x'] + ox - ORIGIN[0], p['y'] + oy - ORIGIN[1]
        w, h = p['w'], p['h']
        placed.append({**p, 'id': pid, 'image': img, 'x': x, 'y': y})
        ext.append(f'[ext_resource type="Texture2D" path="res://assets/maps/layered-v2/world/props/{img}" id="p_{pid}"]')
        if p['deco'] or p.get('nocollide'):
            nodes.append('\n'.join([f'[node name="{pid}" type="Sprite2D" parent="Props"]', f'position = Vector2({fmt(x)}, {fmt(y)})',
                                    'z_index = 3' if p['deco'] else 'z_index = 0', 'texture_filter = 1', f'texture = ExtResource("p_{pid}")',
                                    'centered = false', f'offset = Vector2({fmt(-w / 2)}, {fmt(-h)})']))
            continue
        fh = max(8, round(h * p['foot'])); fw = round(w * p.get('fw', 1.0))
        subs.append(f'[sub_resource type="RectangleShape2D" id="fp_{pid}"]\nsize = Vector2({fw}, {fh})')
        nodes.append('\n'.join([f'[node name="{pid}" type="StaticBody2D" parent="Props"]', f'position = Vector2({fmt(x)}, {fmt(y)})',
                                'collision_layer = 1', 'collision_mask = 0', 'script = ExtResource("prop_script")', '',
                                f'[node name="Artwork" type="Sprite2D" parent="Props/{pid}"]', 'texture_filter = 1',
                                f'texture = ExtResource("p_{pid}")', 'centered = false', f'offset = Vector2({fmt(-w / 2)}, {fmt(-h)})', '',
                                f'[node name="Footprint" type="CollisionShape2D" parent="Props/{pid}"]',
                                f'position = Vector2(0, {fmt(-fh / 2)})', f'shape = SubResource("fp_{pid}")']))
# hand-placed extras (seam covers etc.), world coords, images taken from the built tile props
for i, e in enumerate(json.load(open(Path(__file__).parent / 'world_extras.json'))):
    pid = f"extra_{i:02d}_{e['image'][:-4]}"
    img = f"{pid}.png"
    src = A / f"{e['tile']}/props/{e['image']}"
    shutil.copy(src, out / 'props' / img)
    w, h = Image.open(src).size
    x, y = e['x'], e['y']
    nocollide = e.get('nocollide', False)
    placed.append({'id': pid, 'image': img, 'x': x, 'y': y, 'w': w, 'h': h, 'foot': e.get('foot', 0.4), 'fw': e.get('fw', 0.8), 'deco': False, 'nocollide': nocollide})
    ext.append(f'[ext_resource type="Texture2D" path="res://assets/maps/layered-v2/world/props/{img}" id="p_{pid}"]')
    if nocollide:
        nodes.append('\n'.join([f'[node name="{pid}" type="Sprite2D" parent="Props"]', f'position = Vector2({fmt(x)}, {fmt(y)})', 'z_index = 0',
                                'texture_filter = 1', f'texture = ExtResource("p_{pid}")', 'centered = false', f'offset = Vector2({fmt(-w / 2)}, {fmt(-h)})']))
        continue
    fh = max(8, round(h * e.get('foot', 0.4))); fw = round(w * e.get('fw', 0.8))
    subs.append(f'[sub_resource type="RectangleShape2D" id="fp_{pid}"]\nsize = Vector2({fw}, {fh})')
    nodes.append('\n'.join([f'[node name="{pid}" type="StaticBody2D" parent="Props"]', f'position = Vector2({fmt(x)}, {fmt(y)})',
                            'collision_layer = 1', 'collision_mask = 0', 'script = ExtResource("prop_script")', '',
                            f'[node name="Artwork" type="Sprite2D" parent="Props/{pid}"]', 'texture_filter = 1',
                            f'texture = ExtResource("p_{pid}")', 'centered = false', f'offset = Vector2({fmt(-w / 2)}, {fmt(-h)})', '',
                            f'[node name="Footprint" type="CollisionShape2D" parent="Props/{pid}"]',
                            f'position = Vector2(0, {fmt(-fh / 2)})', f'shape = SubResource("fp_{pid}")']))
tscn = '[gd_scene format=3]\n\n' + '\n'.join(ext) + '\n\n' + '\n\n'.join(subs) + '\n\n'
tscn += '[node name="TownMapLayered" type="Node2D"]\ny_sort_enabled = true\n\n'
tscn += f'[node name="Base" type="Sprite2D" parent="."]\nz_index = -10\nposition = Vector2({-ORIGIN[0]}, {-ORIGIN[1]})\ntexture_filter = 1\ntexture = ExtResource("base")\ncentered = false\n\n'
tscn += '[node name="Props" type="Node2D" parent="."]\ny_sort_enabled = true\n\n' + '\n\n'.join(nodes) + '\n'
(ROOT / 'scenes/maps/TownMapLayered.tscn').write_text(tscn)
json.dump({'scene': 'TownMapScene', 'base': 'res://assets/maps/layered-v2/world/base.png', 'world_size': [W, H],
           'base_offset': [-ORIGIN[0], -ORIGIN[1]], 'tiles': TILES, 'props': placed},
          open(ROOT / 'data/maps/layered/World.json', 'w'), ensure_ascii=False, indent=1)
print('world', base.size, len(placed), 'props, grid', gw, 'x', gh)
import subprocess, sys as _sys
subprocess.run([_sys.executable, str(Path(__file__).parent / 'tighten_footprints.py'), 'world'], check=False)
