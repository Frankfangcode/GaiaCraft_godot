"""Asset access for the LimeZu packs: autotile blobs, sheet crops, singles."""
import glob, os, re, functools
import numpy as np
from PIL import Image

A = os.environ.get('WORLDGEN_ASSETS', '/home/claude/assets/')          # folder holding modernexteriors-win/ and Modern_Farm_v1/
CUSTOM = os.environ.get('WORLDGEN_CUSTOM', A + 'tilesets/')            # LandGodShrine.png, Telescope.png …
HERE = os.path.dirname(os.path.abspath(__file__))
ME = A + 'modernexteriors-win/Modern_Exteriors_16x16/ME_Theme_Sorter_16x16/'
FARM = A + 'Modern_Farm_v1/16x16/'
AUTO = A + 'modernexteriors-win/Modern_Exteriors_16x16/Autotiles_16x16/Godot_Autotiles_16x16.png'
TERR = ME + '1_Terrains_and_Fences_16x16.png'
T = 16

BIT = {'N': 1, 'NE': 2, 'E': 4, 'SE': 8, 'S': 16, 'SW': 32, 'W': 64, 'NW': 128}
DIRS = {'N': (0, -1), 'NE': (1, -1), 'E': (1, 0), 'SE': (1, 1), 'S': (0, 1), 'SW': (-1, 1), 'W': (-1, 0), 'NW': (-1, -1)}
REG = {'C': (6, 10, 6, 10), 'N': (6, 10, 0, 2), 'S': (6, 10, 14, 16), 'W': (0, 2, 6, 10), 'E': (14, 16, 6, 10),
       'NW': (0, 2, 0, 2), 'NE': (14, 16, 0, 2), 'SW': (0, 2, 14, 16), 'SE': (14, 16, 14, 16)}


def reduce(m):
    for c, (a, b) in {'NE': ('N', 'E'), 'SE': ('S', 'E'), 'SW': ('S', 'W'), 'NW': ('N', 'W')}.items():
        if m & BIT[c] and not (m & BIT[a] and m & BIT[b]):
            m &= ~BIT[c]
    return m


@functools.lru_cache(None)
def img(path):
    return Image.open(path).convert('RGBA')


def crop(path, cx, cy, w=1, h=1):
    return img(path).crop((cx * T, cy * T, (cx + w) * T, (cy + h) * T))


def _analyze(sheet, row0, use_alpha=False):
    a = np.asarray(sheet).astype(float)
    feats = {}
    for ty in range(4):
        for tx in range(12):
            t = a[(row0 + ty) * T:(row0 + ty + 1) * T, tx * T:(tx + 1) * T]
            feats[(tx, ty)] = {k: t[y0:y1, x0:x1].reshape(-1, 4).mean(0) for k, (x0, x1, y0, y1) in REG.items()}
    out = {}
    if use_alpha:
        for key, f in feats.items():
            if f['C'][3] < 128:
                continue
            m = 0
            for k, b in BIT.items():
                if f[k][3] > 128:
                    m |= b
            out.setdefault(reduce(m), []).append(key)
        return out
    centers = np.array([f['C'] for f in feats.values()])
    tref = np.median(centers, 0)
    samp = np.array([f[k] for f in feats.values() for k in REG if k != 'C'])
    d = np.linalg.norm(samp - tref, axis=1)
    oref = samp[d > np.percentile(d, 80)].mean(0)
    for key, f in feats.items():
        if f['C'][3] < 128:
            continue
        m = 0
        for k, b in BIT.items():
            if np.linalg.norm(f[k] - tref) < np.linalg.norm(f[k] - oref):
                m |= b
        out.setdefault(reduce(m), []).append(key)
    return out


class Blob:
    """One 12x4 blob terrain block from the Godot autotile sheet."""
    def __init__(self, block, use_alpha=False, sheet=AUTO):
        self.sheet = sheet
        self.row0 = block * 4
        self.map = _analyze(img(sheet), self.row0, use_alpha)
        self.full = self.map.get(255, [None])[0]

    def tile(self, mask, rnd=0):
        m = reduce(mask)
        opts = self.map.get(m)
        if not opts:
            # fall back: drop corner bits progressively
            for drop in (0xAA, 0xFF):
                opts = self.map.get(m & ~drop & 0xFF) or self.map.get(m | (drop & 0x55))
                if opts:
                    break
        if not opts:
            opts = [self.full]
        tx, ty = opts[rnd % len(opts)]
        return img(self.sheet).crop((tx * T, (self.row0 + ty) * T, (tx + 1) * T, (self.row0 + ty + 1) * T))


def mask_at(grid, x, y, edge=True):
    H, W = grid.shape
    m = 0
    for k, (dx, dy) in DIRS.items():
        xx, yy = x + dx, y + dy
        v = grid[yy, xx] if 0 <= xx < W and 0 <= yy < H else edge
        if v:
            m |= BIT[k]
    return m


# ---------- singles ----------
_SINGLES = None


def singles():
    global _SINGLES
    if _SINGLES is None:
        _SINGLES = {}
        for f in glob.glob(ME + '*/*.png') + glob.glob(FARM + 'Single_Files_16x16/*/*.png'):
            n = os.path.basename(f)[:-4]
            n = re.sub(r'^ME_Singles_', '', n)
            n = n.replace('_16x16', '')
            _SINGLES[n] = f
    return _SINGLES


def single(name):
    s = singles()
    if name in s:
        return s[name]
    cands = [k for k in s if k.endswith(name)]
    if len(cands) == 1:
        return s[cands[0]]
    raise KeyError(name + ' -> ' + str(cands[:8]))


def find(pattern):
    rx = re.compile(pattern)
    return sorted([k for k in singles() if rx.search(k)])


def recolored_auto():
    """Godot autotile sheet with block 7 (sand/water) recoloured to the block-2 water palette."""
    out = os.path.join(HERE, '_auto_recolor.png')
    if os.path.exists(out):
        return out
    a = np.asarray(img(AUTO)).copy()
    pal = {(91, 201, 210): (60, 163, 178), (91, 194, 203): (54, 154, 176), (65, 181, 190): (54, 144, 174),
           (60, 163, 178): (41, 135, 166), (58, 147, 176): (42, 112, 155), (135, 236, 230): (112, 200, 205)}
    reg = a[7 * 64:8 * 64]
    for src, dst in pal.items():
        m = (reg[..., 0] == src[0]) & (reg[..., 1] == src[1]) & (reg[..., 2] == src[2])
        reg[m, :3] = dst
    Image.fromarray(a).save(out)
    return out
