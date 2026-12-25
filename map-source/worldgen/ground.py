"""Bake the ground layer (everything the player walks on, below all sprites).

v2 (完結版): the flat LimeZu fills are replaced by painted regions — toned and textured grass,
organic dirt paths, a pale draw-down bank around the reservoir, and jade water that deepens in
bands away from a smooth shoreline. Collision still follows the tile masks in layout.py; the
painted outlines only round and wobble them by a few pixels.
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import binary_dilation, binary_erosion, gaussian_filter, distance_transform_edt as edt
import tiles as TL
from tiles import Blob, mask_at, crop, img, single, T
import layout as L
import paint as P

R = np.random.default_rng(7)

# autotile blocks still used for man-made / farm surfaces
B_DIRT = Blob(0)
B_SOIL = Blob(1)
B_WATER_G = Blob(2)
B_HEDGE = Blob(12, use_alpha=True)

# ---------------------------------------------------------------- palettes
GRASS = [(44, 108, 80), (55, 128, 84), (71, 151, 87), (89, 166, 88), (114, 181, 86)]
DIRT = [(138, 112, 76), (154, 128, 82), (170, 143, 90), (188, 162, 108)]
SAND = [(150, 130, 98), (182, 160, 116), (208, 188, 140), (226, 208, 162), (238, 224, 184)]
# shore -> deep. Keep g - b >= 13 so sunken.jade_recolor() leaves these alone.
WATER = [(126, 206, 178), (92, 186, 158), (70, 168, 146), (56, 150, 132), (45, 132, 118), (36, 114, 100), (29, 98, 85)]
FOAM = (208, 240, 222)
ROCK = [(92, 88, 96), (122, 120, 126), (156, 154, 156), (188, 186, 182)]

GRASS_PATCH = []
DECAL_DIRT = []


def _load_decals():
    def greenish(t):
        a = np.asarray(t).astype(int)
        op = a[..., 3] > 0
        if op.sum() == 0 or op.mean() > 0.9:
            return False
        return ((a[..., 1] > a[..., 0] + 15)[op]).mean() > 0.9
    for n in TL.find(r'^Terrains_and_Fences_Props_Grass_\d+$'):
        t = img(single(n))
        h, w = t.size[1], t.size[0]
        ring = np.asarray(t)[h // 2 - 2:h // 2 + 2, w // 2 - 2:w // 2 + 2, 3].max() == 0
        if greenish(t) and not ring:       # 空心方框是牆角用的接邊，單獨貼在草地上很怪
            GRASS_PATCH.append(t)
    for n in TL.find(r'^Terrains_and_Fences_Props_Dirt_\d+$'):
        DECAL_DIRT.append(img(single(n)))


_load_decals()


def autotile(canvas, mask, blob, edge=True):
    H, W = mask.shape
    for y in range(H):
        for x in range(W):
            if mask[y, x]:
                canvas.alpha_composite(blob.tile(mask_at(mask, x, y, edge), int(R.integers(0, 4))), (x * T, y * T))


# ---------------------------------------------------------------- grass
def paint_grass(PH, PW, forest_soft):
    tone = P.noise(PH, PW, 96, 5, 3)
    tone2 = P.noise(PH, PW, 30, 6, 2)
    v = 2.0 + (tone - 0.5) * 2.5 + (tone2 - 0.5) * 0.9 - forest_soft * 1.55
    v = np.clip(v, 0.0, 3.6) / 4.0
    thr = P.hash2(PH, PW, 11)
    cols = np.asarray(GRASS, np.float32)
    x = v * 4.0
    i = np.floor(x)
    f = x - i
    # narrow speckled transition between tones (reads as grass, not as a gradient)
    t = np.clip((f - 0.5) / 0.24 + 0.5, 0, 1)
    idx = np.clip((i + (t > thr)).astype(int), 0, 4)
    rgb = cols[idx]
    # blades: short vertical flecks one tone darker / lighter, in loose clumps
    clump = P.noise(PH, PW, 12, 21, 2)
    h1 = P.hash2(PH, PW, 31)
    dark = (h1 < 0.030 * (0.35 + 1.6 * clump)) & (idx > 0)
    light = (h1 > 1.0 - 0.020 * (0.35 + 1.6 * (1 - clump))) & (idx < 4)
    dark2 = np.zeros_like(dark)
    dark2[:-1] = dark[1:] & (P.hash2(PH, PW, 32)[1:] < 0.55)
    light2 = np.zeros_like(light)
    light2[:-1] = light[1:] & (P.hash2(PH, PW, 33)[1:] < 0.45)
    di = np.clip(idx - 1, 0, 4)
    li = np.clip(idx + 1, 0, 4)
    m = dark | dark2
    rgb[m] = cols[di[m]]
    m = light | light2
    rgb[m] = cols[li[m]]
    return rgb, idx


# ---------------------------------------------------------------- generic painted region
def paint_region(rgb, mask, ramp, seed, speck=0.07, tone_scale=40, rim_dark=True, grass_rim=(47, 116, 80)):
    """Fill `mask` with a 4-colour ramp texture, a soft inner rim and a dark grass lip outside."""
    PH, PW = mask.shape
    cols = np.asarray(ramp, np.float32)
    tone = P.noise(PH, PW, tone_scale, seed, 2)
    h = P.hash2(PH, PW, seed + 1)
    base = np.full((PH, PW), 2, int)
    base[(tone < 0.38) & (h < (0.38 - tone) * 4.0)] = 1
    base[(tone > 0.64) & (h < (tone - 0.64) * 4.0)] = 3
    # specks: small pebbles / grains
    hs = P.hash2(PH, PW, seed + 2)
    base[hs < speck * 0.5] = 1
    base[hs > 1 - speck * 0.4] = 3
    tex = cols[np.clip(base, 0, len(cols) - 1)]
    rgb[mask] = tex[mask]
    if rim_dark:
        inner = P.outline_of(mask, True)
        top = P.edge_dir(mask, -1, 0) | P.edge_dir(mask, 0, -1)
        rgb[inner & top] = cols[0]
        rgb[inner & ~top & (P.hash2(PH, PW, seed + 3) < 0.6)] = cols[1]
    if grass_rim is not None:
        outer = P.outline_of(mask, False)
        rgb[outer] = np.asarray(grass_rim, np.float32)
    return rgb


# ---------------------------------------------------------------- water
def paint_water(rgb, wpx, sunken_px, river_px, seed=77):
    """Jade water: bands of colour following the distance from a smooth shoreline."""
    PH, PW = wpx.shape
    d_in = edt(wpx).astype(np.float32)
    n1 = P.noise(PH, PW, 46, seed, 3)
    n2 = P.noise(PH, PW, 14, seed + 1, 2)
    # distance (px) at which each band ends; the lake is ~40 tiles wide
    depth = d_in * (0.78 + 0.5 * n1) + (n2 - 0.5) * 7.0
    stops = np.array([0.0, 3.5, 10.0, 24.0, 46.0, 80.0, 128.0], np.float32)
    x = np.interp(depth, stops, np.arange(len(stops), dtype=np.float32))
    # the sunken village sits in clear shallow water: never darker than band 3
    cap = 2.2 + 5.2 * (1 - np.clip(sunken_px, 0, 1)) ** 1.15      # 慢慢變深，不要有一圈邊
    x = np.minimum(x, cap)
    x = np.where(river_px, np.minimum(x, 3.3), x)
    i = np.floor(x)
    f = x - i
    b = P.bayer(PH, PW, 4)
    t = np.clip((f - 0.5) / 0.55 + 0.5, 0, 1)
    idx = np.clip((i + (t > b)).astype(int), 0, len(WATER) - 1)
    cols = np.asarray(WATER, np.float32)
    w = cols[idx]
    # resting ripples: short horizontal dashes, lighter near the shore and darker out deep
    h = P.hash2(PH, PW, seed + 5)
    rip = (h < 0.012) & (idx >= 1)
    dash = rip.copy()
    for k in (1, 2, 3):
        dash[:, k:] |= rip[:, :-k] & (P.hash2(PH, PW, seed + 6 + k)[:, :-k] < 0.75 - 0.18 * k)
    light = dash & (P.hash2(PH, PW, seed + 12) < 0.55)
    w[light] = cols[np.clip(idx - 1, 0, len(WATER) - 1)][light]
    dk = dash & ~light & (idx < len(WATER) - 1)
    w[dk] = cols[np.clip(idx + 1, 0, len(WATER) - 1)][dk]
    # shoreline: broken foam line, then one faint ripple ring
    foam = (d_in > 0) & (d_in <= 1.5) & (P.hash2(PH, PW, seed + 20) < 0.78)
    w[foam] = FOAM
    ring = (d_in > 4.2) & (d_in <= 5.3) & (P.noise(PH, PW, 9, seed + 21, 1) > 0.56)
    w[ring] = cols[0]
    rgb[wpx] = w[wpx]
    return d_in


def water_pixels():
    """岸線直接用真實的多邊形畫，不經過格子，彎彎曲曲的小湖灣才不會變成鋸齒。"""
    PW, PH = L.W * T, L.H * T
    im = Image.new('L', (PW, PH), 0)
    ImageDraw.Draw(im).polygon([((x + 0.5) * T, (y + 0.5) * T) for x, y in L.WATER_POLY], fill=255)
    f = gaussian_filter(np.asarray(im, np.float32) / 255.0, 4.0)
    n = P.noise(PH, PW, 26, 41, 2) - 0.5
    lake = (f + n * 0.26) > 0.5
    creek = P.lines_mask(PH, PW, [([((x + 0.5) * T, (y + 0.5) * T) for x, y in L.CREEK], 1.25 * T)], soft=2.0, wobble=0.16, seed=42)
    return lake, creek


def ellipses(items, seed, grow=0.0):
    PW, PH = L.W * T, L.H * T
    im = Image.new('L', (PW, PH), 0)
    d = ImageDraw.Draw(im)
    for (cx, cy, rx, ry) in items:
        X, Y = (cx + 0.5) * T, (cy + 0.5) * T
        d.ellipse([X - (rx + grow) * T, Y - (ry + grow) * T, X + (rx + grow) * T, Y + (ry + grow) * T], fill=255)
    f = gaussian_filter(np.asarray(im, np.float32) / 255.0, 3.0)
    return (f + (P.noise(PH, PW, 20, seed, 2) - 0.5) * 0.3) > 0.5


def render():
    W, H = L.W, L.H
    PW, PH = W * T, H * T
    lake_px, creek_px = water_pixels()
    creek_px &= ~lake_px
    wpx = lake_px | creek_px
    water = P_down(wpx, 0.45)
    river_only = P_down(creek_px, 0.35) | (L.stream & ~L.lake)

    forest_soft = np.clip(gaussian_filter(P.up(L.forest.astype(np.float32)), 12), 0, 1)
    rgb, gidx = paint_grass(PH, PW, forest_soft)

    # ---- LimeZu grass patches (clover-like blobs) for a second texture scale
    can = P.to_img(rgb)
    for _ in range(int(W * H * 0.030)):
        x, y = int(R.integers(0, W)), int(R.integers(0, H))
        if water[y, x] or L.forest[y, x]:
            continue
        can.alpha_composite(GRASS_PATCH[int(R.integers(0, len(GRASS_PATCH)))], (min(PW - 48, max(0, x * T + int(R.integers(-6, 7)))), min(PH - 48, max(0, y * T + int(R.integers(-6, 7))))))
    rgb = P.to_rgb(can)
    d_land = edt(~lake_px).astype(np.float32)
    d_creek = edt(~creek_px).astype(np.float32)

    # ---- dirt: footpaths (organic), school yard (rounded rectangle)
    lines = []
    for pts, wd in L.PATH_LINES:
        lines.append(([((x + 0.5) * T, (y + 0.5) * T) for x, y in pts], wd * T))
    dirt_px = P.lines_mask(PH, PW, lines, soft=2.0, wobble=0.20, seed=52)
    dirt_px |= P.smooth_mask(L.school_yard, sigma=4.0, wobble=0.10, seed=53)
    dirt_px |= ellipses(L.CLEARINGS, 57)
    dirt_px &= ~wpx
    dirt_px = P.ragged(dirt_px, 54, 0.5)
    paint_region(rgb, dirt_px, DIRT, 60, speck=0.08)

    # ---- 水位退下去露出來的那一圈黃土岸（翡翠水庫最好認的樣子）
    bank_w = 13.0 + 24.0 * P.noise(PH, PW, 60, 70, 2)
    sand_px = (d_land > 0) & (d_land < bank_w)
    sand_px |= P.smooth_mask(L.beach, sigma=4.5, wobble=0.16, seed=71) & ~wpx
    sand_px |= (d_creek > 0) & (d_creek < 5.0) & (P.noise(PH, PW, 16, 73, 2) > 0.45)
    sand_px &= ~wpx
    import terrain as TR
    a_, b_, c_ = TR.road_masks()
    sand_px &= ~binary_dilation(a_ | b_ | c_, iterations=4)
    sand_px &= ~P.up(binary_dilation(L.plaza | L.school_yard, iterations=1))
    sand_px = P.ragged(sand_px, 72, 0.6)
    paint_region(rgb, sand_px, SAND[1:], 80, speck=0.05, tone_scale=34)
    cols = np.asarray(SAND, np.float32)
    d_any = np.minimum(d_land, d_creek)
    wet = sand_px & (d_any < 3.2)
    rgb[wet] = cols[0]
    damp = sand_px & (d_any >= 3.2) & (d_any < 6.5) & (P.bayer(PH, PW) < 0.5)
    rgb[damp] = cols[1]
    # 一道一道的水位線
    wav = (P.noise(PH, PW, 30, 81, 1) - 0.5) * 5
    for k, w0 in enumerate((10.0, 15.5, 21.5, 28.0)):
        tl = sand_px & (np.abs(d_land - (w0 + wav)) < 0.65) & (P.hash2(PH, PW, 82 + k) < 0.72)
        rgb[tl] = cols[1] if k % 2 == 0 else (164, 142, 104)

    # ---- water
    sunk = np.clip(gaussian_filter(P.up(L.SUNKEN_ZONE.astype(np.float32)), 30) * 1.15, 0, 1)
    d_in = paint_water(rgb, wpx, sunk, P.up(river_only) & creek_px, 77)

    can = P.to_img(rgb)
    info = dict(water=water, wpx=wpx, d_in=d_in, d_land=d_land, sand_px=sand_px, dirt_px=dirt_px,
                sand=P_down(sand_px), dirt=P_down(dirt_px) | L.school_yard, gidx=gidx, sunk=sunk,
                river=river_only)
    return can, info


def pond_ring(pond):
    """The pond keeps a grassy bank (no sand ring)."""
    return binary_dilation(pond, iterations=3)


def P_down(px_mask, thr=0.5):
    """art px mask -> tile mask (majority)."""
    H, W = px_mask.shape[0] // T, px_mask.shape[1] // T
    return px_mask.reshape(H, T, W, T).mean(axis=(1, 3)) > thr


if __name__ == '__main__':
    can, info = render()
    can.save('ground_test.png')
    print(can.size)
