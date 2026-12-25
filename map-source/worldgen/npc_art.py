"""把 assets/characters 裡的高解析角色立繪，縮成和地圖同一種像素密度的小人（一格美術像素＝畫面 2px）。
直接縮小會糊、會閃；這裡先求出乾淨的輪廓，再降色，最後補一圈深色描邊。
用法：python3 npc_art.py <專案根目錄>   →  assets/characters/pixel/<name>.png
"""
import sys, os
import numpy as np
from PIL import Image

NAMES = ['Captain', 'Chairperson', 'TeaGrandma', 'PatrolMember']
HEIGHT = 28          # 美術像素；畫面上 54px，比玩家略高一點點（大人）
COLORS = 14


FACE_ROWS = {'TeaGrandma': (0.27, 0.44)}   # 斗笠和膚色太像，指定臉在哪幾列


def pixelize(im, height=HEIGHT, colors=COLORS, face=(0.0, 0.5)):
    im = im.convert('RGBA')
    box = im.getbbox()
    im = im.crop(box)
    w = max(8, round(im.width * height / im.height))
    a = np.asarray(im).astype(np.float32) / 255.0
    # 以預乘 alpha 做面積平均，邊緣才不會帶白邊
    pm = a[..., :3] * a[..., 3:4]
    big = Image.fromarray((np.dstack([pm, a[..., 3:4]]) * 255).astype(np.uint8), 'RGBA')
    small = np.asarray(big.resize((w, height), Image.BOX)).astype(np.float32) / 255.0
    alpha = small[..., 3]
    rgb = np.where(alpha[..., None] > 0.01, small[..., :3] / np.maximum(alpha[..., None], 0.01), 0)
    solid = alpha >= 0.5
    # 稍微拉高對比與彩度，縮小後才不會灰掉
    mean = rgb.mean(axis=2, keepdims=True)
    rgb = np.clip(mean + (rgb - mean) * 1.18, 0, 1)
    rgb = np.clip((rgb - 0.5) * 1.08 + 0.5, 0, 1)
    flat = Image.fromarray((rgb * 255).astype(np.uint8), 'RGB')
    pal = flat.quantize(colors=colors, method=Image.MEDIANCUT, dither=Image.NONE).convert('RGB')
    out = np.zeros((height + 2, w + 2, 4), np.uint8)
    out[1:-1, 1:-1, :3] = np.asarray(pal)
    out[1:-1, 1:-1, 3] = np.where(solid, 255, 0)
    _eyes(out, face)
    # 描邊：貼著實心像素的透明格塗深色
    s = out[..., 3] > 0
    nb = np.zeros_like(s)
    nb[1:, :] |= s[:-1, :]; nb[:-1, :] |= s[1:, :]; nb[:, 1:] |= s[:, :-1]; nb[:, :-1] |= s[:, 1:]
    edge = nb & ~s
    out[edge] = (44, 36, 46, 255)
    return Image.fromarray(out, 'RGBA')


def _eyes(out, face=(0.0, 0.5)):
    """縮到這麼小，五官會糊成一片；在臉的膚色區塊補兩點眼睛，小人才有神。"""
    h, w = out.shape[:2]
    rgb = out[..., :3].astype(np.float32) / 255.0
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    skin = (out[..., 3] > 0) & (r > 0.52) & (r > g * 1.08) & (g > b * 1.08) & (r - b > 0.14) & (r - b < 0.55)
    skin[int(h * face[1]):, :] = False
    skin[:int(h * face[0]), :] = False
    ys, xs = np.nonzero(skin)
    if len(ys) < 6:
        return
    # 臉＝上半身最寬的那幾列膚色
    rows = {}
    for y, x in zip(ys, xs):
        rows.setdefault(y, []).append(x)
    best = max(rows, key=lambda y: len(rows[y]))
    face_rows = [y for y in rows if len(rows[y]) >= max(3, len(rows[best]) - 2)]
    y = int(round(np.median(face_rows)))
    x0, x1 = min(rows[y]), max(rows[y])
    wide = x1 - x0 + 1
    if wide < 4:
        return
    ex = max(1, round(wide * 0.2))
    for x in (x0 + ex, x1 - ex):
        out[y, x, :3] = (52, 38, 40)


if __name__ == '__main__':
    root = sys.argv[1]
    dst = os.path.join(root, 'assets/characters/pixel')
    os.makedirs(dst, exist_ok=True)
    for n in NAMES:
        im = Image.open(os.path.join(root, 'assets/characters', n + '.png'))
        px = pixelize(im, face=FACE_ROWS.get(n, (0.0, 0.5)))
        px.save(os.path.join(dst, n + '.png'))
        print(n, px.size)
