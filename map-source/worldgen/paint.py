"""Procedural pixel painting helpers for the world bake (art px = 16 per tile).

Everything here works on numpy arrays at art-pixel resolution and keeps to small colour ramps
with ordered dithering, so the result still reads as pixel art next to the LimeZu sprites.
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, distance_transform_edt as edt, binary_dilation, binary_erosion, zoom

T = 16
BAYER4 = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], float) + 0.5) / 16.0
BAYER8 = None


def _bayer8():
    global BAYER8
    if BAYER8 is None:
        b = np.array([[0, 2], [3, 1]], float)
        for _ in range(2):
            b = np.block([[4 * b, 4 * b + 2], [4 * b + 3, 4 * b + 1]])
        BAYER8 = (b + 0.5) / 64.0
    return BAYER8


def bayer(h, w, size=4):
    b = BAYER4 if size == 4 else _bayer8()
    n = b.shape[0]
    return np.tile(b, (h // n + 1, w // n + 1))[:h, :w]


def noise(h, w, scale, seed, octaves=3, persistence=0.55):
    """Smooth value noise in [0, 1] at pixel resolution (bicubic-upsampled random lattices)."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    s = float(scale)
    for _ in range(octaves):
        gh, gw = int(h / s) + 3, int(w / s) + 3
        g = r.random((gh, gw)).astype(np.float32)
        z = zoom(g, (s, s), order=3, mode='reflect', grid_mode=False)
        oy, ox = int(r.integers(0, max(1, int(s)))), int(r.integers(0, max(1, int(s))))
        z = z[oy:oy + h, ox:ox + w]
        if z.shape != (h, w):
            z = np.pad(z, ((0, h - z.shape[0]), (0, w - z.shape[1])), mode='edge')
        out += z * amp
        tot += amp
        amp *= persistence
        s = max(2.0, s / 2.0)
    out /= tot
    return np.clip(out, 0.0, 1.0)


def hash2(h, w, seed):
    """White noise in [0,1) (per pixel)."""
    return np.random.default_rng(seed).random((h, w)).astype(np.float32)


def up(mask, f=T):
    """Tile mask -> art-pixel mask (nearest)."""
    return np.kron(mask, np.ones((f, f), mask.dtype))


def smooth_mask(tile_mask, sigma=5.0, wobble=0.16, wobble_scale=22, seed=1, bias=0.0):
    """Round the corners of a tile-aligned mask and wobble its edge a little: organic outlines."""
    m = up(tile_mask.astype(np.float32))
    b = gaussian_filter(m, sigma)
    n = noise(m.shape[0], m.shape[1], wobble_scale, seed, 2) - 0.5
    return (b + n * wobble * 2.0 + bias) > 0.5


def ragged(mask, seed, amount=0.5):
    """Roughen a mask edge by one pixel here and there (grass blades creeping over an edge)."""
    h, w = mask.shape
    rnd = hash2(h, w, seed)
    grow = binary_dilation(mask) & ~mask & (rnd < amount * 0.5)
    cut = mask & ~binary_erosion(mask) & (rnd > 1 - amount * 0.35)
    return (mask | grow) & ~cut


def ramp_pick(v, colors, dither=1.0, size=4):
    """v in [0,1] -> colour from an ordered ramp with Bayer dithering between neighbours."""
    cols = np.asarray(colors, np.float32)
    n = len(cols)
    h, w = v.shape
    x = np.clip(v, 0, 1) * (n - 1)
    i = np.floor(x)
    f = x - i
    b = bayer(h, w, size)
    # keep the dither band narrow so most of each band stays a flat colour
    t = np.clip((f - 0.5) / max(1e-6, dither) + 0.5, 0, 1) if dither < 1.0 else f
    idx = (i + (t > b)).astype(int)
    idx = np.clip(idx, 0, n - 1)
    return cols[idx]


def put(rgb, mask, color):
    rgb[mask] = np.asarray(color, np.float32)


def blend(rgb, mask, color, a):
    c = np.asarray(color, np.float32)
    rgb[mask] = rgb[mask] * (1 - a) + c * a


def mul(rgb, mask, factor):
    rgb[mask] = np.clip(rgb[mask] * np.asarray(factor, np.float32), 0, 255)


def outline_of(mask, inner=True):
    """One-pixel boundary of a mask: the ring just inside (inner) or just outside."""
    if inner:
        return mask & ~binary_erosion(mask)
    return binary_dilation(mask) & ~mask


def edge_dir(mask, dy, dx):
    """Pixels of `mask` whose neighbour at (dy, dx) is outside the mask."""
    s = np.roll(mask, (-dy, -dx), axis=(0, 1))
    return mask & ~s


