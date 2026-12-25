"""Pull the round-canopy trees around the radio tower out of the town base into separate props.
Inputs (map-source/gen): town-treearea-crop.png (crop of base v1), town-treearea-trees.jpeg (trees on green),
town-treearea-ground.jpeg (same crop with trees removed). Outputs: town-base-v2.png, props_town/tree_*.png,
props_town/manifest_extra.json, town-free-mask.png (world-res alpha of removed trees -> walkable cells)."""
import json
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[3]
G = ROOT / 'map-source/gen'
BOX = (333, 691, 1149, 1041)           # crop box in 2752x1536 base space
W, H = BOX[2] - BOX[0], BOX[3] - BOX[1]
WORLD_SCALE = 1652 / 2752

crop = Image.open(G / 'town-treearea-crop.png').convert('RGB')
trees = Image.open(G / 'town-treearea-trees.jpeg').convert('RGB').resize((W, H), Image.Resampling.LANCZOS)
ground = Image.open(G / 'town-treearea-ground.jpeg').convert('RGB').resize((W, H), Image.Resampling.LANCZOS)

# --- chroma key the tree sheet
a = np.asarray(trees).astype(np.float32)
r, g, b = a[..., 0], a[..., 1], a[..., 2]
dist = np.sqrt(r**2 + (255 - g)**2 + b**2)
solid = ndimage.binary_opening(ndimage.binary_erosion(dist > 135, iterations=1), iterations=1)
# drop the cut-off forest fragment at the far-left edge (touches x=0)
lab, n = ndimage.label(solid)
for i in range(1, n + 1):
    ys, xs = np.where(lab == i)
    if xs.min() == 0 or len(xs) < 400:
        solid[lab == i] = False
# --- colour-match generated trees to the original crop (per-channel mean/std on tree pixels)
src = np.asarray(crop).astype(np.float32)
for c in range(3):
    o, gch = src[..., c][solid], a[..., c][solid]
    a[..., c] = np.clip((a[..., c] - gch.mean()) / max(gch.std(), 1) * o.std() + o.mean(), 0, 255)
edge = solid & ~ndimage.binary_erosion(solid, iterations=2)
mx = np.maximum(a[..., 0], a[..., 2])
a[..., 1] = np.where(edge & (a[..., 1] > mx * 1.15), mx * 1.15, a[..., 1])
sheet = np.dstack([a, solid * 255.0]).astype(np.uint8)

# --- patch the base: cover the removed trees (plus their canopy shadows) with grass cloned from the base itself
near = ndimage.binary_dilation(solid, iterations=26)
crop_lum = src.mean(axis=2)
shadow = near & (crop_lum < 122) & (src[..., 1] > src[..., 0])       # dark green = canopy shadow in the original crop
under = ndimage.binary_dilation(solid, iterations=14) | shadow
under[:, :95] = False                                                 # keep the dense forest at the left edge intact
under = ndimage.binary_closing(under, iterations=4)
base = Image.open(G / 'town-base-v1.jpeg').convert('RGB')
base_np = np.asarray(base).copy()
# flat grass colour = median of plain-grass pixels in the crop (green hue, mid luminance, not under trees/shadow)
crop_hsv = np.asarray(crop.convert('HSV')).astype(np.float32)
ring = ndimage.binary_dilation(solid, iterations=46) & ~near
grassy = ring & (crop_hsv[..., 0] > 40) & (crop_hsv[..., 0] < 75) & (crop_hsv[..., 1] > 90) & (crop_lum > 130) & (crop_lum < 175)
colour = np.median(src[grassy], axis=0) if grassy.sum() > 500 else np.array([150, 190, 90], np.float32)
rng = np.random.default_rng(7)
fill = np.clip(colour + rng.normal(0, 2.0, (H, W, 3)), 0, 255).astype(np.uint8)
region = base_np[BOX[1]:BOX[3], BOX[0]:BOX[2]]
soft = ndimage.gaussian_filter(under.astype(np.float32), 2.5)[..., None]
region[:] = np.clip(region * (1 - soft) + fill * soft, 0, 255).astype(np.uint8)
base_np[BOX[1]:BOX[3], BOX[0]:BOX[2]] = region
Image.fromarray(base_np).save(G / 'town-base-v2.png')

# --- split touching canopies with a watershed seeded at canopy centres
from skimage.segmentation import watershed
from skimage.feature import peak_local_max
lum = 0.3 * a[..., 0] + 0.59 * a[..., 1] + 0.11 * a[..., 2]
lum[~solid] = 0
sm = ndimage.gaussian_filter(lum, 9)
peaks = peak_local_max(sm, min_distance=22, threshold_abs=60, labels=solid.astype(int), exclude_border=False)
markers = np.zeros(solid.shape, int)
for i, (py, px) in enumerate(peaks, 1):
    markers[py, px] = i
assign = watershed(-sm, markers, mask=solid)
n = len(peaks)
out_dir = ROOT / 'map-source/props_town'
extra = []
for i in range(1, n + 1):
    m = assign == i
    if m.sum() < 400:
        continue
    ys, xs = np.where(m)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    px = sheet[y0:y1, x0:x1].copy()
    px[..., 3] = np.where(m[y0:y1, x0:x1], px[..., 3], 0)
    name = f'tree_{i:02d}.png'
    Image.fromarray(px, 'RGBA').save(out_dir / name)
    extra.append({'id': name[:-4], 'image': name, 'x': int(BOX[0] + x0), 'y': int(BOX[1] + y0),
                  'w': int(x1 - x0), 'h': int(y1 - y0), 'foot': 0.14, 'fw': 0.45, 'nocollide': False, 'deco': False})
json.dump(extra, open(out_dir / 'manifest_extra.json', 'w'), indent=1)

# --- walkable-again mask at world resolution
free = Image.fromarray((solid * 255).astype(np.uint8)).resize((round(W * WORLD_SCALE), round(H * WORLD_SCALE)), Image.Resampling.BILINEAR)
canvas = Image.new('L', (1652, 922), 0)
canvas.paste(free, (round(BOX[0] * WORLD_SCALE), round(BOX[1] * WORLD_SCALE)))
canvas.save(G / 'town-free-mask.png')
print(len(extra), 'trees extracted')
