"""Cut every object from a green-screen props sheet automatically (connected components).
usage: auto_cut_props.py <map-source dir> <out props dir> <sheet name without ext> [tall_h] """
import sys, json
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

S, OUT, SHEET = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
TALL_H = int(sys.argv[4]) if len(sys.argv) > 4 else 90
EXCLUDE = [[int(v * 1.376) for v in box] for box in json.loads(sys.argv[5])] if len(sys.argv) > 5 else []   # display-coord boxes to drop
OUT.mkdir(parents=True, exist_ok=True)
for old in OUT.glob('*.png'):
    old.unlink()
img = Image.open(S / 'gen' / f'{SHEET}.jpeg').convert('RGB')
a = np.asarray(img).astype(np.float32)
r, g, b = a[..., 0], a[..., 1], a[..., 2]
dist = np.sqrt(r**2 + (255 - g)**2 + b**2)
solid = dist > 135
solid = ndimage.binary_opening(ndimage.binary_erosion(solid, iterations=1), iterations=1)
edge = solid & ~ndimage.binary_erosion(solid, iterations=2)
mx = np.maximum(r, b)
g2 = np.where(edge & (g > mx * 1.15), mx * 1.15, g)
rgba = np.dstack([r, g2, b, solid * 255.0]).astype(np.uint8)
# group pieces that are within ~6px of each other (a house + its wall, rubble next to a ruin)
grouped = ndimage.binary_closing(solid, iterations=6)
lab, n = ndimage.label(grouped)
manifest = []
k = 0
for i in range(1, n + 1):
    m = (lab == i) & solid
    area = int(m.sum())
    if area < 150:
        continue
    ys, xs = np.where(m)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    if any(x0 < ex1 and x1 > ex0 and y0 < ey1 and y1 > ey0 for ex0, ey0, ex1, ey1 in EXCLUDE):
        continue
    px = rgba[y0:y1, x0:x1].copy()
    px[..., 3] = np.where(m[y0:y1, x0:x1], px[..., 3], 0)
    k += 1
    name = f'obj_{k:02d}.png'
    Image.fromarray(px, 'RGBA').save(OUT / name)
    h, w = y1 - y0, x1 - x0
    tall = h >= TALL_H
    manifest.append({'id': name[:-4], 'image': name, 'x': int(x0), 'y': int(y0), 'w': int(w), 'h': int(h),
                     'foot': 0.16 if tall else 0.45, 'fw': 0.6 if tall else 0.8,
                     'nocollide': area < 1200, 'deco': False})
json.dump(manifest, open(OUT / 'manifest.json', 'w'), indent=1)
print(SHEET, len(manifest), 'objects')