def tile_texture(tile_img, h, w, seed=0, variants=None):
    """Fill an (h, w) RGB float array by tiling one or more 16x16 tiles at random."""
    tiles = [np.asarray(t.convert('RGB'), np.float32) for t in (variants or [tile_img])]
    th, tw = tiles[0].shape[:2]
    out = np.zeros((h, w, 3), np.float32)
    r = np.random.default_rng(seed)
    pick = r.integers(0, len(tiles), size=(h // th + 1, w // tw + 1))
    for k, t in enumerate(tiles):
        sel = np.kron(pick == k, np.ones((th, tw), bool))[:h, :w]
        big = np.tile(t, (h // th + 1, w // tw + 1, 1))[:h, :w]
        out[sel] = big[sel]
    return out


def lines_mask(h, w, polylines, soft=2.2, wobble=0.22, seed=3, wobble_scale=18):
    """polylines: [(points_px, width_px)] -> organic path mask (rounded, slightly uneven width)."""
    im = Image.new('L', (w, h), 0)
    d = ImageDraw.Draw(im)
    for pts, wd in polylines:
        pts = [(float(x), float(y)) for x, y in pts]
        if len(pts) >= 2:
            d.line(pts, fill=255, width=int(round(wd)), joint='curve')
        r = wd / 2.0
        for (x, y) in pts:
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    f = gaussian_filter(np.asarray(im, np.float32) / 255.0, soft)
    n = noise(h, w, wobble_scale, seed, 2) - 0.5
    return (f + n * wobble * 2.0) > 0.5


def wiggle(points, step=3.0, amp=0.6, seed=0):
    """Resample a polyline (tile units) and push points sideways a little so it meanders."""
    r = np.random.default_rng(seed)
    out = []
    ph = r.random() * 6.28
    acc = 0.0
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        L = max(1e-6, float(np.hypot(x1 - x0, y1 - y0)))
        n = max(1, int(L / step))
        nx, ny = -(y1 - y0) / L, (x1 - x0) / L
        for i in range(n):
            t = i / n
            s = acc + L * t
            off = amp * np.sin(s * 0.55 + ph) * (0.6 + 0.4 * np.sin(s * 0.23 + ph * 2))
            out.append((x0 + (x1 - x0) * t + nx * off, y0 + (y1 - y0) * t + ny * off))
        acc += L
    out.append(points[-1])
    return out


def to_rgb(img):
    return np.asarray(img.convert('RGB'), np.float32).copy()


def to_img(rgb, alpha=None):
    a = np.clip(rgb, 0, 255).astype(np.uint8)
    im = Image.fromarray(a, 'RGB').convert('RGBA')
    if alpha is not None:
        im.putalpha(Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8)))
    return im


# ---------------------------------------------------------------- shadows
def cast_shadow(acc, sprite_alpha, x0, y_base, slope=0.42, drop=0.10, max_h=72, squash=1.0):
    """Project a sprite's silhouette onto the ground towards the lower right.

    acc: float shadow accumulator (H, W) updated in place with max().
    sprite_alpha: (h, w) bool/float alpha of the sprite, whose bottom row sits on y_base (exclusive).
    """
    h, w = sprite_alpha.shape
    H, W = acc.shape
    a = sprite_alpha > 0.5 if sprite_alpha.dtype != bool else sprite_alpha
    for r in range(h):
        hgt = min(h - 1 - r, max_h)           # height above the ground line
        row = a[r]
        if not row.any():
            continue
        sx = x0 + int(round(hgt * slope))
        sy = y_base - 1 + int(round(hgt * drop)) - int(round(hgt * (1.0 - squash) * 0.0))
        if sy < 0 or sy >= H:
            continue
        xa, xb = max(0, sx), min(W, sx + w)
        if xa >= xb:
            continue
        seg = row[xa - sx:xb - sx]
        acc[sy, xa:xb] = np.maximum(acc[sy, xa:xb], seg)


def skirt_shadow(acc, sprite_alpha, x0, y_base, depth=9, fall=0.5):
    """房子用：把輪廓往右下一格一格推出去，影子會貼著牆腳走（前埕、屋角不平的老厝也不會多出一條懸空的線）。"""
    h, w = sprite_alpha.shape
    H, W = acc.shape
    for k in range(1, depth + 1):
        sx, sy = x0 + k, y_base - h + int(round(k * fall))
        xa, xb, ya, yb = max(0, sx), min(W, sx + w), max(0, sy), min(H, sy + h)
        if xa < xb and ya < yb:
            acc[ya:yb, xa:xb] = np.maximum(acc[ya:yb, xa:xb], sprite_alpha[ya - sy:yb - sy, xa - sx:xb - sx])


def contact_blob(acc, cx, y_base, rx, ry=None, strength=1.0):
    ry = ry or max(2, int(rx * 0.42))
    H, W = acc.shape
    y0, y1 = max(0, y_base - ry - 1), min(H, y_base + ry + 1)
    x0, x1 = max(0, cx - rx - 1), min(W, cx + rx + 1)
    if y0 >= y1 or x0 >= x1:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1]
    m = ((xx - cx) / float(rx)) ** 2 + ((yy - y_base + 1) / float(ry)) ** 2 <= 1.0
    acc[y0:y1, x0:x1] = np.maximum(acc[y0:y1, x0:x1], m * strength)
