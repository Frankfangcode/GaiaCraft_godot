import json, sys
from pathlib import Path
import numpy as np
from PIL import Image

S = Path(sys.argv[1]); OUT = Path(sys.argv[2]); OUT.mkdir(parents=True, exist_ok=True)
K = 1.376  # display -> 2752px


from scipy import ndimage
def key_green(img):
    a = np.asarray(img.convert('RGB')).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    dist = np.sqrt(r**2 + (255 - g)**2 + b**2)
    solid = dist > 135
    solid = ndimage.binary_erosion(solid, iterations=1)
    solid = ndimage.binary_opening(solid, iterations=1)
    alpha = solid.astype(np.float32)
    # despill only near the cut edge (within 2 px of transparency)
    edge = solid & ~ndimage.binary_erosion(solid, iterations=2)
    mx = np.maximum(r, b)
    g2 = np.where(edge & (g > mx * 1.15), mx * 1.15, g)
    out = np.dstack([r, g2, b, alpha * 255]).astype(np.uint8)
    return Image.fromarray(out, 'RGBA')

sheets = {name: key_green(Image.open(S / 'gen' / f'{name}.jpeg')) for name in sys.argv[4].split(',')}
boxes = json.load(open(sys.argv[3]))
manifest = []
for p in boxes:
    sheet = sheets[p['sheet']]
    x0, y0, x1, y1 = [int(round(v * K)) for v in p['box']]
    crop = sheet.crop((x0, y0, x1, y1))
    if p.get('erase'):
        arr = np.asarray(crop).copy()
        for ex0, ey0, ex1, ey1 in p['erase']:
            arr[int(ey0*K):int(ey1*K), int(ex0*K):int(ex1*K), 3] = 0
        crop = Image.fromarray(arr, 'RGBA')
    a = np.asarray(crop)[..., 3]
    ys, xs = np.where(a > 40)
    if len(xs) == 0:
        print('EMPTY', p['id']); continue
    bx0, bx1, by0, by1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    crop = crop.crop((bx0, by0, bx1, by1))
    # drop tiny stray alpha specks by clearing pixels with alpha<40 (keeps edges soft above that)
    arr = np.asarray(crop).copy(); arr[..., 3][arr[..., 3] < 40] = 0
    crop = Image.fromarray(arr, 'RGBA')
    crop.save(OUT / f"{p['id']}.png")
    manifest.append({'id': p['id'], 'image': f"{p['id']}.png", 'x': int(x0 + bx0), 'y': int(y0 + by0),
                     'w': int(bx1 - bx0), 'h': int(by1 - by0), 'foot': p.get('foot', 0.35), 'fw': p.get('fw', 1.0), 'nocollide': p.get('nocollide', False), 'deco': p.get('deco', False)})
json.dump(manifest, open(OUT / 'manifest.json', 'w'), ensure_ascii=False, indent=1)
# contact sheet
cols = 6; cell = 320
sheet = Image.new('RGBA', (cols * cell, ((len(manifest) + cols - 1) // cols) * cell), (60, 60, 60, 255))
for i, m in enumerate(manifest):
    im = Image.open(OUT / m['image']); im.thumbnail((cell - 10, cell - 10))
    sheet.paste(im, ((i % cols) * cell + 5, (i // cols) * cell + 5), im)
sheet.save(S / 'contact.png')
print(len(manifest), 'props')
